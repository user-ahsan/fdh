import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:drift/drift.dart' show Value;
import 'package:uuid/uuid.dart';
import '../../orders/data/db/orders_dao.dart';
import '../../orders/data/db/app_database.dart';
import '../../../../shared/services/core/error_handling_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/services/core/performance_logger.dart';
import '../../../../shared/services/media/image_attachment_service.dart';
import '../../../../shared/models/garment_type.dart';

class SyncService {
  final OrdersDao _ordersDao;
  final SupabaseClient _supabase;
  final ImageAttachmentService _imageAttachmentService;
  bool _isSyncing = false; // prevent overlapping syncs

  // Cache for online status checks
  static bool? _cachedOnlineStatus;
  static DateTime? _lastOnlineCheck;

  bool _looksLikeUuid(String? value) {
    if (value == null) return false;
    final v = value.toLowerCase();
    final re = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      caseSensitive: false,
    );
    return re.hasMatch(v);
  }

  Future<void> _writeSyncLog({
    required String status,
    required String message,
    String? orderId,
    Map<String, Object?>? metadata,
  }) async {
    // Console log - only use ErrorHandlingService for actual errors
    if (status.contains('error') ||
        status.contains('failed') ||
        status.contains('exception')) {
      ErrorHandlingService.handleError(
        message,
        type: ErrorType.sync,
        context: 'SyncService:$status',
        metadata: metadata,
      );
    } else {
      // Use regular logging for info/success messages
      ErrorHandlingService.handleError(
        'SyncService:$status - $message',
        type: ErrorType.application,
        context: 'SyncService',
        metadata: metadata,
      );
    }

    // Persist to sync_logs table
    try {
      await _ordersDao.insertSyncLog(
        SyncLogsCompanion(
          id: Value(const Uuid().v4()),
          orderId: Value(orderId ?? 'GLOBAL'),
          status: Value(status),
          errorMessage: Value(message),
          attemptCount: const Value(0),
          createdAt: Value(DateTime.now().toUtc()),
          lastAttemptAt: const Value.absent(),
        ),
      );
    } catch (_) {
      // ignore persistence errors
    }
  }

  // Retry configuration - optimized for RLS performance issues
  static const int _maxRetries = 2; // Reduced retries for better performance
  static const Duration _baseDelay = Duration(
    seconds: 1,
  ); // Faster initial retry
  static const Duration _maxDelay = Duration(seconds: 10); // Shorter max delay

  SyncService(this._ordersDao, this._supabase)
    : _imageAttachmentService = ImageAttachmentService(_ordersDao);

  /// Backward-compatible entry: runs a sync and ignores the outcome.
  Future<void> syncPendingOrders() async {
    await syncPendingOrdersWithResult();
  }

  /// Runs sync and returns true if everything completed successfully.
  /// Returns false if skipped, offline, unauthenticated, or any order failed.
  Future<bool> syncPendingOrdersWithResult() async {
    DetailedLogger.methodEntry('syncPendingOrdersWithResult');
    PerformanceLogger.startTiming('syncPendingOrdersWithResult');

    try {
      if (_isSyncing) {
        DetailedLogger.sync('Sync already in progress, skipping new request');
        await _writeSyncLog(
          status: 'skipped',
          message: 'Sync already in progress, skipping new request',
        );
        PerformanceLogger.endTiming(
          'syncPendingOrdersWithResult',
          context: 'already in progress',
        );
        return false;
      }
      _isSyncing = true;

      // Check if user is authenticated before syncing
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        DetailedLogger.sync('Sync skipped: User not authenticated');
        await _writeSyncLog(
          status: 'skipped',
          message: 'Sync skipped: User not authenticated',
        );
        PerformanceLogger.endTiming(
          'syncPendingOrdersWithResult',
          context: 'not authenticated',
        );
        return false;
      }

      // Check online status quickly before starting
      PerformanceLogger.startTiming('isOnline');
      if (!await isOnline()) {
        DetailedLogger.sync('Sync skipped: Offline or database unreachable');
        await _writeSyncLog(
          status: 'skipped',
          message: 'Sync skipped: Offline or database unreachable',
        );
        PerformanceLogger.endTiming('isOnline');
        PerformanceLogger.endTiming(
          'syncPendingOrdersWithResult',
          context: 'offline',
        );
        return false;
      }
      PerformanceLogger.endTiming('isOnline');

      DetailedLogger.sync('Starting sync for pending orders');
      await _writeSyncLog(
        status: 'start',
        message: 'Starting sync for pending orders',
      );

      PerformanceLogger.startTiming('getPendingSyncOrders');
      final pendingOrders = await _ordersDao.getPendingSyncOrders();
      PerformanceLogger.endTiming(
        'getPendingSyncOrders',
        context: '${pendingOrders.length} orders',
      );

      DetailedLogger.sync(
        'Found ${pendingOrders.length} pending orders to sync',
        metadata: {
          'count': pendingOrders.length,
          'orderNumbers': pendingOrders.map((o) => o.orderNumber).toList(),
        },
      );

      await _writeSyncLog(
        status: 'queue',
        message: 'Found ${pendingOrders.length} pending orders to sync',
        metadata: {'count': pendingOrders.length},
      );

      // Handle deleted orders that need to be synced to server
      PerformanceLogger.startTiming('getDeletedOrdersPendingSync');
      final deletedOrders = await _ordersDao.getDeletedOrdersPendingSync();
      PerformanceLogger.endTiming(
        'getDeletedOrdersPendingSync',
        context: '${deletedOrders.length} deleted orders',
      );

      if (deletedOrders.isNotEmpty) {
        DetailedLogger.sync(
          'Found ${deletedOrders.length} deleted orders to sync',
          metadata: {
            'count': deletedOrders.length,
            'orderNumbers': deletedOrders.map((o) => o.orderNumber).toList(),
          },
        );

        await _writeSyncLog(
          status: 'deleted_queue',
          message: 'Found ${deletedOrders.length} deleted orders to sync',
          metadata: {'count': deletedOrders.length},
        );

        // Add deleted orders to the sync queue
        pendingOrders.addAll(deletedOrders);
      }

      int failedCount = 0;
      int successCount = 0;
      final List<String> syncedOrderIds = [];
      final Map<String, String> failedOrderIds = {};

      for (int i = 0; i < pendingOrders.length; i++) {
        final order = pendingOrders[i];
        DetailedLogger.sync(
          'Syncing order ${i + 1}/${pendingOrders.length}: ${order.orderNumber}',
          metadata: {
            'orderId': order.id,
            'orderNumber': order.orderNumber,
            'customerName': order.customerName,
          },
        );

        await _writeSyncLog(
          status: 'order_start',
          message: 'Syncing order ${order.orderNumber}',
          orderId: order.id,
        );

        try {
          PerformanceLogger.startTiming('syncOrder_${order.id}');

          // Handle deleted orders differently
          if (order.deleted) {
            await _syncDeletedOrder(order);
          } else {
            await _syncOrder(order);
          }

          PerformanceLogger.endTiming(
            'syncOrder_${order.id}',
            context: 'success',
          );
          successCount++;
          syncedOrderIds.add(order.id);

          DetailedLogger.success(
            order.deleted
                ? 'Deleted order synced successfully: ${order.orderNumber}'
                : 'Order synced successfully: ${order.orderNumber}',
            metadata: {'orderId': order.id, 'orderNumber': order.orderNumber},
          );
        } on Exception catch (e) {
          PerformanceLogger.endTiming(
            'syncOrder_${order.id}',
            context: 'failed: $e',
          );
          failedCount++;
          failedOrderIds[order.id] = e.toString();

          DetailedLogger.error(
            'Order sync failed: ${order.orderNumber}',
            exception: e,
            metadata: {'orderId': order.id, 'orderNumber': order.orderNumber},
          );
        }
      }

      // Batch update sync statuses for all orders at once
      if (syncedOrderIds.isNotEmpty || failedOrderIds.isNotEmpty) {
        await _ordersDao.batchUpdateSyncStatus(syncedOrderIds, failedOrderIds);
      }

      DetailedLogger.sync(
        'Sync completed',
        metadata: {
          'totalOrders': pendingOrders.length,
          'successCount': successCount,
          'failedCount': failedCount,
          'successRate': pendingOrders.isNotEmpty
              ? (successCount / pendingOrders.length * 100).toStringAsFixed(1)
              : '0',
        },
      );

      await _writeSyncLog(
        status: 'complete',
        message: 'Sync completed successfully',
      );

      PerformanceLogger.endTiming(
        'syncPendingOrdersWithResult',
        context: 'completed: $successCount/$failedCount',
      );
      return failedCount == 0;
    } catch (e) {
      DetailedLogger.error('Sync error: $e', exception: e);
      PerformanceLogger.endTiming(
        'syncPendingOrdersWithResult',
        context: 'error: $e',
      );

      // Log error but don't throw to prevent breaking the app
      ErrorHandlingService.handleError(
        'Sync error: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'SyncService.syncPendingOrders',
      );
      return false;
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _syncOrder(Order order) async {
    try {
      // Check authentication before syncing
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        ErrorHandlingService.handleError(
          'Order sync skipped: User not authenticated',
          type: ErrorType.authentication,
          context: 'SyncService._syncOrder',
        );
        return;
      }

      // Don't mark as syncing yet - will batch status updates

      // Get related data
      final garments = await _ordersDao.getGarmentsForOrder(order.id);
      final attachments = await _ordersDao.getAttachmentsForOrder(order.id);

      // Get garment type information for each garment
      final garmentsWithTypeInfo = <Map<String, dynamic>>[];
      for (final garment in garments) {
        try {
          GarmentType garmentType;

          if (garment.garmentType != null && garment.garmentType!.isNotEmpty) {
            garmentType = GarmentType.fromJson(
              Map<String, dynamic>.from(
                jsonDecode(garment.garmentType!) as Map,
              ),
            );
          } else {
            garmentType = GarmentType.fromString(garment.type);
          }

          garmentsWithTypeInfo.add({
            'type': garment.type,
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
          // Fallback if garment type not found or parse error
          garmentsWithTypeInfo.add({
            'type': garment.type,
            'quantity': garment.quantity,
            'notes': garment.notes,
            'rate': garment.rate,
            'garment_type_info': {
              'name': garment.type,
              'display_name': garment.type,
              'measurement_fields': [],
              'measurement_labels': {},
              'is_built_in': false,
              'is_active': true,
              'sort_order': 999,
            },
          });
        }
      }

      await _writeSyncLog(
        status: 'order_data',
        message:
            'Order ${order.orderNumber}: ${garments.length} garments, ${attachments.length} attachments',
        orderId: order.id,
      );

      // Debug attachment details
      for (final attachment in attachments) {
        await _writeSyncLog(
          status: 'attachment_debug',
          message:
              'Attachment ${attachment.fileName}: uploaded=${attachment.uploaded}, syncStatus=${attachment.syncStatus}, filePath=${attachment.filePath}',
          orderId: order.id,
        );
      }

      // Get current user for RLS - cache this for the entire sync operation
      final userId = session.user.id;

      // Prepare payload for Supabase with owner for RLS
      num _capMoney(num value) {
        const num maxAbs = 99999999.99; // matches NUMERIC(10,2) constraint
        if (value > maxAbs) return maxAbs;
        if (value < -maxAbs) return -maxAbs;
        return num.parse(value.toStringAsFixed(2));
      }

      final cappedTotal = _capMoney(order.total);
      final cappedPaid = _capMoney(order.paid);
      final cappedRemaining = _capMoney(order.remaining);

      DetailedLogger.sync(
        'Preparing order payment data for sync',
        metadata: {
          'orderId': order.id,
          'orderNumber': order.orderNumber,
          'originalTotal': order.total,
          'originalPaid': order.paid,
          'originalRemaining': order.remaining,
          'cappedTotal': cappedTotal,
          'cappedPaid': cappedPaid,
          'cappedRemaining': cappedRemaining,
        },
      );

      final bool localIdIsUuid = _looksLikeUuid(order.id);
      final payload = {
        'local_id': order.id,
        'order_number': order.orderNumber,
        'customer_name': order.customerName,
        'phone': order.phone,
        'address': order.address,
        'order_received_at': order.orderReceivedAt.toIso8601String(),
        'delivery_date': order.deliveryDate.toIso8601String().split('T')[0],
        'status': order.status,
        'notes': order.notes,
        'measurements': order.measurements,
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
        'sync_status': order.syncStatus,
        'deleted': order.deleted,
        'owner': userId,
        'created_at': order.createdAt.toIso8601String(),
        'updated_at': order.updatedAt.toIso8601String(),
      };

      if (!localIdIsUuid) {
        // Avoid sending non-uuid local_id to RPC/REST that expect uuid
        payload.remove('local_id');
      }

      // CRITICAL FIX: Do NOT send remote_id to RPC
      // The Supabase RPC function must properly cast remote_id from text to UUID
      // If the RPC function uses payload->>'remote_id' without casting,
      // it will cause "column remote_id is of type uuid but expression is of type text" error
      // Solution: Never send remote_id in payload; let RPC handle it or keep it null
      payload.remove('remote_id');

      // Step 1: Try RPC-based upsert (server-side idempotency) only for uuid local ids
      String? serverOrderId;
      if (localIdIsUuid) {
        await _writeSyncLog(
          status: 'rpc_start',
          message: 'Uploading order ${order.orderNumber} via RPC upsert_order',
          orderId: order.id,
        );
        try {
          final rpcResp = await _retryWithBackoff(
            () => _supabase.rpc('upsert_order', params: {'payload': payload}),
            context: 'SyncService._syncOrder.rpcCall',
            timeout: const Duration(seconds: 20),
          );
          if (rpcResp is List && rpcResp.isNotEmpty) {
            serverOrderId = (rpcResp.first['id'] as String?) ?? serverOrderId;
          } else if (rpcResp is Map) {
            serverOrderId = (rpcResp['id'] as String?) ?? serverOrderId;
          }
        } on PostgrestException catch (e) {
          await _writeSyncLog(
            status: 'rpc_failed',
            message:
                'RPC upsert_order failed: code=${e.code} message=${e.message}',
            orderId: order.id,
            metadata: {'code': e.code ?? ''},
          );
        } catch (e) {
          await _writeSyncLog(
            status: 'rpc_error',
            message: 'RPC upsert_order error: $e',
            orderId: order.id,
          );
        }
      }

      // Step 2: Fallback to direct upsert if RPC didn't yield an id
      if (serverOrderId == null) {
        await _writeSyncLog(
          status: 'fallback',
          message: localIdIsUuid
              ? 'RPC no id, falling back to REST upsert'
              : 'Non-UUID local id, using REST insert',
          orderId: order.id,
        );
        try {
          if (localIdIsUuid) {
            final response = await _retryWithBackoff(
              () => _supabase
                  .from('orders')
                  .upsert(payload, onConflict: 'local_id')
                  .select(),
              context: 'SyncService._syncOrder.upsert',
              timeout: const Duration(seconds: 20),
            );
            if (response.isNotEmpty) {
              serverOrderId = response.first['id'] as String?;
            }
          } else {
            final response = await _retryWithBackoff(
              () => _supabase.from('orders').insert(payload).select(),
              context: 'SyncService._syncOrder.insert',
              timeout: const Duration(seconds: 20),
            );
            if (response.isNotEmpty) {
              serverOrderId = response.first['id'] as String?;
            }
          }
        } on PostgrestException catch (e) {
          await _writeSyncLog(
            status: 'rest_failed',
            message: 'REST upsert failed: code=${e.code} message=${e.message}',
            orderId: order.id,
            metadata: {'code': e.code ?? ''},
          );
          rethrow;
        }
      }

      if (serverOrderId == null) {
        throw Exception('Failed to sync order to server (no id returned)');
      }
      await _writeSyncLog(
        status: 'synced',
        message: 'Order ${order.orderNumber} uploaded (ID: $serverOrderId)',
        orderId: order.id,
      );

      // Upload attachments to Supabase storage (re-fetch to avoid race)
      final refreshedAttachments = await _ordersDao.getAttachmentsForOrder(
        order.id,
      );
      await _uploadAttachments(order.id, refreshedAttachments);

      // Push updated attachments JSON (including remote_url, uploaded flags)
      await _pushUpdatedAttachmentsJson(order.id);

      // Store remoteId for batch update later
      await _ordersDao.updateOrderRemoteId(order.id, serverOrderId);

      // Ensure amounts persisted on server (in case RPC missed them)
      try {
        DetailedLogger.sync(
          'Ensuring payment amounts on server',
          metadata: {
            'orderId': order.id,
            'serverOrderId': serverOrderId,
            'total': cappedTotal.toDouble(),
            'paid': cappedPaid.toDouble(),
            'remaining': cappedRemaining.toDouble(),
          },
        );

        await _retryWithBackoff(
          () => _supabase
              .from('orders')
              .update({
                'total': cappedTotal.toDouble(),
                'paid': cappedPaid.toDouble(),
                'remaining': cappedRemaining.toDouble(),
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', serverOrderId!)
              .eq('owner', userId)
              .select('id')
              .maybeSingle(),
          context: 'SyncService._syncOrder.ensureTotals',
        );

        DetailedLogger.sync(
          'Successfully ensured payment amounts on server',
          metadata: {'orderId': order.id, 'serverOrderId': serverOrderId},
        );
      } catch (e) {
        DetailedLogger.error(
          'Failed to ensure payment amounts on server',
          exception: e,
          metadata: {'orderId': order.id, 'serverOrderId': serverOrderId},
        );
      }

      await _writeSyncLog(
        status: 'done',
        message:
            'Order ${order.orderNumber} synced successfully (server ID: $serverOrderId)',
        orderId: order.id,
      );
    } catch (e) {
      await _writeSyncLog(
        status: 'failed',
        message: 'Failed to sync order ${order.orderNumber}: $e',
        orderId: order.id,
      );
      rethrow;
    }
  }

  Future<void> retryFailedSync() async {
    // Check authentication before retrying
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      ErrorHandlingService.handleError(
        'Retry sync skipped: User not authenticated',
        type: ErrorType.authentication,
        context: 'SyncService.retryFailedSync',
      );
      return;
    }

    final failedOrders = await _ordersDao.getPendingSyncOrders();

    for (final order in failedOrders) {
      if (order.syncStatus == 'failed') {
        await _syncOrder(order);
      }
    }
  }

  Future<bool> isOnline() async {
    try {
      // Check cache first (valid for 30 seconds)
      final now = DateTime.now();
      if (_cachedOnlineStatus != null &&
          _lastOnlineCheck != null &&
          now.difference(_lastOnlineCheck!) < const Duration(seconds: 30)) {
        return _cachedOnlineStatus!;
      }

      // Check authentication first
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        _cachedOnlineStatus = false;
        _lastOnlineCheck = now;
        return false; // Not authenticated, so not "online" for sync purposes
      }

      // Connectivity check: if the request succeeds, consider it online
      await _supabase
          .from('orders')
          .select('id')
          .eq('owner', session.user.id)
          .limit(1)
          .timeout(const Duration(milliseconds: 1000)); // Reduced timeout

      _cachedOnlineStatus = true;
      _lastOnlineCheck = now;
      return true;
    } catch (e) {
      _cachedOnlineStatus = false;
      _lastOnlineCheck = DateTime.now();
      return false;
    }
  }

  Future<void> retryOrderSync(String orderId) async {
    final order = await _ordersDao.getOrderById(orderId);
    if (order != null) {
      await _syncOrder(order);
    } else {
      throw Exception('Order not found');
    }
  }

  /// Retry a failed operation with exponential backoff
  Future<T> _retryWithBackoff<T>(
    Future<T> Function() operation, {
    String? context,
    int? maxRetries,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final retries = maxRetries ?? _maxRetries;
    Exception? lastException;

    for (int attempt = 0; attempt <= retries; attempt++) {
      try {
        return await operation().timeout(timeout);
      } catch (e) {
        lastException = e is Exception ? e : Exception(e.toString());

        // Fail fast for schema/type errors and RLS policy timeouts (don't retry these)
        if (e is PostgrestException) {
          final code = e.code;
          // 42804 = type mismatch, 42P01 = table doesn't exist, 42703 = column doesn't exist
          // 42P07 = duplicate key, PGRST301 = RLS policy violation
          // These are schema/permission errors that won't be fixed by retrying
          if (code == '42804' ||
              code == '42P01' ||
              code == '42703' ||
              code == '42P07' ||
              code == 'PGRST301') {
            ErrorHandlingService.handleError(
              'Schema/permission error detected (code $code), failing immediately without retry: ${e.message}',
              exception: e,
              type: ErrorType.sync,
              context: context ?? 'SyncService._retryWithBackoff',
              metadata: {
                'errorCode': code,
                'message': e.message,
                'isRLSError': code == 'PGRST301',
              },
            );
            rethrow;
          }
        }

        if (attempt == retries) {
          // Final attempt failed
          ErrorHandlingService.handleError(
            'Operation failed after $retries retries: $e',
            exception: e,
            type: ErrorType.sync,
            context: context ?? 'SyncService._retryWithBackoff',
            metadata: {'attempts': attempt + 1, 'maxRetries': retries},
          );
          rethrow;
        }

        // Calculate delay with exponential backoff
        final delay = _calculateDelay(attempt);

        ErrorHandlingService.handleError(
          'Operation failed (attempt ${attempt + 1}/$retries), retrying in ${delay.inSeconds}s: $e',
          exception: e,
          type: ErrorType.sync,
          context: context ?? 'SyncService._retryWithBackoff',
          metadata: {
            'attempt': attempt + 1,
            'maxRetries': retries,
            'delaySeconds': delay.inSeconds,
          },
        );

        await Future.delayed(delay);
      }
    }

    throw lastException ?? Exception('Operation failed after $retries retries');
  }

  /// Calculate delay with exponential backoff and jitter
  Duration _calculateDelay(int attempt) {
    final exponentialDelay = Duration(
      milliseconds: (_baseDelay.inMilliseconds * (1 << attempt)).clamp(
        0,
        _maxDelay.inMilliseconds,
      ),
    );

    // Add jitter to prevent thundering herd
    final jitter = Duration(
      milliseconds:
          (exponentialDelay.inMilliseconds * 0.1 * (0.5 + (attempt % 2)))
              .round(),
    );

    return Duration(
      milliseconds: exponentialDelay.inMilliseconds + jitter.inMilliseconds,
    );
  }

  /// Upload attachments to Supabase storage
  Future<void> _uploadAttachments(
    String orderId,
    List<Attachment> attachments,
  ) async {
    try {
      final pendingAttachments = attachments.where((a) => !a.uploaded).toList();

      if (pendingAttachments.isEmpty) {
        await _writeSyncLog(
          status: 'attachments_skip',
          message: 'No pending attachments to upload',
          orderId: orderId,
        );
        return;
      }

      await _writeSyncLog(
        status: 'attachments_start',
        message: 'Uploading ${pendingAttachments.length} attachments',
        orderId: orderId,
      );

      for (final attachment in pendingAttachments) {
        try {
          await _retryWithBackoff(
            () =>
                _imageAttachmentService.uploadAttachmentToSupabase(attachment),
            context: 'SyncService._uploadAttachments.upload',
          );

          await _writeSyncLog(
            status: 'attachment_uploaded',
            message: 'Attachment ${attachment.fileName} uploaded successfully',
            orderId: orderId,
          );
        } catch (e) {
          await _writeSyncLog(
            status: 'attachment_failed',
            message: 'Failed to upload attachment ${attachment.fileName}: $e',
            orderId: orderId,
          );
          // Continue with other attachments
        }
      }

      await _writeSyncLog(
        status: 'attachments_complete',
        message: 'Attachment upload process completed',
        orderId: orderId,
      );
    } catch (e) {
      await _writeSyncLog(
        status: 'attachments_error',
        message: 'Error during attachment upload: $e',
        orderId: orderId,
      );
      // Don't rethrow - attachment upload failure shouldn't fail the entire sync
    }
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

      await _writeSyncLog(
        status: 'attachments_update_start',
        message: 'Pushing updated attachments JSON to server',
        orderId: localOrderId,
      );

      final session = Supabase.instance.client.auth.currentSession;
      final localOrder = await _ordersDao.getOrderById(localOrderId);
      final String? remoteId = localOrder?.remoteId;
      final uuidRe = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        caseSensitive: false,
      );

      if (remoteId != null && uuidRe.hasMatch(remoteId)) {
        await _retryWithBackoff(
          () => _supabase
              .from('orders')
              .update({
                'attachments': attachmentsJson,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', remoteId)
              .maybeSingle(),
          context: 'SyncService._pushUpdatedAttachmentsJson.byId',
        );
      } else if (uuidRe.hasMatch(localOrderId)) {
        await _retryWithBackoff(
          () => _supabase
              .from('orders')
              .update({
                'attachments': attachmentsJson,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('local_id', localOrderId)
              .maybeSingle()
              .then((row) async {
                if (row == null && session != null) {
                  await _supabase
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
                return null;
              }),
          context: 'SyncService._pushUpdatedAttachmentsJson.byLocalId',
        );
      }

      await _writeSyncLog(
        status: 'attachments_update_done',
        message: 'Server attachments JSON updated successfully',
        orderId: localOrderId,
      );
    } catch (e) {
      await _writeSyncLog(
        status: 'attachments_update_failed',
        message: 'Failed to push updated attachments JSON: $e',
        orderId: localOrderId,
      );
      // Do not rethrow; keep overall sync resilient
    }
  }

  Future<void> _syncDeletedOrder(Order order) async {
    try {
      // Check authentication before syncing deletion
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        ErrorHandlingService.handleError(
          'Deleted order sync skipped: User not authenticated',
          type: ErrorType.authentication,
          context: 'SyncService._syncDeletedOrder',
        );
        return;
      }

      await _writeSyncLog(
        status: 'deletion_start',
        message: 'Syncing deleted order ${order.orderNumber} to server',
        orderId: order.id,
      );

      final userId = session.user.id;

      // If order has a remote ID, soft delete on server
      if (order.remoteId != null) {
        await _writeSyncLog(
          status: 'soft_delete_server',
          message: 'Soft deleting order ${order.orderNumber} on server',
          orderId: order.id,
        );

        try {
          await _retryWithBackoff(
            () => _supabase
                .from('orders')
                .update({
                  'deleted': true,
                  'updated_at': DateTime.now().toUtc().toIso8601String(),
                })
                .eq('id', order.remoteId!)
                .eq('owner', userId)
                .select('id')
                .maybeSingle(),
            context: 'SyncService._syncDeletedOrder.softDelete',
            timeout: const Duration(seconds: 20),
          );

          await _writeSyncLog(
            status: 'soft_delete_success',
            message: 'Order ${order.orderNumber} soft deleted on server',
            orderId: order.id,
          );
        } catch (e) {
          await _writeSyncLog(
            status: 'soft_delete_failed',
            message:
                'Failed to soft delete order ${order.orderNumber} on server: $e',
            orderId: order.id,
          );
          rethrow;
        }
      } else {
        // Order was never synced to server, no need to delete on server
        await _writeSyncLog(
          status: 'local_only_deletion',
          message:
              'Order ${order.orderNumber} was never synced, no server deletion needed',
          orderId: order.id,
        );
      }

      // Mark as synced after successful server deletion
      await _ordersDao.markOrderSynced(
        order.id,
        order.remoteId ?? 'local-only',
        DateTime.now().toUtc(),
      );

      await _writeSyncLog(
        status: 'deletion_synced',
        message: 'Deleted order ${order.orderNumber} synced successfully',
        orderId: order.id,
      );
    } catch (e) {
      await _writeSyncLog(
        status: 'deletion_failed',
        message: 'Failed to sync deleted order ${order.orderNumber}: $e',
        orderId: order.id,
      );
      rethrow;
    }
  }
}
