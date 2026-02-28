import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/notification_logs_dao.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/sync/data/sync_service.dart';
import '../../models/order.dart' as models;
import '../core/detailed_logger.dart';
import '../core/error_handling_service.dart';
import '../core/performance_logger.dart';
import 'order_numbering_service.dart';

class OrderService {

  OrderService(
    this._ordersDao,
    this._syncService,
    this._orderNumberingService, {
    NotificationLogsDao? notificationLogsDao,
  }) : _notificationLogsDao = notificationLogsDao;
  final OrdersDao _ordersDao;
  final SyncService _syncService;
  final OrderNumberingService _orderNumberingService;
  final NotificationLogsDao? _notificationLogsDao;

  /// Fire-and-forget sync trigger — does not block the calling method.
  void _triggerBackgroundSync() {
    Future.microtask(
      _syncService.syncPendingOrdersWithResult,
    ).timeout(const Duration(seconds: 5)).catchError((e) {
      DetailedLogger.error('Background sync failed: $e');
      return false;
    });
  }

  Future<Order> createOrder({
    required String customerName,
    required String phone,
    required DateTime deliveryDate, String? address,
    String? notes,
    double total = 0.0,
    double paid = 0.0,
    List<models.Garment> garments = const [],
    Map<String, String> measurements = const {},
  }) async {
    DetailedLogger.methodEntry(
      'createOrder',
      params: {
        'customerName': customerName,
        'phone': phone,
        'address': address,
        'deliveryDate': deliveryDate.toIso8601String(),
        'total': total,
        'paid': paid,
        'garmentsCount': garments.length,
        'notes': notes,
        'measurementsCount': measurements.length,
      },
    );

    try {
      DetailedLogger.businessLogic(
        'Creating new order',
        data: {
          'customer': customerName,
          'phone': phone,
          'total': total,
          'paid': paid,
          'garments': garments.length,
          'measurementsCount': measurements.length,
          'hasMeasurements': measurements.isNotEmpty,
        },
      );

      // Generate order number
      PerformanceLogger.startTiming('generateOrderNumber');
      final orderNumber = await _orderNumberingService.generateOrderNumber();
      PerformanceLogger.endTiming('generateOrderNumber');
      DetailedLogger.success('Generated order number: $orderNumber');

      final now = DateTime.now().toUtc();

      // Create order companion
      final orderId = const Uuid().v4();
      DetailedLogger.success('Generated order ID: $orderId');

      // Log garment details
      for (var i = 0; i < garments.length; i++) {
        final garment = garments[i];
        DetailedLogger.businessLogic(
          'Garment $i details',
          data: {
            'type': garment.type.name,
            'quantity': garment.quantity,
            'notes': garment.notes,
          },
        );
      }

      // Ensure schema up-to-date, then save to database
      PerformanceLogger.startTiming('ensureSchemaUpToDate');
      await AppDatabase.ensureInitialized();
      PerformanceLogger.endTiming('ensureSchemaUpToDate');

      DetailedLogger.db(
        'Saving order to local database',
        metadata: {
          'orderId': orderId,
          'orderNumber': orderNumber,
          'garmentsCount': garments.length,
          'measurementsCount': measurements.length,
          'hasMeasurements': measurements.isNotEmpty,
        },
      );

      // Optimize: Use transaction for better performance and atomicity
      PerformanceLogger.startTiming('insertOrder');
      await _ordersDao.db.transaction(() async {
        await _ordersDao.insertOrder(
          OrdersCompanion(
            id: Value(orderId),
            orderNumber: Value(orderNumber),
            customerName: Value(customerName),
            phone: Value(phone),
            address: Value(address),
            orderReceivedAt: Value(now),
            deliveryDate: Value(deliveryDate),
            status: const Value('active'),
            notes: Value(notes),
            measurements: Value(
              _ordersDao.encodeOrderMeasurements(measurements).getData(),
            ),
            total: Value(total),
            paid: Value(paid),
            remaining: Value(total - paid),
            createdAt: Value(now),
            updatedAt: Value(now),
            syncStatus: const Value('pending'),
            deleted: const Value(false),
          ),
          garments, // Pass garments directly - DAO handles JSON encoding
        );
      });
      PerformanceLogger.endTiming(
        'insertOrder',
        context: '${garments.length} garments',
      );

      DetailedLogger.success('Order saved to local database successfully');

      // Temporary attachments are persisted by UI right after order creation.

      // Trigger sync with optimized settings (non-blocking)
      DetailedLogger.sync('Triggering background sync for pending orders');
      // Fire-and-forget so UI stays instant, use faster timeout for quicker failure
      Future.microtask(
        _syncService.syncPendingOrdersWithResult,
      ).timeout(const Duration(seconds: 5)).catchError((e) {
        // Log error but don't throw - sync failures shouldn't block order creation
        DetailedLogger.error('Background sync failed: $e');
        return false;
      });
      DetailedLogger.success('Background sync scheduled');

      // Clear order number cache after creating an order
      _orderNumberingService.clearCache();

      // Return the created order
      DetailedLogger.db(
        'Retrieving created order',
        metadata: {'orderId': orderId},
      );
      final createdOrder = await _ordersDao.getOrderById(orderId);
      DetailedLogger.success(
        'Order created successfully: ${createdOrder?.orderNumber}',
      );

      DetailedLogger.methodExit(
        'createOrder',
        result: {
          'orderId': orderId,
          'orderNumber': orderNumber,
          'customerName': customerName,
          'garmentsCount': garments.length,
          'total': total,
          'paid': paid,
        },
      );

      return createdOrder!;
    } catch (e) {
      DetailedLogger.error(
        'Failed to create order: $e',
        exception: e,
        metadata: {
          'customerName': customerName,
          'phone': phone,
          'garmentsCount': garments.length,
        },
      );
      DetailedLogger.methodExit('createOrder', result: {'error': e.toString()});
      rethrow;
    }
  }

