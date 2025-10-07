import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../models/order.dart' as models;
import '../../../features/sync/data/sync_service.dart';
import 'order_numbering_service.dart';

class OrderService {
  final OrdersDao _ordersDao;
  final SyncService _syncService;
  final OrderNumberingService _orderNumberingService;

  OrderService(this._ordersDao, this._syncService, this._orderNumberingService);

  Future<Order> createOrder({
    required String customerName,
    required String phone,
    String? address,
    required DateTime deliveryDate,
    String? notes,
    double total = 0.0,
    double paid = 0.0,
    List<models.Garment> garments = const [],
  }) async {
    print('📦 [ORDER_SERVICE] Creating new order...');
    print('👤 [ORDER_SERVICE] Customer: $customerName');
    print('📞 [ORDER_SERVICE] Phone: $phone');
    print('💰 [ORDER_SERVICE] Total: $total, Paid: $paid');
    print('👕 [ORDER_SERVICE] Garments count: ${garments.length}');

    // Generate order number
    final orderNumber = await _orderNumberingService.generateOrderNumber();
    print('🔢 [ORDER_SERVICE] Generated order number: $orderNumber');

    final now = DateTime.now().toUtc();

    // Create order companion
    final orderId = const Uuid().v4();
    print('🆔 [ORDER_SERVICE] Generated order ID: $orderId');

    // Ensure schema up-to-date, then save to database
    await AppDatabase.instance.ensureSchemaUpToDate();
    print('💾 [ORDER_SERVICE] Saving order to local database...');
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
              quantity: Value(g.quantity),
              measurements: Value(jsonEncode(g.measurements)),
              notes: Value(g.notes),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          )
          .toList(),
    );
    print('✅ [ORDER_SERVICE] Order saved to local database successfully');

    // Temporary attachments are persisted by UI right after order creation.

    // Trigger sync (non-blocking)
    print(
      '🔄 [ORDER_SERVICE] Triggering background sync for pending orders...',
    );
    // Fire-and-forget so UI stays instant
    Future.microtask(() => _syncService.syncPendingOrders());
    print('✅ [ORDER_SERVICE] Background sync scheduled');

    // Return the created order
    print('🔍 [ORDER_SERVICE] Retrieving created order...');
    final createdOrder = await _ordersDao.getOrderById(orderId);
    print(
      '✅ [ORDER_SERVICE] Order created successfully: ${createdOrder?.orderNumber}',
    );
    return createdOrder!;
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
  }) async {
    final now = DateTime.now().toUtc();

    // Get existing order
    final existingOrder = await _ordersDao.getOrderById(orderId);
    if (existingOrder == null) {
      throw Exception('Order not found');
    }

    // Update order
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

    // Update garments
    await _ordersDao.deleteGarmentsForOrder(orderId);
    for (final garment in garments) {
      await _ordersDao.insertGarment(
        GarmentsCompanion(
          id: Value(garment.id),
          orderId: Value(orderId),
          type: Value(garment.type.name),
          quantity: Value(garment.quantity),
          measurements: Value(jsonEncode(garment.measurements)),
          notes: Value(garment.notes),
        ),
      );
    }

    // Trigger sync
    await _syncService.syncPendingOrders();

    // Return updated order
    final updatedOrder = await _ordersDao.getOrderById(orderId);
    return updatedOrder!;
  }

  Future<void> deleteOrder(String orderId) async {
    await _ordersDao.markOrderDeleted(orderId);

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
