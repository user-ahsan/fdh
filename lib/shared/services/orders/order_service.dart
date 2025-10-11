import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/notification_logs_dao.dart';
import '../../models/order.dart' as models;
import '../../../features/sync/data/sync_service.dart';
import 'order_numbering_service.dart';
import '../core/detailed_logger.dart';
import '../core/performance_logger.dart';
import '../core/error_handling_service.dart';

class OrderService {
  final OrdersDao _ordersDao;
  final SyncService _syncService;
  final OrderNumberingService _orderNumberingService;
  final NotificationLogsDao? _notificationLogsDao;

  OrderService(
    this._ordersDao,
    this._syncService,
    this._orderNumberingService, {
    NotificationLogsDao? notificationLogsDao,
  }) : _notificationLogsDao = notificationLogsDao;

  Future<Order> createOrder({
    required String customerName,
    required String phone,
    String? address,
    required DateTime deliveryDate,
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
      for (int i = 0; i < garments.length; i++) {
        final garment = garments[i];
        DetailedLogger.businessLogic(
          'Garment $i details',
          data: {
            'type': garment.type.name,
            'quantity': garment.quantity,
            'measurements': garment.measurements,
            'notes': garment.notes,
          },
        );
      }

      // Ensure schema up-to-date, then save to database
      PerformanceLogger.startTiming('ensureSchemaUpToDate');
      await AppDatabase.instance.ensureSchemaUpToDate();
      PerformanceLogger.endTiming('ensureSchemaUpToDate');

      DetailedLogger.db(
        'Saving order to local database',
        metadata: {
          'orderId': orderId,
          'orderNumber': orderNumber,
          'garmentsCount': garments.length,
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
              _ordersDao.encodeOrderMeasurements(measurements),
            ),
            total: Value(total),
            paid: Value(paid),
            remaining: Value(total - paid),
            createdAt: Value(now),
            updatedAt: Value(now),
            syncStatus: const Value('pending'),
            remoteId: const Value.absent(),
            deleted: const Value(false),
          ),
          garments
              .map(
                (g) => GarmentsCompanion(
                  id: Value(const Uuid().v4()),
                  orderId: Value(orderId),
                  type: Value(g.type.name),
                  garmentType: Value(jsonEncode(g.type.toJson())),
                  measurements: Value(jsonEncode(g.measurements)),
                  quantity: Value(g.quantity),
                  rate: Value(g.rate),
                  notes: Value(g.notes),
                  createdAt: Value(now),
                  updatedAt: Value(now),
                ),
              )
              .toList(),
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
      // Fire-and-forget so UI stays instant, but use a shorter timeout for better UX
      Future.microtask(
        () => _syncService.syncPendingOrdersWithResult(),
      ).timeout(const Duration(seconds: 10)).catchError((e) {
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

    // Trigger sync
    await _syncService.syncPendingOrders();

    // Return the updated order
    final updatedOrder = await _ordersDao.getOrderById(order.id);
    return updatedOrder!;
  }

  Future<Order> updateOrder({
    required String orderId,
    required String customerName,
    required String phone,
    String? address,
    required DateTime deliveryDate,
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
        },
      );

      // Log garment changes
      for (int i = 0; i < garments.length; i++) {
        final garment = garments[i];
        DetailedLogger.businessLogic(
          'Updated garment $i',
          data: {
            'type': garment.type.name,
            'quantity': garment.quantity,
            'measurements': garment.measurements,
            'notes': garment.notes,
          },
        );
      }

      // Update order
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
          measurements: Value(_ordersDao.encodeOrderMeasurements(measurements)),
          total: Value(total),
          paid: Value(paid),
          remaining: Value(total - paid),
          createdAt: Value(existingOrder.createdAt),
          updatedAt: Value(now),
          syncStatus: const Value('pending'),
          remoteId: Value(existingOrder.remoteId),
          deleted: Value(existingOrder.deleted),
        ),
      );
      PerformanceLogger.endTiming('updateOrder', context: 'order $orderId');

      // Update garments
      DetailedLogger.db(
        'Deleting existing garments',
        metadata: {'orderId': orderId},
      );
      PerformanceLogger.startTiming('deleteGarmentsForOrder');
      await _ordersDao.deleteGarmentsForOrder(orderId);
      PerformanceLogger.endTiming('deleteGarmentsForOrder');

      DetailedLogger.db(
        'Inserting updated garments',
        metadata: {'orderId': orderId, 'garmentsCount': garments.length},
      );
      PerformanceLogger.startTiming('insertUpdatedGarments');
      for (final garment in garments) {
        await _ordersDao.insertGarment(
          GarmentsCompanion(
            id: Value(garment.id),
            orderId: Value(orderId),
            type: Value(garment.type.name),
            garmentType: Value(jsonEncode(garment.type.toJson())),
            measurements: Value(jsonEncode(garment.measurements)),
            quantity: Value(garment.quantity),
            rate: Value(garment.rate),
            notes: Value(garment.notes),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }
      PerformanceLogger.endTiming(
        'insertUpdatedGarments',
        context: '${garments.length} garments',
      );

      // Trigger sync
      DetailedLogger.sync('Triggering sync for updated order');
      await _syncService.syncPendingOrders();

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

    // Trigger sync to propagate deletion to server
    await _syncService.syncPendingOrders();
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

      // Trigger sync to propagate deletion to server
      await _syncService.syncPendingOrders();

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
    final oneHourAgo = DateTime.now().subtract(const Duration(hours: 1));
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
        ),
      );

      // Trigger sync
      await _syncService.syncPendingOrders();
    }
  }

  Future<Order?> getOrderById(String orderId) async {
    return await _ordersDao.getOrderById(orderId);
  }

  Future<List<Order>> searchOrders(String query) async {
    return await _ordersDao.searchOrders(query);
  }

  Future<List<Order>> getActiveOrders() async {
    return await _ordersDao.getActiveOrders();
  }

  Future<List<Order>> getAllOrders({int? limit, int? offset}) async {
    return await _ordersDao.getAllOrders(limit: limit, offset: offset);
  }

  // Get orders with pagination for better memory management
  Future<List<Order>> getOrdersPaginated({
    int page = 1,
    int pageSize = 50,
    String? status,
    String? searchQuery,
  }) async {
    return await _ordersDao.getOrdersPaginated(
      page: page,
      pageSize: pageSize,
      status: status,
      searchQuery: searchQuery,
    );
  }

  // Get total count for pagination
  Future<int> getOrdersCount({String? status, String? searchQuery}) async {
    return await _ordersDao.getOrdersCount(
      status: status,
      searchQuery: searchQuery,
    );
  }

  Future<int> getTotalOrdersCount() async {
    return await _ordersDao.getTotalOrdersCount();
  }

  Future<int> getActiveOrdersCount() async {
    return await _ordersDao.getActiveOrdersCount();
  }

  Future<int> getPendingSyncCount() async {
    return await _ordersDao.getPendingSyncCount();
  }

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

      // Trigger sync to propagate recovery to server
      if (recoveredOrder != null) {
        await _syncService.syncPendingOrders();
      }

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
  }) async {
    return await _ordersDao.getDeletedOrders(since: since, limit: limit);
  }

  /// Permanently delete orders older than the specified date (cleanup)
  Future<int> cleanupOldDeletedOrders({
    Duration olderThan = const Duration(days: 30),
  }) async {
    DetailedLogger.methodEntry(
      'cleanupOldDeletedOrders',
      params: {'olderThanDays': olderThan.inDays},
    );

    try {
      final cutoffDate = DateTime.now().subtract(olderThan);
      final oldDeletedOrders = await _ordersDao.getDeletedOrders(
        since: cutoffDate,
      );

      int deletedCount = 0;
      for (final order in oldDeletedOrders) {
        // Only permanently delete orders that haven't been synced or are very old
        if (order.syncStatus != 'synced' || order.remoteId == null) {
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
        olderThan: const Duration(days: 30),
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
        type: ErrorType.application,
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