  Future<Order> updateOrderFromModel(Order order) async {
    await _ordersDao.updateOrder(
      OrdersCompanion(
        id: Value(order.id),
        orderNumber: Value(order.orderNumber),
        customerName: Value(order.customerName),
        phone: Value(order.phone),
        address: Value(order.address),
        orderReceivedAt: Value(order.orderReceivedAt),
        deliveryDate: Value(order.deliveryDate),
        status: Value(order.status),
        notes: Value(order.notes),
        total: Value(order.total),
        paid: Value(order.paid),
        remaining: Value(order.remaining),
        createdAt: Value(order.createdAt),
        updatedAt: Value(DateTime.now().toUtc()),
        syncStatus: Value(order.syncStatus),
        remoteId: Value(order.remoteId),
        deleted: Value(order.deleted),
      ),
    );

    // Trigger sync (non-blocking to avoid UI hang when offline)
    Future.microtask(_syncService.syncPendingOrdersWithResult)
        .timeout(const Duration(seconds: 5))
        .catchError((e) { DetailedLogger.error('Background sync failed: $e'); return false; });

    // Return the updated order
    final updatedOrder = await _ordersDao.getOrderById(order.id);
    return updatedOrder!;
  }

  Future<Order> updateOrder({
    required String orderId,
    required String customerName,
    required String phone,
    required DateTime deliveryDate, String? address,
    String? notes,
    double total = 0.0,
    double paid = 0.0,
    List<models.Garment> garments = const [],
    Map<String, String>? measurements,
  }) async {
    DetailedLogger.methodEntry(
      'updateOrder',
      params: {
        'orderId': orderId,
        'customerName': customerName,
        'phone': phone,
        'address': address,
        'deliveryDate': deliveryDate.toIso8601String(),
        'total': total,
        'paid': paid,
        'garmentsCount': garments.length,
        'notes': notes,
        'measurementsCount': measurements?.length ?? 0,
      },
    );

    try {
      final now = DateTime.now().toUtc();

      // Get existing order
      DetailedLogger.db(
        'Retrieving existing order',
        metadata: {'orderId': orderId},
      );
      final existingOrder = await _ordersDao.getOrderById(orderId);
      if (existingOrder == null) {
        DetailedLogger.error('Order not found', metadata: {'orderId': orderId});
        throw Exception('Order not found');
      }

      DetailedLogger.businessLogic(
        'Updating existing order',
        data: {
          'existingOrderNumber': existingOrder.orderNumber,
          'existingCustomer': existingOrder.customerName,
          'newCustomer': customerName,
          'existingTotal': existingOrder.total,
          'newTotal': total,
          'garmentsCount': garments.length,
          'measurementsCount': measurements?.length ?? 0,
          'hasMeasurements': (measurements?.isNotEmpty ?? false),
        },
      );

      // Log garment changes
      for (var i = 0; i < garments.length; i++) {
        final garment = garments[i];
        DetailedLogger.businessLogic(
          'Updated garment $i',
          data: {
            'type': garment.type.name,
            'quantity': garment.quantity,
            'notes': garment.notes,
          },
        );
      }

      // Update order (including garments as JSON)
      PerformanceLogger.startTiming('updateOrder');
      await _ordersDao.updateOrder(
        OrdersCompanion(
          id: Value(orderId),
          orderNumber: Value(existingOrder.orderNumber),
          customerName: Value(customerName),
          phone: Value(phone),
          address: Value(address),
          orderReceivedAt: Value(existingOrder.orderReceivedAt),
          deliveryDate: Value(deliveryDate),
          status: Value(existingOrder.status),
          notes: Value(notes),
          measurements: Value(
            _ordersDao.encodeOrderMeasurements(measurements).getData(),
          ),
          total: Value(total),
          paid: Value(paid),
          remaining: Value(total - paid),
          garments: Value(
            _ordersDao.encodeGarments(garments).getData(),
          ), // Include garments in update
          createdAt: Value(existingOrder.createdAt),
          updatedAt: Value(now),
          syncStatus: const Value('pending'),
          remoteId: Value(existingOrder.remoteId),
          deleted: Value(existingOrder.deleted),
        ),
      );
      PerformanceLogger.endTiming(
        'updateOrder',
        context: 'order $orderId with ${garments.length} garments',
      );

      // Trigger sync (non-blocking to avoid UI hang when offline)
      Future.microtask(_syncService.syncPendingOrdersWithResult)
          .timeout(const Duration(seconds: 5))
          .catchError((e) { DetailedLogger.error('Background sync failed: $e'); return false; });

      // Return updated order
      DetailedLogger.db(
        'Retrieving updated order',
        metadata: {'orderId': orderId},
      );
      final updatedOrder = await _ordersDao.getOrderById(orderId);

      DetailedLogger.success(
        'Order updated successfully: ${updatedOrder?.orderNumber}',
      );
      DetailedLogger.methodExit(
        'updateOrder',
        result: {
          'orderId': orderId,
          'orderNumber': updatedOrder?.orderNumber,
          'customerName': customerName,
          'garmentsCount': garments.length,
          'total': total,
          'paid': paid,
        },
      );

      return updatedOrder!;
    } catch (e) {
      DetailedLogger.error(
        'Failed to update order: $e',
        exception: e,
        metadata: {
          'orderId': orderId,
          'customerName': customerName,
          'garmentsCount': garments.length,
        },
      );
      DetailedLogger.methodExit('updateOrder', result: {'error': e.toString()});
      rethrow;
    }
  }

