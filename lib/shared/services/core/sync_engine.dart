import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../validation/input_validation_service.dart';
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
    // No-op: Using built-in garment types, no external sync needed
    await _setCursor(_cursorGarmentTypes, DateTime.now().toUtc());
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
        // Garments are stored as JSON in orders table - no separate sync needed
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
        // Garments are stored as JSON in orders table - no separate sync needed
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
        // Garments are stored as JSON in orders table - no separate garments table needed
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

  // Garments sync removed - garments are stored as JSON in orders table
}
