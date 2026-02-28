import 'package:drift/drift.dart';

import '../../features/orders/data/db/app_database.dart';
import '../../features/orders/data/db/orders_dao.dart';
import 'base_repository.dart';

/// Repository for Order entity operations
///
/// Provides a clean abstraction over the OrdersDao for order data access.
/// Handles all database operations related to orders.
class OrderRepository implements BaseRepository<Order, String> {

  OrderRepository(this._dao);
  final OrdersDao _dao;

  @override
  Future<Order?> getById(String id) async => _dao.getOrderById(id);

  @override
  Future<List<Order>> getAll({Map<String, dynamic>? filters}) async {
    // Handle pagination
    if (filters != null &&
        filters.containsKey('limit') &&
        filters.containsKey('offset')) {
      final limit = filters['limit'] as int;
      final offset = filters['offset'] as int;
      // Use page-based pagination (page starts at 1)
      final page = (offset ~/ limit) + 1;
      return _dao.getOrdersPaginated(page: page, pageSize: limit);
    }

    // Handle limit/offset separately
    final limit = filters?['limit'] as int?;
    final offset = filters?['offset'] as int?;

    // Default: return all orders
    return _dao.getAllOrders(limit: limit, offset: offset);
  }

  /// Get active orders (pending, confirmed, in_progress)
  Future<List<Order>> getActiveOrders() async => _dao.getActiveOrders();

  /// Get orders that need sync
  Future<List<Order>> getPendingSyncOrders() async => _dao.getPendingSyncOrders();

  /// Search orders by query
  Future<List<Order>> search({
    String? query,
    String? status,
    DateTime? startDate,
    DateTime? endDate,
    String sortBy = 'createdAt',
    String sortOrder = 'desc',
  }) async => _dao.searchOrdersWithFilters(
      query: query,
      status: status,
      startDate: startDate,
      endDate: endDate,
      sortBy: sortBy,
      sortOrder: sortOrder,
    );

  @override
  Future<Order> create(Order entity) async {
    // Convert Order to OrdersCompanion for insertion
    final companion = OrdersCompanion(
      id: Value(entity.id),
      orderNumber: Value(entity.orderNumber),
      customerName: Value(entity.customerName),
      phone: Value(entity.phone),
      address: Value(entity.address ?? ''),
      deliveryDate: Value(entity.deliveryDate),
      notes: Value(entity.notes ?? ''),
      measurements: Value(entity.measurements),
      total: Value(entity.total),
      paid: Value(entity.paid),
      remaining: Value(entity.remaining),
      status: Value(entity.status),
      createdAt: Value(entity.createdAt),
      updatedAt: Value(entity.updatedAt),
    );

    // Pass entity garments so insertOrder can encode them
    await _dao.insertOrder(companion, entity.garments);
    return entity;
  }

  @override
  Future<Order> update(String id, Order entity) async {
    final companion = OrdersCompanion(
      id: Value(entity.id),
      orderNumber: Value(entity.orderNumber),
      customerName: Value(entity.customerName),
      phone: Value(entity.phone),
      address: Value(entity.address ?? ''),
      deliveryDate: Value(entity.deliveryDate),
      notes: Value(entity.notes ?? ''),
      measurements: Value(entity.measurements),
      total: Value(entity.total),
      paid: Value(entity.paid),
      remaining: Value(entity.remaining),
      garments: Value(
        _dao.encodeGarments(entity.garments).getData(),
      ),
      status: Value(entity.status),
      updatedAt: Value(DateTime.now().toUtc()),
    );

    await _dao.updateOrder(companion);
    return entity;
  }

  /// Update order status
  Future<void> updateStatus(String id, String status) async {
    final companion = OrdersCompanion(
      id: Value(id),
      status: Value(status),
      updatedAt: Value(DateTime.now().toUtc()),
    );

    await _dao.updateOrder(companion);
  }

  @override
  Future<void> delete(String id) async {
    await _dao.deleteOrder(id);
  }

  @override
  Stream<List<Order>> watch({Map<String, dynamic>? filters}) {
    // Handle status-based watching
    if (filters != null && filters.containsKey('status')) {
      final status = filters['status'];
      if (status == 'active') {
        return _dao.watchActiveOrders();
      } else if (status == 'completed') {
        return _dao.watchCompletedOrders();
      }
    }

    // Default: watch all orders
    return _dao.watchAllOrders();
  }

  /// Watch active orders
  Stream<List<Order>> watchActive() => _dao.watchActiveOrders();

  /// Watch completed orders
  Stream<List<Order>> watchCompleted() => _dao.watchCompletedOrders();

  /// Get order count
  Future<int> getCount() async => _dao.getTotalOrdersCount();

  /// Get active order count
  Future<int> getActiveCount() async => _dao.getActiveOrdersCount();

  /// Get pending sync count
  Future<int> getPendingSyncCount() async => _dao.getPendingSyncCount();

  /// Batch update orders
  Future<void> batchUpdate(List<Order> orders) async {
    for (final order in orders) {
      final companion = OrdersCompanion(
        id: Value(order.id),
        orderNumber: Value(order.orderNumber),
        customerName: Value(order.customerName),
        phone: Value(order.phone),
        address: Value(order.address ?? ''),
        deliveryDate: Value(order.deliveryDate),
        notes: Value(order.notes ?? ''),
        measurements: Value(order.measurements),
        total: Value(order.total),
        paid: Value(order.paid),
        remaining: Value(order.remaining),
        garments: Value(
          _dao.encodeGarments(order.garments).getData(),
        ),
        status: Value(order.status),
        updatedAt: Value(DateTime.now().toUtc()),
      );
      await _dao.updateOrder(companion);
    }
  }

  /// Batch create orders
  Future<void> batchCreate(List<Order> orders) async {
    for (final order in orders) {
      final companion = OrdersCompanion(
        id: Value(order.id),
        orderNumber: Value(order.orderNumber),
        customerName: Value(order.customerName),
        phone: Value(order.phone),
        address: Value(order.address ?? ''),
        deliveryDate: Value(order.deliveryDate),
        notes: Value(order.notes ?? ''),
        measurements: Value(order.measurements),
        total: Value(order.total),
        paid: Value(order.paid),
        remaining: Value(order.remaining),
        status: Value(order.status),
        createdAt: Value(order.createdAt),
        updatedAt: Value(order.updatedAt),
      );
      // Pass entity garments so insertOrder can encode them
      await _dao.insertOrder(companion, order.garments);
    }
  }
}