  Future<void> deleteOrder(String orderId) async {
    // Validate deletion permissions and constraints
    await _validateDeletion(orderId);

    // Perform soft deletion (marks as deleted, doesn't remove data)
    await _ordersDao.markOrderDeleted(orderId);

    if (_notificationLogsDao != null) {
      try {
        await _notificationLogsDao.deleteLogsForOrder(orderId);
      } catch (e) {
        DetailedLogger.error(
          'Failed to delete notification logs for order: $e',
          exception: e,
          metadata: {'orderId': orderId},
        );
      }
    }

    // Trigger sync to propagate deletion to server (non-blocking)
    Future.microtask(_syncService.syncPendingOrdersWithResult)
        .timeout(const Duration(seconds: 5))
        .catchError((e) { DetailedLogger.error('Background sync failed: $e'); return false; });
  }

  /// Validates that an order can be deleted safely
  Future<void> _validateDeletion(String orderId) async {
    DetailedLogger.methodEntry(
      '_validateDeletion',
      params: {'orderId': orderId},
    );

    try {
      final order = await _ordersDao.getOrderById(orderId);
      if (order == null) {
        throw Exception('Order not found');
      }

      // Check if order is already deleted
      if (order.deleted) {
        throw Exception('Order is already deleted');
      }

      // Check if order has been synced to server (soft delete should be used for synced orders)
      if (order.syncStatus == 'synced' && order.remoteId != null) {
        DetailedLogger.businessLogic(
          'Order has been synced to server, using soft delete',
          data: {
            'orderId': orderId,
            'remoteId': order.remoteId,
            'syncStatus': order.syncStatus,
          },
        );
        // Soft deletion is appropriate for synced orders
      }

      // Check if order is in a state that shouldn't be deleted
      if (order.status == 'completed' && order.remaining > 0) {
        DetailedLogger.warning(
          'Attempting to delete completed order with remaining balance',
          metadata: {
            'orderId': orderId,
            'remaining': order.remaining,
            'status': order.status,
          },
        );
        // Allow deletion but log the warning
      }

      // Check if order has attachments that might need special handling
      final attachments = await _ordersDao.getAttachmentsForOrder(orderId);
      if (attachments.isNotEmpty) {
        final uploadedAttachments = attachments.where((a) => a.uploaded).length;
        if (uploadedAttachments > 0) {
          DetailedLogger.businessLogic(
            'Order has uploaded attachments that will be deleted',
            data: {
              'orderId': orderId,
              'totalAttachments': attachments.length,
              'uploadedAttachments': uploadedAttachments,
            },
          );
        }
      }

      DetailedLogger.success('Deletion validation passed for order $orderId');
      DetailedLogger.methodExit(
        '_validateDeletion',
        result: {'orderId': orderId},
      );
    } catch (e) {
      DetailedLogger.error(
        'Deletion validation failed: $e',
        exception: e,
        metadata: {'orderId': orderId},
      );
      DetailedLogger.methodExit(
        '_validateDeletion',
        result: {'error': e.toString()},
      );
      rethrow;
    }
  }

