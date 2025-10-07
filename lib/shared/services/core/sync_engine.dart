import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../validation/input_validation_service.dart';
import '../../models/garment_type.dart';
import 'error_handling_service.dart';
import 'settings_service.dart';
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
  static const bool _verboseLogging = false;
  final ImageAttachmentService _imageAttachmentService;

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
    final bool isEssential =
        isError ||
        status == 'start' ||
        status == 'end' ||
        status == 'order_pull' ||
        status == 'order_push' ||
        status == 'garment_pull' ||
        status == 'garment_push';

    if (isError || _verboseLogging) {
      ErrorHandlingService.handleError(
        message,
        type: isError ? ErrorType.sync : ErrorType.application,
        context: 'SyncEngine:$status',
        metadata: metadata,
      );
    }

    if (isEssential || _verboseLogging) {
      try {
        await _ordersDao.insertSyncLog(
          SyncLogsCompanion(
            id: Value(InputValidationService.generateSafeId()),
            orderId: Value(orderId ?? 'GLOBAL'),
            status: Value(status),
            errorMessage: Value(message),
            attemptCount: const Value(0),
            createdAt: Value(DateTime.now().toUtc()),
            lastAttemptAt: const Value.absent(),
          ),
        );
      } catch (_) {}
    }
  }

  Future<void> syncAll() async {
    if (_globalInProgress) {
      await _log(status: 'skip', message: 'Sync already in progress');
      return;
    }
    _globalInProgress = true;
    
    PerformanceLogger.startTiming('syncAll');
    
    // Authentication guard
    final session = _sp.auth.currentSession;
    if (session == null) {
      await _log(status: 'skip', message: 'Not authenticated');
      _globalInProgress = false;
      PerformanceLogger.endTiming('syncAll', context: 'not authenticated');
      return;
    }

    await _log(status: 'start', message: 'Sync batch started');
    final DateTime batchStart = DateTime.now().toUtc();

    // Settings syncing disabled after reducing settings scope

    try {
      PerformanceLogger.startTiming('syncGarmentTypes');
      await _syncGarmentTypes();
      PerformanceLogger.endTiming('syncGarmentTypes');
    } catch (e) {
      await _log(status: 'garment_types_error', message: e.toString());
    }

    try {
      PerformanceLogger.startTiming('syncOrdersAndGarments');
      await _syncOrdersAndGarments();
      PerformanceLogger.endTiming('syncOrdersAndGarments');
    } catch (e) {
      await _log(status: 'orders_error', message: e.toString());
    }

    await _log(status: 'end', message: 'Sync batch completed');
    // Optionally persist a global cursor
    await _setCursor('sync_cursor_last_batch', batchStart);
    _globalInProgress = false;
    
    PerformanceLogger.endTiming('syncAll', context: 'full sync completed');
  }

  Future<void> _yield() async {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }

  // Settings sync removed

  // ====================== Garment Types =========================
  Future<void> _syncGarmentTypes() async {
    final uid = _sp.auth.currentUser?.id;
    List<dynamic> remote = const [];
    try {
      remote = await _sp
          .from('garment_types')
          .select(
            'id,name,display_name,measurement_fields,measurement_labels,is_built_in,is_active,sort_order,owner,updated_at',
          )
          .or('is_built_in.eq.true')
          .order('is_active', ascending: false)
          .order('sort_order');
    } catch (_) {
      if (uid != null) {
        remote = await _sp
            .from('garment_types')
            .select(
              'id,name,display_name,measurement_fields,measurement_labels,is_built_in,is_active,sort_order,owner,updated_at',
            )
            .eq('owner', uid)
            .order('is_active', ascending: false)
            .order('sort_order');
      }
    }

    final localAll = SettingsService.getAllGarmentTypes();
    final Map<String, GarmentType> localById = {
      for (final t in localAll) t.id: t,
    };
    final Map<String, GarmentType> localByName = {
      for (final t in localAll) t.name: t,
    };

    // Apply remote → local for owner types (built-ins are already present)
    final List<GarmentType> remoteOwnerTypes = remote
        .map((j) => _safeType(j))
        .whereType<GarmentType>()
        .where((t) => !t.isBuiltIn)
        .toList();

    final List<GarmentType> merged = List<GarmentType>.from(localAll);
    for (final r in remoteOwnerTypes) {
      final existingById = localById[r.id];
      if (existingById != null) {
        final idx = merged.indexWhere((t) => t.id == r.id);
        if (idx >= 0) merged[idx] = r;
        continue;
      }

      // Match by name to avoid duplicates when server generated a new UUID
      final existingByName = localByName[r.name];
      if (existingByName != null && !existingByName.isBuiltIn) {
        final idx = merged.indexWhere((t) => t.id == existingByName.id);
        if (idx >= 0) merged[idx] = r; // replace local with remote version
        // Update indexes
        localById.remove(existingByName.id);
        localById[r.id] = r;
        localByName[r.name] = r;
        await _log(
          status: 'garment_type_pull',
          message: 'Reconciled ${r.name} by name',
        );
      } else {
        merged.add(r);
        await _log(status: 'garment_type_pull', message: 'Added ${r.name}');
      }
    }

    // De-duplicate customs by name; prefer entries with UUID ids
    final Map<String, GarmentType> customByName = {};
    for (final t in merged) {
      if (t.isBuiltIn) continue;
      final existing = customByName[t.name];
      if (existing == null) {
        customByName[t.name] = t;
      } else {
        final bool existingIsUuid = _looksLikeUuid(existing.id);
        final bool currentIsUuid = _looksLikeUuid(t.id);
        // Prefer UUID id; otherwise keep the first
        if (!existingIsUuid && currentIsUuid) {
          customByName[t.name] = t;
        }
      }
    }
    final List<GarmentType> custom = customByName.values.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    // Cache full server-preferred list (remote built-ins + owner customs) for priority usage
    final List<GarmentType> serverPreferred = [
      ...remote.map((j) => _safeType(j)).whereType<GarmentType>().toList(),
    ];
    await SettingsService.setCachedRemoteGarmentTypes(serverPreferred);
    // Keep minimal local customs for offline changes
    await SettingsService.setCustomGarmentTypes(custom);

    // Push local-only custom types to remote (owner)
    if (uid != null) {
      for (final t in custom) {
        final foundRemote = remoteOwnerTypes.any(
          (r) => r.id == t.id || r.name == t.name,
        );
        if (!foundRemote) {
          try {
            final String baseSlug = _slugify(
              t.name.isNotEmpty ? t.name : t.displayName,
            );
            final Map<String, dynamic> payload = {
              'name': t.name,
              'slug': baseSlug,
              'display_name': t.displayName,
              'measurement_fields': t.measurementFields,
              'measurement_labels': t.measurementLabels,
              'is_built_in': false,
              'is_active': t.isActive,
              'sort_order': t.sortOrder,
              'owner': uid,
            };
            // If local id is uuid, send it. Otherwise, try match existing by slug first
            if (_looksLikeUuid(t.id)) {
              payload['id'] = t.id;
            } else {
              final existing = await _findServerTypeBySlug(baseSlug, uid);
              if (existing != null && existing['id'] is String) {
                payload['id'] = existing['id'];
              }
            }

            try {
              await _sp
                  .from('garment_types')
                  .upsert(payload, onConflict: 'id')
                  .select('id');
            } on PostgrestException catch (e) {
              if (e.code == '23505' &&
                  (e.message.contains('slug') ||
                      e.details?.toString().contains('slug') == true)) {
                final uniqueSlug = await _generateAvailableSlug(baseSlug, uid);
                payload['slug'] = uniqueSlug;
                await _sp
                    .from('garment_types')
                    .upsert(payload, onConflict: 'id')
                    .select('id');
              } else {
                rethrow;
              }
            }

            await _log(
              status: 'garment_type_push',
              message: 'Uploaded ${t.name}',
            );
          } catch (e) {
            await _log(status: 'garment_type_failed', message: e.toString());
          }
        }
      }
    }

    await _setCursor(_cursorGarmentTypes, DateTime.now().toUtc());
  }

  GarmentType? _safeType(Map<String, dynamic> json) {
    try {
      return GarmentType(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        displayName:
            json['display_name']?.toString() ?? json['name']?.toString() ?? '',
        measurementFields:
            (json['measurement_fields'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        measurementLabels:
            (json['measurement_labels'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, v.toString()),
            ) ??
            {},
        isBuiltIn: json['is_built_in'] as bool? ?? false,
        isActive: json['is_active'] as bool? ?? true,
        sortOrder: json['sort_order'] as int? ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  String _slugify(String input) {
    final s = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return s.isEmpty ? 'garment-type' : s;
  }

  Future<Map<String, dynamic>?> _findServerTypeBySlug(
    String slug,
    String ownerId,
  ) async {
    try {
      final res = await _sp
          .from('garment_types')
          .select('id, slug')
          .eq('slug', slug)
          .eq('owner', ownerId)
          .maybeSingle();
      return res;
    } catch (_) {
      return null;
    }
  }

  Future<String> _generateAvailableSlug(String base, String ownerId) async {
    String candidate = base;
    int i = 2;
    while (true) {
      final exists = await _findServerTypeBySlug(candidate, ownerId);
      if (exists == null) return candidate;
      candidate = '${base}-$i';
      i++;
    }
  }

  // ====================== Orders & Garments =========================
  Future<void> _syncOrdersAndGarments() async {
    final uid = _sp.auth.currentUser?.id;
    if (uid == null) return;

    final since = await _getCursor(_cursorOrders);

    // Pull remote orders with pagination
    const int pageSize = 50;
    int offset = 0;
    final List<dynamic> remoteOrders = <dynamic>[];
    while (true) {
      var q = _sp
          .from('orders')
          .select(
            'id, local_id, order_number, customer_name, phone, address, order_received_at, delivery_date, status, notes, total, paid, remaining, created_at, updated_at, deleted',
          )
          .eq('owner', uid)
          .eq('deleted', false)
          // Prefer single-column ORDER BY that aligns with index idx_orders_delivery_date
          .order('delivery_date', ascending: true)
          .range(offset, offset + pageSize - 1);
      // Postgrest doesn't support chaining gt on ranged selects in some types; filter client-side
      final chunk = await q.timeout(const Duration(seconds: 8));
      final filtered = since == null
          ? chunk
          : chunk.where((row) {
              try {
                final ts = DateTime.parse(row['updated_at'] as String);
                return ts.isAfter(since);
              } catch (_) {
                return true;
              }
            }).toList();
      if (filtered.isEmpty && chunk.isEmpty) break;
      remoteOrders.addAll(filtered);
      offset += pageSize;
      await _yield();
      if (chunk.length < pageSize) break;
    }

    // Local orders (filter since cursor or unsynced)
    final List<Order> localAll = await _ordersDao.getAllOrders();
    final List<Order> localChanged = localAll.where((o) {
      final changedSince = since == null || o.updatedAt.isAfter(since);
      final pending = o.syncStatus != 'synced';
      return changedSince || pending;
    }).toList();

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

    // 1) Apply remote → local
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
      if (local == null) {
        // Insert new local order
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
          total: Value(_asDouble(r['total'])),
          paid: Value(_asDouble(r['paid'])),
          remaining: Value(_asDouble(r['remaining'])),
          createdAt: Value(DateTime.parse(r['created_at'] as String)),
          updatedAt: Value(remoteUpdatedAt),
          syncStatus: const Value('synced'),
          remoteId: Value(remoteId),
          deleted: Value(r['deleted'] as bool? ?? false),
        );
        await _ordersDao.insertOrder(companion, const []);
        await _log(
          status: 'order_pull',
          message: 'Pulled ${r['order_number']}',
          orderId: localId,
        );
        // Sync garments for this order
        await _syncGarmentsForOrder(localId, remoteId);
        appliedCount++;
        if (appliedCount % 10 == 0) {
          await _yield();
        }
        continue;
      }

      // Conflict resolution by updated_at
      if (_conflict.prefersRemote(remoteUpdatedAt, local.updatedAt)) {
        final companion = OrdersCompanion(
          id: Value(local.id),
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
          total: Value(_asDouble(r['total'])),
          paid: Value(_asDouble(r['paid'])),
          remaining: Value(_asDouble(r['remaining'])),
          createdAt: Value(DateTime.parse(r['created_at'] as String)),
          updatedAt: Value(remoteUpdatedAt),
          syncStatus: const Value('synced'),
          remoteId: Value(remoteId),
          deleted: Value(r['deleted'] as bool? ?? false),
        );
        await _ordersDao.updateOrder(companion);
        await _log(
          status: 'order_pull_update',
          message: 'Updated from server ${local.orderNumber}',
          orderId: local.id,
        );
        await _syncGarmentsForOrder(local.id, remoteId);
        appliedCount++;
        if (appliedCount % 10 == 0) {
          await _yield();
        }
      }
    }

    // 2) Push local → remote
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
          'total': cappedTotal,
          'paid': cappedPaid,
          'remaining': cappedRemaining,
          'garments': [],
          'attachments': [],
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
                .timeout(const Duration(seconds: 5));
            remoteId = row?['id']?.toString();
          } catch (e) {
            await _log(
              status: 'order_upsert_failed',
              message: e.toString(),
              orderId: o.id,
            );
          }
        } else {
          // Non-UUID: insert and let server generate id
          try {
            final row = await _sp
                .from('orders')
                .insert(payload)
                .select('id')
                .maybeSingle()
                .timeout(const Duration(seconds: 5));
            remoteId = row?['id']?.toString();
          } catch (e) {
            await _log(
              status: 'order_insert_failed',
              message: e.toString(),
              orderId: o.id,
            );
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
                  .timeout(const Duration(seconds: 5));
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
        await _log(
          status: 'order_push',
          message: 'Uploaded ${o.orderNumber}',
          orderId: o.id,
        );
        // Sync garments for this order after order exists remotely
        await _syncGarmentsForOrder(o.id, remoteId);
        // Ensure server totals are set (in case RPC omitted them)
        try {
          await _ensureServerOrderTotals(
            remoteId: remoteId,
            total: cappedTotal.toDouble(),
            paid: cappedPaid.toDouble(),
            remaining: cappedRemaining.toDouble(),
          );
        } catch (e) {
          await _log(
            status: 'amounts_sync_error',
            message: e.toString(),
            orderId: o.id,
          );
        }
        // Upload any pending attachments for this order
        try {
          await _imageAttachmentService.uploadPendingAttachments(o.id);
          await _log(
            status: 'attachments_uploaded',
            message: 'Uploaded pending attachments',
            orderId: o.id,
          );
        } catch (e) {
          await _log(
            status: 'attachments_error',
            message: e.toString(),
            orderId: o.id,
          );
        }
        // Push updated attachments JSON (includes remote URLs)
        try {
          await _pushUpdatedAttachmentsJson(o.id);
          await _log(
            status: 'attachments_json_push',
            message: 'Updated attachments JSON on server',
            orderId: o.id,
          );
        } catch (e) {
          await _log(
            status: 'attachments_json_error',
            message: e.toString(),
            orderId: o.id,
          );
        }
        pushed++;
        if (pushed % 10 == 0) {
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
        .timeout(const Duration(seconds: 5));
  }

  Future<void> _syncGarmentsForOrder(
    String localOrderId,
    String remoteOrderId,
  ) async {
    final uid = _sp.auth.currentUser?.id;
    if (uid == null) return;

    // Fetch remote garments for this order
    List<dynamic> remoteGarments = const [];
    try {
      remoteGarments =
          await (_sp
                  .from('garments')
                  .select(
                    'id, order_id, owner, type, quantity, measurements, notes, created_at, updated_at',
                  )
                  .eq('order_id', remoteOrderId)
                  .eq('owner', uid)
                  // Reduce sort keys to increase chance of index usage
                  .order('local_id', ascending: true))
              .timeout(const Duration(seconds: 8));
    } catch (_) {}

    final List<Garment> localGarments = await _ordersDao.getGarmentsForOrder(
      localOrderId,
    );
    final Map<String, Garment> localById = {
      for (final g in localGarments) g.id: g,
    };
    final Set<String> remoteIds = remoteGarments
        .map((g) => g['id'].toString())
        .toSet();

    // Remote → local
    for (final rg in remoteGarments) {
      final String gid = rg['id'] as String;
      if (!localById.containsKey(gid)) {
        final dynamic remoteType = rg['type'];
        final String storedType = remoteType is String
            ? remoteType
            : jsonEncode(remoteType ?? '');
        final dynamic remoteMeasurements = rg['measurements'];
        final String? storedMeasurements = remoteMeasurements == null
            ? null
            : (remoteMeasurements is String
                  ? remoteMeasurements
                  : jsonEncode(remoteMeasurements));
        final garment = GarmentsCompanion(
          id: Value(gid),
          orderId: Value(localOrderId),
          type: Value(storedType),
          quantity: Value((rg['quantity'] as int?) ?? 1),
          measurements: Value(storedMeasurements),
          notes: Value(rg['notes'] as String?),
          createdAt: Value(DateTime.parse(rg['created_at'] as String)),
          updatedAt: Value(DateTime.parse(rg['updated_at'] as String)),
        );
        await _ordersDao.insertGarment(garment);
        await _log(
          status: 'garment_pull',
          message: 'Pulled garment $gid',
          orderId: localOrderId,
        );
      }
    }

    // Local → remote
    for (final lg in localGarments) {
      if (!remoteIds.contains(lg.id)) {
        try {
          // 'type' is TEXT in Supabase → ensure a string is sent
          String typePayload;
          try {
            final decoded = jsonDecode(lg.type);
            typePayload = decoded is String ? decoded : lg.type;
          } catch (_) {
            typePayload = lg.type;
          }

          // 'measurements' is JSONB in Supabase → send decoded JSON if possible
          dynamic measurementsPayload;
          if (lg.measurements != null) {
            try {
              measurementsPayload = jsonDecode(lg.measurements!);
            } catch (_) {
              measurementsPayload = null;
            }
          }

          final payload = <String, dynamic>{
            'order_id': remoteOrderId,
            'owner': uid,
            'type': typePayload,
            'quantity': lg.quantity,
            'measurements': measurementsPayload,
            'notes': lg.notes,
            'created_at': lg.createdAt.toIso8601String(),
            'updated_at': lg.updatedAt.toIso8601String(),
          };
          if (_looksLikeUuid(lg.id)) {
            payload['id'] = lg.id;
          }
          await _sp
              .from('garments')
              .upsert(payload)
              .timeout(const Duration(seconds: 8));
          await _log(
            status: 'garment_push',
            message: 'Uploaded garment ${lg.id}',
            orderId: localOrderId,
          );
        } catch (e) {
          await _log(
            status: 'garment_push_failed',
            message: e.toString(),
            orderId: localOrderId,
          );
        }
      }
    }
  }
}
