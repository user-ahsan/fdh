import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import 'error_handling_service.dart';
import 'sync_conflict.dart';
import '../media/image_attachment_service.dart';
import 'performance_logger.dart';

/// Orchestrates two-way synchronization between local Drift and Supabase.
class SyncEngine {
  SyncEngine({AppDatabase? database, SupabaseClient? client})
    : _sp = client ?? Supabase.instance.client,
      _ordersDao = (database ?? AppDatabase.instance).ordersDao,
      _imageAttachmentService = ImageAttachmentService(
        (database ?? AppDatabase.instance).ordersDao,
      );

  final SupabaseClient _sp;
  final OrdersDao _ordersDao;
  final SyncConflictResolver _conflict = const SyncConflictResolver();
  static bool _globalInProgress = false;
  final ImageAttachmentService _imageAttachmentService;
  static DateTime? _lastSyncTime;
  static const Duration _syncDebounce = Duration(seconds: 5);

  bool _looksLikeUuid(String? value) {
    if (value == null) return false;
    final v = value.toLowerCase();
    final re = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      caseSensitive: false,
    );
    return re.hasMatch(v);
  }

  // Cursor keys
  static const String _cursorOrders = 'sync_cursor_orders';
  // static const String _cursorGarments = 'sync_cursor_garments';
  static const String _cursorGarmentTypes = 'sync_cursor_garment_types';
  // User/App settings cursors removed with settings sync disabled

  Future<DateTime?> _getCursor(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final millis = prefs.getInt(key);
    if (millis == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<void> _setCursor(String key, DateTime value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(key, value.millisecondsSinceEpoch);
  }

  Future<void> _log({
    required String status,
    required String message,
    String? orderId,
    Map<String, Object?>? metadata,
  }) async {
    final bool isError = status.contains('error') || status.contains('failed');

    if (isError) {
      ErrorHandlingService.handleError(
        message,
        type: ErrorType.sync,
        context: 'SyncEngine:$status',
        metadata: metadata,
      );
    }
  }

  Future<void> syncAll() async {
    // Skip if sync already in progress (mutex pattern)
    if (_globalInProgress) {
      await _log(
        status: 'sync_skipped',
        message: 'Sync already in progress, skipping duplicate request',
      );
      return;
    }

    // Debounce: Skip if last sync was less than 5 seconds ago
    final now = DateTime.now();
    if (_lastSyncTime != null &&
        now.difference(_lastSyncTime!) < _syncDebounce) {
      await _log(
        status: 'sync_debounced',
        message:
            'Sync debounced: ${now.difference(_lastSyncTime!).inSeconds}s since last sync',
      );
      return;
    }

    _globalInProgress = true;
    _lastSyncTime = now;

    PerformanceLogger.startTiming('syncAll');

    try {
      final session = _sp.auth.currentSession;
      if (session == null) {
        PerformanceLogger.endTiming('syncAll', context: 'not authenticated');
        return;
      }

      final DateTime batchStart = DateTime.now().toUtc();

      PerformanceLogger.startTiming('syncAll.garmentTypes');
      PerformanceLogger.startTiming('syncAll.ordersAndGarments');

      // Run both sync operations in parallel for better performance
      await Future.wait([
        _syncGarmentTypes()
            .catchError((e) {
              _log(
                status: 'garment_types_sync_failed',
                message: 'Garment types sync failed: $e',
              );
            })
            .whenComplete(() {
              PerformanceLogger.endTiming('syncAll.garmentTypes');
            }),
        _syncOrdersAndGarments()
            .catchError((e) {
              _log(
                status: 'orders_sync_failed',
                message: 'Orders sync failed: $e',
              );
            })
            .whenComplete(() {
              PerformanceLogger.endTiming('syncAll.ordersAndGarments');
            }),
      ], eagerError: false);

      await _setCursor('sync_cursor_last_batch', batchStart);
      PerformanceLogger.endTiming('syncAll', context: 'completed');
    } catch (e) {
      _log(status: 'sync_failed', message: 'Sync operation failed: $e');
      PerformanceLogger.endTiming('syncAll', context: 'failed');
    } finally {
      _globalInProgress = false;
    }
  }

  Future<void> _yield() async {
    return Future.value();
  }

  // Settings sync removed

  // ====================== Garment Types =========================
  Future<void> _syncGarmentTypes() async {
    final uid = _sp.auth.currentUser?.id;
    if (uid == null) return;

    final since = await _getCursor(_cursorGarmentTypes);

    if (since != null) {
      return;
    }

    await _setCursor(_cursorGarmentTypes, DateTime.now().toUtc());
  }

  // ====================== Orders & Garments =========================
  Future<void> _syncOrdersAndGarments() async {
    final uid = _sp.auth.currentUser?.id;
    if (uid == null) return;

    PerformanceLogger.startTiming('sync.fetchCursor');
    final since = await _getCursor(_cursorOrders);
    PerformanceLogger.endTiming('sync.fetchCursor');

    PerformanceLogger.startTiming('sync.fetchRemoteOrders');
    final List<dynamic> remoteOrders = <dynamic>[];

    try {
      // Optimize query to reduce RLS policy overhead
      // Use indexed fields and limit result set
      // NOTE: We now fetch both deleted and non-deleted orders to handle deletions properly
      final results = await _sp
          .from('orders')
          .select(
            'id, local_id, order_number, customer_name, phone, address, order_received_at, delivery_date, status, notes, measurements, garments, total, paid, remaining, created_at, updated_at, deleted',
          )
          .eq('owner', uid)
          .order('updated_at', ascending: false) // Use indexed field
          .limit(50) // Reduced batch size for better performance
          .timeout(
            const Duration(seconds: 5), // Increased timeout for slow devices
            onTimeout: () {
              PerformanceLogger.logNetworkOperation(
                'Orders fetch',
                const Duration(seconds: 5),
                endpoint: 'orders',
              );
              return [];
            },
          );

      if (results.isNotEmpty) {
        if (since != null) {
          final filtered = results.where((row) {
            try {
              final ts = DateTime.parse(row['updated_at'] as String);
              return ts.isAfter(since);
            } catch (_) {
              return true;
            }
          }).toList();
          remoteOrders.addAll(filtered);
        } else {
          remoteOrders.addAll(results);
        }
      }
    } catch (e) {
      await _log(
        status: 'remote_fetch_error',
        message: 'Remote orders fetch failed: $e',
      );
    }

    PerformanceLogger.endTiming(
      'sync.fetchRemoteOrders',
      context: '${remoteOrders.length} orders',
    );

    PerformanceLogger.startTiming('sync.fetchLocalOrders');
    final List<Order> localAll = await _ordersDao.getAllOrders();
    final List<Order> localChanged = localAll.where((o) {
      final changedSince = since == null || o.updatedAt.isAfter(since);
      final pending = o.syncStatus != 'synced';
      final notDeleted = !o.deleted;
      return (changedSince || pending) && notDeleted;
    }).toList();
    PerformanceLogger.endTiming(
      'sync.fetchLocalOrders',
      context: '${localAll.length} total, ${localChanged.length} changed',
    );

    // Index local by id and remoteId
    final Map<String, Order> localById = {for (final o in localAll) o.id: o};
    final Map<String, Order> localByRemoteId = <String, Order>{};
    for (final o in localAll) {
      final rid = o.remoteId;
      if (rid != null) {
        localByRemoteId[rid] = o;
      }
    }

    double _asDouble(dynamic value) {
      if (value == null) return 0.0;
      if (value is num) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value);
        return parsed ?? 0.0;
      }
      return 0.0;
    }

    // Collect all database operations to batch them
    final List<OrdersCompanion> ordersToInsert = [];
    final List<OrdersCompanion> ordersToUpdate = [];

    await _yield();

    // 1) Apply remote → local (collect operations)
    int appliedCount = 0;
    for (final r in remoteOrders) {
      final String remoteId = r['id'] as String;
      final String localId =
          (r['local_id'] as String?) ??
          localByRemoteId[remoteId]?.id ??
          remoteId;
      final DateTime remoteUpdatedAt = DateTime.parse(
        r['updated_at'] as String,
      );

      final Order? local = localById[localId];

      // Only set remoteId if it's a valid UUID to avoid type mismatch errors
      final bool isValidUuid = _looksLikeUuid(remoteId);

      // Log measurement sync for debugging
      if (r['measurements'] != null) {
        await _log(
          status: 'measurements_received',
          message: 'Order ${r['order_number']} has measurements from Supabase',
          orderId: localId,
          metadata: {
            'measurementsType': r['measurements'].runtimeType.toString(),
            'measurementsPreview': r['measurements'] is String
                ? (r['measurements'] as String).substring(
                    0,
                    (r['measurements'] as String).length > 100
                        ? 100
                        : (r['measurements'] as String).length,
                  )
                : r['measurements'].toString().substring(
                    0,
                    r['measurements'].toString().length > 100
                        ? 100
                        : r['measurements'].toString().length,
                  ),
          },
        );
      }

      final companion = OrdersCompanion(
        id: Value(localId),
        orderNumber: Value(r['order_number'] as String),
        customerName: Value(r['customer_name'] as String),
        phone: Value(r['phone'] as String),
        address: Value(r['address'] as String?),
        orderReceivedAt: Value(
          DateTime.parse(r['order_received_at'] as String),
        ),
        deliveryDate: Value(DateTime.parse(r['delivery_date'] as String)),
        status: Value(r['status'] as String),
        notes: Value(r['notes'] as String?),
        measurements: Value(
          r['measurements'] != null
              ? (r['measurements'] is String
                    ? (r['measurements'] as String).isNotEmpty &&
                              r['measurements'] != '{}' &&
                              r['measurements'] != 'null'
                          ? r['measurements'] as String
                          : null
                    : r['measurements'] is Map &&
                          (r['measurements'] as Map).isNotEmpty
                    ? jsonEncode(r['measurements'])
                    : null)
              : null,
        ),
        garments: Value(
          r['garments'] != null
              ? (r['garments'] is String
                    ? r['garments'] as String
                    : jsonEncode(r['garments']))
              : null,
        ),
        total: Value(_asDouble(r['total'])),
        paid: Value(_asDouble(r['paid'])),
        remaining: Value(_asDouble(r['remaining'])),
        createdAt: Value(DateTime.parse(r['created_at'] as String)),
        updatedAt: Value(remoteUpdatedAt),
        syncStatus: const Value('synced'),
        remoteId: isValidUuid ? Value(remoteId) : const Value.absent(),
        deleted: Value(r['deleted'] as bool? ?? false),
      );

      if (local == null) {
        // Validate remote data before inserting
        if (await _validateRemoteOrderData(r)) {
          ordersToInsert.add(companion);
        } else {
          await _log(
            status: 'remote_data_invalid',
            message: 'Skipping insert due to invalid remote data',
            orderId: localId,
            metadata: {'remoteId': remoteId, 'validationFailed': true},
          );
        }
      } else if (_conflict.prefersRemote(remoteUpdatedAt, local.updatedAt)) {
        // Validate remote data before updating
        if (await _validateRemoteOrderData(r)) {
          ordersToUpdate.add(companion);
        } else {
          await _log(
            status: 'remote_data_invalid',
            message: 'Skipping update due to invalid remote data',
            orderId: localId,
            metadata: {'remoteId': remoteId, 'validationFailed': true},
          );
        }
      }

      appliedCount++;
      if (appliedCount % 5 == 0) {
        await _yield();
      }
    }

    // Apply all inserts and updates in a single transaction
    if (ordersToInsert.isNotEmpty || ordersToUpdate.isNotEmpty) {
      await _yield();
      PerformanceLogger.startTiming('sync.batchUpsertOrders');
      await _ordersDao.batchUpsertOrders(ordersToInsert, ordersToUpdate);
      PerformanceLogger.endTiming(
        'sync.batchUpsertOrders',
        context:
            '${ordersToInsert.length} inserts, ${ordersToUpdate.length} updates',
      );

      // Verify measurements were synced correctly
      await _verifyMeasurementsAfterSync(ordersToInsert, ordersToUpdate);

      await _yield();
    }

    // 2) Push local → remote
    PerformanceLogger.startTiming('sync.pushLocalToRemote');
    int pushed = 0;
    for (final o in localChanged) {
      try {
        num _capMoney(num value) {
          const num maxAbs = 99999999.99;
          if (value > maxAbs) return maxAbs;
          if (value < -maxAbs) return -maxAbs;
          return num.parse(value.toStringAsFixed(2));
        }

        final cappedTotal = _capMoney(o.total);
        final cappedPaid = _capMoney(o.paid);
        final cappedRemaining = _capMoney(o.remaining);
        final bool localIdIsUuid = _looksLikeUuid(o.id);

        final orderWithGarments = await _ordersDao.getOrderByIdWithGarments(
          o.id,
        );
        final garments = orderWithGarments?.garments ?? [];
        final garmentsWithTypeInfo = <Map<String, dynamic>>[];
        for (final garment in garments) {
          try {
            final garmentType = garment.type;

            garmentsWithTypeInfo.add({
              'type': garment.type.name,
              'quantity': garment.quantity,
              'notes': garment.notes,
              'rate': garment.rate,
              'garment_type_info': {
                'name': garmentType.name,
                'display_name': garmentType.displayName,
                'measurement_fields': garmentType.measurementFields,
                'measurement_labels': garmentType.measurementLabels,
                'is_built_in': garmentType.isBuiltIn,
                'is_active': garmentType.isActive,
                'sort_order': garmentType.sortOrder,
              },
            });
          } catch (e) {
            garmentsWithTypeInfo.add({
              'type': garment.type.name,
              'quantity': garment.quantity,
              'notes': garment.notes,
              'rate': garment.rate,
              'garment_type_info': {
                'name': garment.type.name,
                'display_name': garment.type.displayName,
                'measurement_fields': [],
                'measurement_labels': {},
                'is_built_in': false,
                'is_active': true,
                'sort_order': 999,
              },
            });
          }
        }

        final attachments = await _ordersDao.getAttachmentsForOrder(o.id);

        // Log measurement push for debugging
        if (o.measurements != null && o.measurements!.isNotEmpty) {
          await _log(
            status: 'measurements_pushing',
            message: 'Pushing measurements for order ${o.orderNumber}',
            orderId: o.id,
            metadata: {
              'measurementsLength': o.measurements!.length,
              'measurementsPreview': o.measurements!.substring(
                0,
                o.measurements!.length > 100 ? 100 : o.measurements!.length,
              ),
            },
          );
        }

        final payload = {
          'local_id': o.id,
          'order_number': o.orderNumber,
          'customer_name': o.customerName,
          'phone': o.phone,
          'address': o.address,
          'order_received_at': o.orderReceivedAt.toIso8601String(),
          'delivery_date': o.deliveryDate.toIso8601String().split('T')[0],
          'status': o.status,
          'notes': o.notes,
          'measurements': _validateAndDecodeMeasurements(o.measurements),
          'total': cappedTotal,
          'paid': cappedPaid,
          'remaining': cappedRemaining,
          'garments': garmentsWithTypeInfo,
          'attachments': attachments
              .map(
                (a) => {
                  'file_name': a.fileName,
                  'file_path': a.filePath,
                  'mime_type': a.mimeType,
                  'file_size': a.fileSize,
                  'uploaded': a.uploaded,
                  'remote_url': a.remoteUrl,
                },
              )
              .toList(),
          'deleted': o.deleted,
          'created_at': o.createdAt.toIso8601String(),
          'updated_at': o.updatedAt.toIso8601String(),
          'owner': uid,
        };
        if (!localIdIsUuid) {
          // Avoid sending non-uuid local_id to RPC/REST targets that expect uuid
          payload.remove('local_id');
        }

        String? remoteId;
        if (localIdIsUuid) {
          // REST upsert using local_id as conflict key
          try {
            final row = await _sp
                .from('orders')
                .upsert(payload, onConflict: 'local_id')
                .select('id')
                .maybeSingle()
                .timeout(const Duration(seconds: 10));
            remoteId = row?['id']?.toString();
          } catch (e) {
            await _log(
              status: 'order_push_failed',
              message: 'Failed to push order (timeout or network): $e',
              orderId: o.id,
              metadata: {
                'hasGarments': garments.isNotEmpty,
                'hasMeasurements': o.measurements != null,
                'attachmentsCount': attachments.length,
                'payloadSize': jsonEncode(payload).length,
              },
            );
            continue;
          }
        } else {
          // Non-UUID: use upsert with order_number as conflict key
          try {
            final row = await _sp
                .from('orders')
                .upsert(payload, onConflict: 'order_number,owner')
                .select('id')
                .maybeSingle()
                .timeout(const Duration(seconds: 10));
            remoteId = row?['id']?.toString();
          } catch (e) {
            await _log(
              status: 'order_push_failed',
              message: 'Failed to push order (timeout or network): $e',
              orderId: o.id,
              metadata: {
                'hasGarments': garments.isNotEmpty,
                'hasMeasurements': o.measurements != null,
                'attachmentsCount': attachments.length,
                'payloadSize': jsonEncode(payload).length,
              },
            );
            continue;
          }
        }

        if (remoteId == null || !_looksLikeUuid(remoteId)) {
          // Attempt to fetch by local_id to obtain server id (only if uuid)
          if (_looksLikeUuid(o.id)) {
            try {
              final fetched = await _sp
                  .from('orders')
                  .select('id')
                  .eq('owner', uid)
                  .eq('local_id', o.id)
                  .order('updated_at', ascending: false)
                  .limit(1)
                  .maybeSingle()
                  .timeout(const Duration(seconds: 10));
              remoteId = fetched?['id']?.toString();
            } catch (_) {}
          }
        }

        if (remoteId == null || !_looksLikeUuid(remoteId)) {
          await _log(
            status: 'order_push_failed',
            message: 'No server id',
            orderId: o.id,
          );
          continue;
        }

        await _ordersDao.markOrderSynced(o.id, remoteId, DateTime.now());

        try {
          await _ensureServerOrderTotals(
            remoteId: remoteId,
            total: cappedTotal.toDouble(),
            paid: cappedPaid.toDouble(),
            remaining: cappedRemaining.toDouble(),
          );
        } catch (e) {}

        try {
          await _imageAttachmentService.uploadPendingAttachments(o.id);
        } catch (e) {}

        try {
          await _pushUpdatedAttachmentsJson(o.id);
        } catch (e) {}

        pushed++;
        if (pushed % 5 == 0) {
          await _yield();
        }
      } catch (e) {
        await _log(
          status: 'order_push_failed',
          message: e.toString(),
          orderId: o.id,
        );
      }
    }
    PerformanceLogger.endTiming(
      'sync.pushLocalToRemote',
      context: '$pushed orders pushed',
    );

    await _setCursor(_cursorOrders, DateTime.now().toUtc());
  }

  /// After uploads, update the server order row's attachments JSON so it includes
  /// the latest remote URLs and uploaded flags for each attachment
  Future<void> _pushUpdatedAttachmentsJson(String localOrderId) async {
    try {
      final currentAttachments = await _ordersDao.getAttachmentsForOrder(
        localOrderId,
      );

      final attachmentsJson = currentAttachments
          .map(
            (a) => {
              'file_name': a.fileName,
              'file_path': a.filePath,
              'mime_type': a.mimeType,
              'file_size': a.fileSize,
              'uploaded': a.uploaded,
              'remote_url': a.remoteUrl,
            },
          )
          .toList();

      final session = _sp.auth.currentSession;
      // Prefer updating by server id if available
      final localOrder = await _ordersDao.getOrderById(localOrderId);
      final String? remoteId = localOrder?.remoteId;
      if (remoteId != null && _looksLikeUuid(remoteId)) {
        await _sp
            .from('orders')
            .update({
              'attachments': attachmentsJson,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', remoteId)
            .maybeSingle();
      } else if (_looksLikeUuid(localOrderId)) {
        await _sp
            .from('orders')
            .update({
              'attachments': attachmentsJson,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('local_id', localOrderId)
            .maybeSingle();
        if (session != null) {
          await _sp
              .from('orders')
              .update({
                'attachments': attachmentsJson,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('local_id', localOrderId)
              .eq('owner', session.user.id)
              .select('id')
              .maybeSingle();
        }
      } // else: skip to avoid invalid uuid errors; SyncEngine will retry after remoteId set
    } catch (e) {
      // Swallow to keep sync resilient
      await _log(
        status: 'attachments_update_failed',
        message: 'Failed to push updated attachments JSON: $e',
        orderId: localOrderId,
      );
    }
  }

  /// Validate and decode measurements JSON with error handling
  dynamic _validateAndDecodeMeasurements(String? measurements) {
    if (measurements == null || measurements.isEmpty) {
      return null;
    }

    try {
      // Check if it's valid JSON and not too large
      if (measurements.length > 10000) {
        // 10KB limit
        // Log synchronously to avoid async issues
        print(
          '[SyncEngine] Measurements JSON too large: ${measurements.length} chars',
        );
        return null;
      }

      final decoded = jsonDecode(measurements);

      // Validate that it's a Map with reasonable structure
      if (decoded is Map && decoded.isNotEmpty) {
        return decoded;
      }

      return null;
    } catch (e) {
      // Log synchronously to avoid async issues
      print('[SyncEngine] Failed to decode measurements JSON: $e');
      return null;
    }
  }

  Future<void> _ensureServerOrderTotals({
    required String remoteId,
    required double total,
    required double paid,
    required double remaining,
  }) async {
    final uid = _sp.auth.currentUser?.id;
    if (uid == null || !_looksLikeUuid(remoteId)) return;
    await _sp
        .from('orders')
        .update({
          'total': total,
          'paid': paid,
          'remaining': remaining,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', remoteId)
        .eq('owner', uid)
        .select('id')
        .maybeSingle()
        .timeout(const Duration(seconds: 2));
  }

  /// Validate remote order data before applying it locally
  Future<bool> _validateRemoteOrderData(Map<String, dynamic> record) async {
    try {
      // Basic field validation
      final requiredFields = [
        'id',
        'order_number',
        'customer_name',
        'phone',
        'order_received_at',
        'delivery_date',
        'created_at',
        'updated_at',
      ];

      for (final field in requiredFields) {
        if (!record.containsKey(field) || record[field] == null) {
          await _log(
            status: 'validation_failed',
            message: 'Missing required field: $field',
            metadata: {'field': field, 'recordKeys': record.keys.toList()},
          );
          return false;
        }
      }

      // Validate measurements JSON if present
      final measurements = record['measurements'];
      if (measurements != null) {
        if (measurements is String &&
            measurements.isNotEmpty &&
            measurements != '{}') {
          try {
            final decoded = jsonDecode(measurements);
            if (decoded is! Map) {
              await _log(
                status: 'validation_failed',
                message: 'Invalid measurements format: not a Map',
                metadata: {'measurementsType': decoded.runtimeType.toString()},
              );
              return false;
            }

            // Check for reasonable size
            final encodedSize = jsonEncode(decoded).length;
            if (encodedSize > 10000) {
              // 10KB limit
              await _log(
                status: 'validation_failed',
                message: 'Measurements too large: ${encodedSize} bytes',
                metadata: {'size': encodedSize, 'limit': 10000},
              );
              return false;
            }
          } catch (e) {
            await _log(
              status: 'validation_failed',
              message: 'Invalid measurements JSON: $e',
              metadata: {'measurements': measurements.substring(0, 100)},
            );
            return false;
          }
        }
      }

      // Validate garments JSON if present
      final garments = record['garments'];
      if (garments != null) {
        if (garments is String && garments.isNotEmpty && garments != '[]') {
          try {
            final decoded = jsonDecode(garments);
            if (decoded is! List) {
              await _log(
                status: 'validation_failed',
                message: 'Invalid garments format: not a List',
                metadata: {'garmentsType': decoded.runtimeType.toString()},
              );
              return false;
            }

            // Check for reasonable size and count
            if (decoded.length > 50) {
              // Max 50 garments per order
              await _log(
                status: 'validation_failed',
                message: 'Too many garments: ${decoded.length}',
                metadata: {'garmentCount': decoded.length, 'limit': 50},
              );
              return false;
            }

            final encodedSize = garments.length;
            if (encodedSize > 50000) {
              // 50KB limit
              await _log(
                status: 'validation_failed',
                message: 'Garments data too large: ${encodedSize} bytes',
                metadata: {'size': encodedSize, 'limit': 50000},
              );
              return false;
            }
          } catch (e) {
            await _log(
              status: 'validation_failed',
              message: 'Invalid garments JSON: $e',
              metadata: {'garments': garments.substring(0, 100)},
            );
            return false;
          }
        }
      }

      // Validate numeric fields
      final total = record['total'];
      final paid = record['paid'];
      final remaining = record['remaining'];

      if (total != null && total is! num) {
        await _log(
          status: 'validation_failed',
          message: 'Invalid total format: ${total.runtimeType}',
          metadata: {'total': total},
        );
        return false;
      }

      if (paid != null && paid is! num) {
        await _log(
          status: 'validation_failed',
          message: 'Invalid paid format: ${paid.runtimeType}',
          metadata: {'paid': paid},
        );
        return false;
      }

      if (remaining != null && remaining is! num) {
        await _log(
          status: 'validation_failed',
          message: 'Invalid remaining format: ${remaining.runtimeType}',
          metadata: {'remaining': remaining},
        );
        return false;
      }

      return true;
    } catch (e) {
      await _log(
        status: 'validation_error',
        message: 'Error during remote data validation: $e',
        metadata: {'exception': e.toString()},
      );
      return false;
    }
  }

  /// Verify measurements were synced correctly after batch upsert
  Future<void> _verifyMeasurementsAfterSync(
    List<OrdersCompanion> ordersInserted,
    List<OrdersCompanion> ordersUpdated,
  ) async {
    try {
      int totalWithMeasurements = 0;
      int totalVerified = 0;

      final allOrders = [...ordersInserted, ...ordersUpdated];

      for (final orderCompanion in allOrders) {
        // Only verify orders that had measurements in the sync
        if (orderCompanion.measurements.present &&
            orderCompanion.measurements.value != null &&
            orderCompanion.measurements.value!.isNotEmpty) {
          totalWithMeasurements++;

          // Read back from database to verify
          final orderId = orderCompanion.id.value;
          final dbOrder = await _ordersDao.getOrderById(orderId);

          if (dbOrder != null) {
            final decodedResult = _ordersDao.decodeOrderMeasurements(dbOrder);
            final measurements = decodedResult.getData();

            if (measurements.isNotEmpty) {
              totalVerified++;

              await _log(
                status: 'measurements_verified',
                message:
                    'Order ${dbOrder.orderNumber} measurements verified after sync',
                orderId: orderId,
                metadata: {
                  'measurementsCount': measurements.length,
                  'measurementFields': measurements.keys.take(5).join(', '),
                },
              );
            } else {
              await _log(
                status: 'measurements_verification_failed',
                message:
                    'Order ${dbOrder.orderNumber} has empty measurements after sync',
                orderId: orderId,
                metadata: {
                  'rawMeasurements': dbOrder.measurements?.substring(
                    0,
                    dbOrder.measurements!.length > 100
                        ? 100
                        : dbOrder.measurements!.length,
                  ),
                },
              );
            }
          }
        }
      }

      if (totalWithMeasurements > 0) {
        await _log(
          status: 'measurements_sync_summary',
          message: 'Measurements verification complete',
          metadata: {
            'totalWithMeasurements': totalWithMeasurements,
            'totalVerified': totalVerified,
            'verificationRate': totalWithMeasurements > 0
                ? '${(totalVerified / totalWithMeasurements * 100).toStringAsFixed(1)}%'
                : '0%',
          },
        );
      }
    } catch (e) {
      await _log(
        status: 'measurements_verification_error',
        message: 'Error verifying measurements after sync: $e',
        metadata: {'exception': e.toString()},
      );
    }
  }

  // Garments sync removed - garments are stored as JSON in orders table
}