  /// Permanently delete an order and all related data (use with caution)
  Future<void> permanentlyDeleteOrder(String orderId) async {
    DetailedLogger.methodEntry(
      'permanentlyDeleteOrder',
      params: {'orderId': orderId},
    );

    try {
      // Validate that permanent deletion is allowed
      await _validatePermanentDeletion(orderId);

      // Perform complete deletion (removes all data)
      await _ordersDao.deleteOrder(orderId);

      // Skip sync — the record no longer exists locally

      DetailedLogger.success('Order permanently deleted: $orderId');
      DetailedLogger.methodExit(
        'permanentlyDeleteOrder',
        result: {'orderId': orderId},
      );
    } catch (e) {
      DetailedLogger.error(
        'Permanent deletion failed: $e',
        exception: e,
        metadata: {'orderId': orderId},
      );
      DetailedLogger.methodExit(
        'permanentlyDeleteOrder',
        result: {'error': e.toString()},
      );
      rethrow;
    }
  }

  /// Validates that permanent deletion is allowed
  Future<void> _validatePermanentDeletion(String orderId) async {
    final order = await _ordersDao.getOrderById(orderId);
    if (order == null) {
      throw Exception('Order not found');
    }

    // Only allow permanent deletion for orders that haven't been synced
    // or for very old orders that are safe to permanently remove
    if (order.syncStatus == 'synced' && order.remoteId != null) {
      throw Exception(
        'Cannot permanently delete synced orders. Use soft delete instead.',
      );
    }

    // Check if order was created very recently (within last hour)
    final oneHourAgo = DateTime.now().toUtc().subtract(const Duration(hours: 1));
    if (order.createdAt.isAfter(oneHourAgo)) {
      throw Exception(
        'Cannot permanently delete orders created within the last hour',
      );
    }

    // Check if order has significant business value (high total, completed, etc.)
    if (order.total > 1000 || order.status == 'completed') {
      throw Exception(
        'Cannot permanently delete high-value or completed orders without admin approval',
      );
    }
  }

