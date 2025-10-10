import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/notification_logs_dao.dart';
import '../../models/order.dart' as models;
import '../../../features/sync/data/sync_service.dart';
import 'order_numbering_service.dart';
import '../core/detailed_logger.dart';
import '../core/performance_logger.dart';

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

    // Trigger sync
    await _syncService.syncPendingOrders();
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

  Future<List<Order>> getAllOrders() async {
    return await _ordersDao.getAllOrders();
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
}
