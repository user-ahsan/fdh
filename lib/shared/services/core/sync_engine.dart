import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../models/network_operation.dart';
import '../../models/sync_log.dart' as sync_log_models;
import '../media/image_attachment_service.dart';
import '../network/network_operation_queue_service.dart';
import '../validation/input_validation_service.dart';
import 'error_handling_service.dart';
import 'performance_logger.dart';
import 'sync_conflict.dart';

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
    final isError = status.contains('error') || status.contains('failed');

    if (isError) {
      ErrorHandlingService.handleError(
        message,
        type: ErrorType.sync,
        context: 'SyncEngine:$status',
        metadata: metadata,
      );
    }
  }

  /// Records a resolved conflict in the sync log so every conflict
  /// decision is auditable. Never throws: logging must not break a
  /// sync cycle.
  Future<void> _recordConflict(ResolvedConflict resolved) async {
    try {
      final log = sync_log_models.SyncLog.conflict(
        orderId: resolved.orderId,
        resolutionStatus: resolved.logStatus,
        description: resolved.description,
      );
      await _ordersDao.insertSyncLog(
        SyncLogsCompanion(
          id: Value(InputValidationService.generateSafeId()),
          orderId: Value(log.orderId),
          status: Value(log.status),
          errorMessage: Value(log.errorMessage),
          attemptCount: const Value(0),
          createdAt: Value(log.createdAt),
          lastAttemptAt: Value(log.lastAttemptAt),
        ),
      );
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to record sync conflict: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'SyncEngine._recordConflict',
      );
    }
  }

  Future<void> syncAll({bool syncAttachments = true}) async {
    // Skip if sync already in progress (mutex pattern)
    if (_globalInProgress) {
      await _log(
        status: 'sync_skipped',
        message: 'A global sync is already in progress',
      );
      return;
    }

    // Debounce: Skip if last sync was less than 5 seconds ago
    final now = DateTime.now();
    if (_lastSyncTime != null &&
        now.difference(_lastSyncTime!) < _syncDebounce) {
      await _log(
        status: 'sync_debounced',
        message: 'Sync requested too frequently, skipping',
      );
      return;
    }

    _lastSyncTime = now;
    _globalInProgress = true;

    PerformanceLogger.startTiming('sync.total');

    try {
      final session = _sp.auth.currentSession;
      if (session == null) {
        throw Exception('User not authenticated');
      }

      await _log(status: 'sync_started', message: 'Starting global sync cycle');

      final orderCursor = await _getCursor(_cursorOrders);
      final garmentTypesCursor = await _getCursor(_cursorGarmentTypes);

      final batchStart = DateTime.now().toUtc();

      // Run both sync operations in parallel for better performance
      await Future.wait([
        _syncGarmentTypes(since: garmentTypesCursor)
            .catchError((e) {
              _log(
                status: 'garment_types_sync_failed',
                message: 'Garment types sync failed: $e',
              );
            })
            .whenComplete(() {
              PerformanceLogger.endTiming('syncAll.garmentTypes');
            }),
        _syncOrdersAndGarments(since: orderCursor, syncAttachments: syncAttachments)
            .catchError((e) {
              _log(
                status: 'orders_sync_failed',
                message: 'Orders sync failed: $e',
              );
            })
            .whenComplete(() {
              PerformanceLogger.endTiming('syncAll.ordersAndGarments');
            }),
      ]);

      await _setCursor(_cursorOrders, batchStart);
      await _log(
        status: 'sync_completed',
        message: 'Global sync completed successfully',
      );
      PerformanceLogger.endTiming('sync.total', context: 'completed');
    } catch (e, stack) {
      _log(status: 'sync_failed', message: 'Sync operation failed: $e');
      PerformanceLogger.endTiming('sync.total', context: 'failed');
      ErrorHandlingService.handleError(
        'Global sync failed: $e',
        type: ErrorType.sync,
        context: 'SyncEngine.syncAll',
        stackTrace: stack,
      );
    } finally {
      _globalInProgress = false;
    }
  }

  Future<void> _yield() async => Future.value();

  // Settings sync removed

  // ====================== Garment Types =========================
  Future<void> _syncGarmentTypes({DateTime? since}) async {
    final uid = _sp.auth.currentUser?.id;
    if (uid == null) return;

    // TODO: Implement actual garment type sync logic
    // For now, just set the cursor if it's null to prevent repeated full fetches
    if (since != null) {
      return;
    }

    await _setCursor(_cursorGarmentTypes, DateTime.now().toUtc());
  }

  // ====================== Orders & Garments =========================
  Future<void> _syncOrdersAndGarments({DateTime? since, bool syncAttachments = true}) async {
    final uid = _sp.auth.currentUser?.id;
    if (uid == null) return;

    await _log(
      status: 'sync_orders_garments_started',
      message: 'Since: ${since?.toIso8601String() ?? 'beginning'}',
      metadata: {'since': since?.toIso8601String()},
    );

    PerformanceLogger.startTiming('sync.fetchCursor');
    // final since = await _getCursor(_cursorOrders); // This is now passed as an argument
    PerformanceLogger.endTiming('sync.fetchCursor');

    PerformanceLogger.startTiming('sync.fetchRemoteOrders');
    final remoteOrders = <dynamic>[];

    try {
      // Paginated fetch: up to 5 pages of 50 orders each (250 max)
      // Prevents silently missing older changes when >50 orders changed
      const pageSize = 50;
      const maxPages = 5;
      var pagesFetched = 0;

      while (pagesFetched < maxPages) {
        final results = await _sp
            .from('orders')
            .select(
              'id, local_id, order_number, customer_name, phone, address, order_received_at, delivery_date, status, notes, measurements, garments, total, paid, remaining, created_at, updated_at, deleted',
            )
            .eq('owner', uid)
            .order('updated_at', ascending: false)
            .range(pagesFetched * pageSize, (pagesFetched + 1) * pageSize - 1)
            .timeout(
              const Duration(seconds: 5),
              onTimeout: () {
                PerformanceLogger.logNetworkOperation(
                  'Orders fetch page $pagesFetched',
                  const Duration(seconds: 5),
                  endpoint: 'orders',
                );
                return [];
              },
            );

        if (results.isEmpty) break;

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
          // If this page had filtered results < page size, no more relevant pages
          if (filtered.length < results.length) break;
        } else {
          remoteOrders.addAll(results);
        }

        pagesFetched++;
        // If we got fewer than pageSize, we've reached the end
        if (results.length < pageSize) break;

        await _yield();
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
    final localAll = await _ordersDao.getAllOrders();
    final localChanged = localAll.where((o) {
      final changedSince = since == null || o.updatedAt.isAfter(since);
      final pending = o.syncStatus != 'synced';
      final notDeleted = !o.deleted;
      
      bool needsPush = (changedSince || pending) && notDeleted;

      // Fix "Echo Chamber" bug: If it was pulled via RealtimeSyncService, or is in the
      // current `remoteOrders` fetch, we ensure we DO NOT push it back to the server.
      if (needsPush && o.remoteId != null) {
        final remoteRecord = remoteOrders.cast<Map<String, dynamic>>().firstWhere(
           (r) => r['id'] == o.remoteId, 
           orElse: () => <String, dynamic>{},
        );
        if (remoteRecord.isNotEmpty) {
           final remoteTs = DateTime.tryParse(remoteRecord['updated_at'] as String? ?? '');
           // If local timestamp is exactly equal to or older than remote timestamp, no need to push
           if (remoteTs != null && !o.updatedAt.isAfter(remoteTs)) {
             needsPush = false;
           }
        }
      }

      return needsPush;
    }).toList();
    PerformanceLogger.endTiming(
      'sync.fetchLocalOrders',
      context: '${localAll.length} total, ${localChanged.length} changed',
    );

    // Index local by id and remoteId
    final localById = <String, Order>{for (final o in localAll) o.id: o};
    final localByRemoteId = <String, Order>{};
    for (final o in localAll) {
      final rid = o.remoteId;
      if (rid != null) {
        localByRemoteId[rid] = o;
      }
    }

    double asDouble(dynamic value) {
      if (value == null) return 0;
      if (value is num) return value.toDouble();
      if (value is String) {
        final parsed = double.tryParse(value);
        return parsed ?? 0.0;
      }
      return 0;
    }

    // Collect all database operations to batch them
    final ordersToInsert = <OrdersCompanion>[];
    final ordersToUpdate = <OrdersCompanion>[];

    await _yield();

    // 1) Apply remote → local (collect operations)
    var appliedCount = 0;
    for (final r in remoteOrders) {
      final remoteId = r['id'] as String;
      final localId =
          (r['local_id'] as String?) ??
          localByRemoteId[remoteId]?.id ??
          remoteId;
      final remoteUpdatedAt = DateTime.parse(
        r['updated_at'] as String,
      );

      final local = localById[localId];

      // Only set remoteId if it's a valid UUID to avoid type mismatch errors
      final isValidUuid = _looksLikeUuid(remoteId);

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
        total: Value(asDouble(r['total'])),
        paid: Value(asDouble(r['paid'])),
        remaining: Value(asDouble(r['remaining'])),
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
      } else {
        // Both sides changed the same order: resolve the conflict
        // and record the decision in the sync log so it is auditable.
        // Server wins for deletions, last write wins for edits, and
        // an exact timestamp tie goes to the server.
        final remoteDeleted = r['deleted'] as bool? ?? false;
        final resolved = remoteDeleted
            ? _conflict.resolveDelete(
                orderId: localId,
                localUpdatedAt: local.updatedAt,
                remoteUpdatedAt: remoteUpdatedAt,
              )
            : _conflict.resolveEdit(
                orderId: localId,
                localUpdatedAt: local.updatedAt,
                remoteUpdatedAt: remoteUpdatedAt,
              );
        if (remoteUpdatedAt != local.updatedAt || remoteDeleted) {
          await _recordConflict(resolved);
        }
        if (resolved.resolution != ConflictResolution.localWins) {
          // Server wins, including for deletions: the remote
          // companion carries deleted=true, so applying it marks the
          // local copy deleted while preserving the row. The local
          // row is never hard deleted by a sync conflict.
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
        // Local wins: the local copy is newer, the push phase below
        // uploads it to the server.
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

    // Prepare batch fetching to avoid N+1 queries during local->remote sync
    final localChangedIds = localChanged.map((o) => o.id).toList();
    
    // Batch fetch garments for changed orders
    // The previous code used _ordersDao.getOrderByIdWithGarments(o.id) which caused N+1. 
    // Wait, getOrderByIdWithGarments isn't directly exposed for batches yet, but we know garments are in the Order table as JSON. 
    // Looking at the implementation of getOrderByIdWithGarments: 
    // It basically queries the order, parses the garments JSON, and returns an OrderWithGarments object.
    // If the garments are already on the `Order` object (as JSON string), we can decode them directly without a db query!
    
    // Batch fetch attachments to prevent N+1 queries
    PerformanceLogger.startTiming('sync.fetchAttachmentsBatch');
    final allAttachments = await _ordersDao.getAttachmentsForOrders(localChangedIds);
    final attachmentsByOrder = <String, List<Attachment>>{};
    for (var a in allAttachments) {
      attachmentsByOrder.putIfAbsent(a.orderId, () => []).add(a);
    }
    PerformanceLogger.endTiming('sync.fetchAttachmentsBatch');

    PerformanceLogger.startTiming('sync.pushLocalToRemote');
    var pushed = 0;
    for (final o in localChanged) {
      try {
        num capMoney(num value) {
          const num maxAbs = 99999999.99;
          if (value > maxAbs) return maxAbs;
          if (value < -maxAbs) return -maxAbs;
          return num.parse(value.toStringAsFixed(2));
        }

        final cappedTotal = capMoney(o.total);
        final cappedPaid = capMoney(o.paid);
        final cappedRemaining = capMoney(o.remaining);
        final localIdIsUuid = _looksLikeUuid(o.id);

        // Batch decoded Garments
        // garments are stored on 'o.garments' directly as JSON
        final decodedGarmentsResult = _ordersDao.decodeGarments(o.garments);
        final garments = decodedGarmentsResult.hasCorruption ? [] : decodedGarmentsResult.getData();
        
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

        final attachments = attachmentsByOrder[o.id] ?? [];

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

        // CRITICAL FIX: Do NOT send remote_id to RPC to avoid type-mismatch exceptions
        payload.remove('remote_id');

        String? remoteId;
        
        // 1. Try RPC upsert if local_id is UUID
        if (localIdIsUuid) {
          try {
            final rpcResp = await _sp.rpc('upsert_order', params: {'payload': payload})
                .timeout(const Duration(seconds: 15));
                
            if (rpcResp is List && rpcResp.isNotEmpty) {
              remoteId = (rpcResp.first['id'] as String?) ?? remoteId;
            } else if (rpcResp is Map) {
              remoteId = (rpcResp['id'] as String?) ?? remoteId;
            }
          } catch (e) {
            await _log(
              status: 'rpc_upsert_failed',
              message: 'RPC upsert_order failed: $e, falling back to REST',
              orderId: o.id,
            );
          }
        }

        // 2. Fallback to direct upsert if RPC didn't yield an id
        if (remoteId == null) {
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
              final queueService = NetworkOperationQueueService(_ordersDao);
              await queueService.enqueue(
                operationType: NetworkOperationType.orderSync,
                entityId: o.id,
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
              final queueService = NetworkOperationQueueService(_ordersDao);
              await queueService.enqueue(
                operationType: NetworkOperationType.orderSync,
                entityId: o.id,
              );
              continue;
            }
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
          final queueService = NetworkOperationQueueService(_ordersDao);
          await queueService.enqueue(
            operationType: NetworkOperationType.orderSync,
            entityId: o.id,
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

        if (syncAttachments) {
          try {
            await _imageAttachmentService.uploadPendingAttachments(o.id);
          } catch (e) {}

          try {
            await _pushUpdatedAttachmentsJson(o.id);
          } catch (e) {}
        }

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
        final queueService = NetworkOperationQueueService(_ordersDao);
        await queueService.enqueue(
          operationType: NetworkOperationType.orderSync,
          entityId: o.id,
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
      final remoteId = localOrder?.remoteId;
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
                message: 'Measurements too large: $encodedSize bytes',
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
                message: 'Garments data too large: $encodedSize bytes',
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
      var totalWithMeasurements = 0;
      var totalVerified = 0;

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