  Future<void> markOrderCompleted(String orderId) async {
    final order = await _ordersDao.getOrderById(orderId);
    if (order != null) {
      await _ordersDao.updateOrder(
        OrdersCompanion(
          id: Value(order.id),
          status: const Value('completed'),
          updatedAt: Value(DateTime.now().toUtc()),
          syncStatus: const Value('pending'),
        ),
      );

      // Trigger sync (non-blocking)
      DetailedLogger.sync('Triggering sync for updated order');
      _triggerBackgroundSync();
    }
  }

  Future<Order?> getOrderById(String orderId) async => _ordersDao.getOrderById(orderId);

  Future<List<Order>> searchOrders(String query) async => _ordersDao.searchOrders(query);

  Future<List<Order>> getActiveOrders() async => _ordersDao.getActiveOrders();

  Future<List<Order>> getAllOrders({int? limit, int? offset}) async => _ordersDao.getAllOrders(limit: limit, offset: offset);

  // Get orders with pagination for better memory management
  Future<List<Order>> getOrdersPaginated({
    int page = 1,
    int pageSize = 50,
    String? status,
    String? searchQuery,
  }) async => _ordersDao.getOrdersPaginated(
      page: page,
      pageSize: pageSize,
      status: status,
      searchQuery: searchQuery,
    );

  // Get total count for pagination
  Future<int> getOrdersCount({String? status, String? searchQuery}) async => _ordersDao.getOrdersCount(
      status: status,
      searchQuery: searchQuery,
    );

  Future<int> getTotalOrdersCount() async => _ordersDao.getTotalOrdersCount();

  Future<int> getActiveOrdersCount() async => _ordersDao.getActiveOrdersCount();

  Future<int> getPendingSyncCount() async => _ordersDao.getPendingSyncCount();

  /// Recover an accidentally deleted order
  Future<Order?> recoverOrder(String orderId) async {
    DetailedLogger.methodEntry('recoverOrder', params: {'orderId': orderId});

    try {
      // Check if order can be recovered
      final canRecover = await _ordersDao.canRecoverOrder(orderId);
      if (!canRecover) {
        throw Exception(
          'Order cannot be recovered (may not exist, not deleted, or outside recovery window)',
        );
      }

      // Perform recovery
      await _ordersDao.recoverOrder(orderId);

      // Get the recovered order
      final recoveredOrder = await _ordersDao.getOrderById(orderId);

      // Trigger sync to propagate recovery to server (non-blocking)
      DetailedLogger.sync('Triggering sync for recovered order');
      _triggerBackgroundSync();

      DetailedLogger.success('Order recovered successfully: $orderId');
      DetailedLogger.methodExit(
        'recoverOrder',
        result: {
          'orderId': orderId,
          'orderNumber': recoveredOrder?.orderNumber,
        },
      );

      return recoveredOrder;
    } catch (e) {
      DetailedLogger.error(
        'Order recovery failed: $e',
        exception: e,
        metadata: {'orderId': orderId},
      );
      DetailedLogger.methodExit(
        'recoverOrder',
        result: {'error': e.toString()},
      );
      rethrow;
    }
  }

  /// Get list of deleted orders that can be recovered
  Future<List<Order>> getRecoverableOrders({
    DateTime? since,
    int? limit = 50,
  }) async => _ordersDao.getDeletedOrders(since: since, limit: limit);

  /// Permanently delete orders older than the specified date (cleanup)
  Future<int> cleanupOldDeletedOrders({
    Duration olderThan = const Duration(days: 30),
    int limit = 50,
  }) async {
    DetailedLogger.methodEntry(
      'cleanupOldDeletedOrders',
      params: {'olderThanDays': olderThan.inDays},
    );

    try {
      final cutoffDate = DateTime.now().toUtc().subtract(olderThan);
      final oldDeletedOrders = await _ordersDao.getDeletedOrders(
        limit: limit,
      );

      var deletedCount = 0;
      for (final order in oldDeletedOrders) {
        // Only permanently delete orders that are older than cutoff and haven't been synced
        if (order.updatedAt.isBefore(cutoffDate) &&
            (order.syncStatus != 'synced' || order.remoteId == null)) {
          await _ordersDao.deleteOrder(order.id);
          deletedCount++;
        }
      }

      DetailedLogger.success(
        'Cleaned up $deletedCount old deleted orders',
        metadata: {'cutoffDate': cutoffDate.toIso8601String()},
      );
      DetailedLogger.methodExit(
        'cleanupOldDeletedOrders',
        result: {'deletedCount': deletedCount},
      );

      return deletedCount;
    } catch (e) {
      DetailedLogger.error(
        'Cleanup failed: $e',
        exception: e,
        metadata: {'olderThanDays': olderThan.inDays},
      );
      DetailedLogger.methodExit(
        'cleanupOldDeletedOrders',
        result: {'error': e.toString()},
      );
      rethrow;
    }
  }

  /// Background cleanup task that runs periodically
  static Future<void> performBackgroundCleanup() async {
    try {
      DetailedLogger.info('Starting background cleanup of old deleted orders');

      // Initialize database if needed
      await AppDatabase.ensureInitialized();
      final database = AppDatabase.instance;
      final ordersDao = database.ordersDao;
      final orderService = OrderService(
        ordersDao,
        SyncService(ordersDao, Supabase.instance.client),
        OrderNumberingService(ordersDao, Supabase.instance.client),
      );

      // Clean up orders deleted more than 30 days ago
      final deletedCount = await orderService.cleanupOldDeletedOrders(
        
      );

      if (deletedCount > 0) {
        DetailedLogger.info(
          'Background cleanup completed: $deletedCount old orders removed',
          metadata: {'deletedCount': deletedCount},
        );
      } else {
        DetailedLogger.info(
          'Background cleanup completed: no old orders to remove',
        );
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Background cleanup failed: $e',
        exception: e,
        context: 'OrderService.performBackgroundCleanup',
      );
    }
  }

  /// Clean up old audit logs to prevent database bloat
  Future<int> cleanupOldAuditLogs({
    Duration olderThan = const Duration(days: 90),
  }) async {
    DetailedLogger.methodEntry(
      'cleanupOldAuditLogs',
      params: {'olderThanDays': olderThan.inDays},
    );

    try {
      final cutoffDate = DateTime.now().subtract(olderThan);

      // Get count before deletion for logging
      final oldLogs = await _ordersDao.getAuditLogs(
        fromDate: DateTime(2000), // Very old date to get all
        toDate: cutoffDate,
      );

      await _ordersDao.db.safeExecute(() async {
        await _ordersDao.db.transaction(() async {
          await (_ordersDao.db.delete(
            _ordersDao.auditLogs,
          )..where((a) => a.createdAt.isSmallerThanValue(cutoffDate))).go();
        });
      });

      DetailedLogger.success(
        'Cleaned up ${oldLogs.length} old audit logs',
        metadata: {
          'cutoffDate': cutoffDate.toIso8601String(),
          'logsRemoved': oldLogs.length,
        },
      );
      DetailedLogger.methodExit(
        'cleanupOldAuditLogs',
        result: {'logsRemoved': oldLogs.length},
      );

      return oldLogs.length;
    } catch (e) {
      DetailedLogger.error(
        'Audit log cleanup failed: $e',
        exception: e,
        metadata: {'olderThanDays': olderThan.inDays},
      );
      DetailedLogger.methodExit(
        'cleanupOldAuditLogs',
        result: {'error': e.toString()},
      );
      rethrow;
    }
  }
}
