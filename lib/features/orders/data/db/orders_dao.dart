import 'dart:convert';
import 'package:drift/drift.dart';

import '../../../../shared/services/validation/input_validation_service.dart';
import '../../../../shared/services/core/performance_logger.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/models/order.dart' as models;
import 'app_database.dart';
import 'drift_tables.dart';

part 'orders_dao.g.dart';

@DriftAccessor(
  tables: [Orders, Attachments, SyncLogs, NetworkOperationsQueue, AuditLogs],
)
class OrdersDao extends DatabaseAccessor<AppDatabase> with _$OrdersDaoMixin {
  OrdersDao(super.db);

  // Helper method to serialize order data for audit logging
  String _serializeOrderForAudit(Order order) {
    try {
      return jsonEncode({
        'id': order.id,
        'orderNumber': order.orderNumber,
        'customerName': order.customerName,
        'phone': order.phone,
        'address': order.address,
        'orderReceivedAt': order.orderReceivedAt.toIso8601String(),
        'deliveryDate': order.deliveryDate.toIso8601String(),
        'status': order.status,
        'notes': order.notes,
        'measurements': order.measurements,
        'total': order.total,
        'paid': order.paid,
        'remaining': order.remaining,
        'syncStatus': order.syncStatus,
        'remoteId': order.remoteId,
        'deleted': order.deleted,
        'createdAt': order.createdAt.toIso8601String(),
        'updatedAt': order.updatedAt.toIso8601String(),
      });
    } catch (e) {
      DetailedLogger.error(
        'Failed to serialize order for audit logging',
        exception: e,
        metadata: {'orderId': order.id},
      );
      return jsonEncode({'id': order.id, 'error': 'Serialization failed'});
    }
  }

  Map<String, String> decodeOrderMeasurements(Order order) {
    final measurements = order.measurements;

    if (measurements == null || measurements.isEmpty) {
      DetailedLogger.db(
        'No measurements found for order',
        metadata: {'orderId': order.id},
      );
      return <String, String>{};
    }

    try {
      final decoded = jsonDecode(measurements);

      if (decoded is! Map) {
        DetailedLogger.error(
          'Measurements corruption: decoded value is not a Map',
          metadata: {
            'orderId': order.id,
            'decodedType': decoded.runtimeType.toString(),
          },
        );
        return <String, String>{};
      }

      final result = Map<String, String>.from(decoded);

      DetailedLogger.db(
        'Measurements decoded successfully',
        metadata: {
          'orderId': order.id,
          'measurementsCount': result.length,
          'fields': result.keys.toList(),
        },
      );

      return result;
    } catch (e) {
      DetailedLogger.error(
        'Failed to decode measurements - corruption detected',
        exception: e,
        metadata: {
          'orderId': order.id,
          'rawMeasurements': measurements.substring(
            0,
            measurements.length > 100 ? 100 : measurements.length,
          ),
        },
      );
      return <String, String>{};
    }
  }

  String? encodeOrderMeasurements(Map<String, String>? measurements) {
    if (measurements == null || measurements.isEmpty) {
      return null;
    }

    try {
      final validated = <String, String>{};
      for (final entry in measurements.entries) {
        if (entry.key.isNotEmpty && entry.value.isNotEmpty) {
          validated[entry.key] = entry.value;
        }
      }

      if (validated.isEmpty) {
        DetailedLogger.db('All measurement fields were empty after validation');
        return null;
      }

      final encoded = jsonEncode(validated);

      DetailedLogger.db(
        'Measurements encoded successfully',
        metadata: {
          'measurementsCount': validated.length,
          'fields': validated.keys.toList(),
        },
      );

      return encoded;
    } catch (e) {
      DetailedLogger.error(
        'Failed to encode measurements',
        exception: e,
        metadata: {'measurementsCount': measurements.length},
      );
      return null;
    }
  }

  // Helper methods for garments JSON encoding/decoding
  String encodeGarments(List<models.Garment> garments) {
    if (garments.isEmpty) {
      return '[]';
    }

    try {
      final encoded = jsonEncode(garments.map((g) => g.toJson()).toList());

      DetailedLogger.db(
        'Garments encoded successfully',
        metadata: {'garmentsCount': garments.length},
      );

      return encoded;
    } catch (e) {
      DetailedLogger.error(
        'Failed to encode garments',
        exception: e,
        metadata: {'garmentsCount': garments.length},
      );
      return '[]';
    }
  }

  List<models.Garment> decodeGarments(String? garmentsJson) {
    if (garmentsJson == null || garmentsJson.isEmpty || garmentsJson == '[]') {
      return [];
    }

    try {
      final decoded = jsonDecode(garmentsJson);

      if (decoded is! List) {
        DetailedLogger.error(
          'Garments JSON corruption: decoded value is not a List',
          metadata: {'decodedType': decoded.runtimeType.toString()},
        );
        return [];
      }

      final garments = decoded
          .map((g) => models.Garment.fromJson(g as Map<String, dynamic>))
          .toList();

      DetailedLogger.db(
        'Garments decoded successfully',
        metadata: {'garmentsCount': garments.length},
      );

      return garments;
    } catch (e) {
      DetailedLogger.error(
        'Failed to decode garments JSON',
        exception: e,
        metadata: {'garmentsJson': garmentsJson},
      );
      return [];
    }
  }

  // Helper method to convert Drift Order to models.Order with decoded garments
  models.Order _orderToModel(Order driftOrder) {
    final garments = decodeGarments(driftOrder.garments);

    return models.Order(
      id: driftOrder.id,
      orderNumber: driftOrder.orderNumber,
      customerName: driftOrder.customerName,
      phone: driftOrder.phone,
      address: driftOrder.address,
      orderReceivedAt: driftOrder.orderReceivedAt,
      deliveryDate: driftOrder.deliveryDate,
      status: driftOrder.status,
      notes: driftOrder.notes,
      measurements: driftOrder.measurements,
      total: driftOrder.total,
      paid: driftOrder.paid,
      remaining: driftOrder.remaining,
      garments: garments,
      attachments: [], // Will be loaded separately if needed
      createdAt: driftOrder.createdAt,
      updatedAt: driftOrder.updatedAt,
      syncStatus: driftOrder.syncStatus,
      remoteId: driftOrder.remoteId,
      deleted: driftOrder.deleted,
      reminderEnabled: driftOrder.reminderEnabled,
      reminderDaysBeforeDelivery: driftOrder.reminderDaysBeforeDelivery,
      reminderTime: driftOrder.reminderTime,
      notificationId: driftOrder.notificationId,
    );
  }

  // Updated order retrieval methods that return models.Order with garments
  Future<models.Order?> getOrderByIdWithGarments(String id) async {
    final validatedId = InputValidationService.validateOrderId(id);
    return await db.safeExecute(() async {
      final query = select(orders)..where((o) => o.id.equals(validatedId));
      final order = await query.getSingleOrNull();

      if (order != null) {
        DetailedLogger.db(
          'Retrieved order with garments',
          metadata: {
            'orderId': order.id,
            'total': order.total,
            'paid': order.paid,
            'remaining': order.remaining,
            'garmentsCount': decodeGarments(order.garments).length,
          },
        );
        return _orderToModel(order);
      }

      return null;
    });
  }

  Future<List<models.Order>> getAllOrdersWithGarments({
    int? limit,
    int? offset,
  }) async {
    PerformanceLogger.startTiming('getAllOrdersWithGarments');
    final query = select(orders)
      ..where((o) => o.deleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);

    if (limit != null) {
      query.limit(limit, offset: offset ?? 0);
    }

    final result = await query.get();
    final duration = PerformanceLogger.endTiming('getAllOrdersWithGarments');

    PerformanceLogger.logDatabaseOperation(
      'getAllOrdersWithGarments',
      duration,
      table: 'orders',
      rowCount: result.length,
    );

    return result.map(_orderToModel).toList();
  }

  // Order CRUD operations
  Future<void> insertOrder(
    OrdersCompanion order,
    List<models.Garment> garments,
  ) async {
    PerformanceLogger.startTiming('insertOrder');

    DetailedLogger.db(
      'Inserting order with payment amounts',
      metadata: {
        'orderId': order.id.value,
        'total': order.total.present ? order.total.value : 'absent',
        'paid': order.paid.present ? order.paid.value : 'absent',
        'remaining': order.remaining.present ? order.remaining.value : 'absent',
        'garmentsCount': garments.length,
      },
    );

    // Encode garments as JSON and add to order companion
    final orderWithGarments = order.copyWith(
      garments: Value(encodeGarments(garments)),
    );

    await transaction(() async {
      // Use INSERT OR REPLACE to handle UNIQUE constraint violations
      await into(orders).insertOnConflictUpdate(orderWithGarments);
    });

    PerformanceLogger.endTiming(
      'insertOrder',
      context: '${garments.length} garments',
    );
  }

  Future<void> updateOrder(OrdersCompanion order) async {
    PerformanceLogger.startTiming('updateOrder');

    DetailedLogger.db(
      'Updating order with payment amounts',
      metadata: {
        'orderId': order.id.value,
        'total': order.total.present ? order.total.value : 'unchanged',
        'paid': order.paid.present ? order.paid.value : 'unchanged',
        'remaining': order.remaining.present
            ? order.remaining.value
            : 'unchanged',
      },
    );

    await (update(
      orders,
    )..where((o) => o.id.equals(order.id.value))).write(order);

    PerformanceLogger.endTiming(
      'updateOrder',
      context: 'order ${order.id.value}',
    );
  }

  Future<void> batchUpsertOrders(
    List<OrdersCompanion> ordersToInsert,
    List<OrdersCompanion> ordersToUpdate,
  ) async {
    if (ordersToInsert.isEmpty && ordersToUpdate.isEmpty) {
      return; // Skip if no work to do
    }

    PerformanceLogger.startTiming('batchUpsertOrders');

    // Use a single transaction for all operations for better performance
    await transaction(() async {
      // Batch inserts - use insertOnConflictUpdate for upsert semantics
      if (ordersToInsert.isNotEmpty) {
        PerformanceLogger.startTiming('batchUpsertOrders.inserts');
        for (final orderCompanion in ordersToInsert) {
          await into(orders).insertOnConflictUpdate(orderCompanion);
        }
        PerformanceLogger.endTiming('batchUpsertOrders.inserts');
      }

      // Batch updates - group updates to minimize overhead
      if (ordersToUpdate.isNotEmpty) {
        PerformanceLogger.startTiming('batchUpsertOrders.updates');
        for (final orderCompanion in ordersToUpdate) {
          await (update(orders)
                ..where((o) => o.id.equals(orderCompanion.id.value)))
              .write(orderCompanion);
        }
        PerformanceLogger.endTiming('batchUpsertOrders.updates');
      }
    });

    PerformanceLogger.endTiming(
      'batchUpsertOrders',
      context:
          '${ordersToInsert.length} inserts, ${ordersToUpdate.length} updates',
    );

    // Log database operation for monitoring
    DetailedLogger.db(
      'Batch upsert completed',
      metadata: {
        'inserts': ordersToInsert.length,
        'updates': ordersToUpdate.length,
        'total': ordersToInsert.length + ordersToUpdate.length,
      },
    );
  }

  Future<void> deleteOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      await transaction(() async {
        // Get the order data for audit logging before deletion
        final order = await getOrderById(validatedId);
        if (order != null) {
          // Log the deletion in audit logs
          await insertAuditLog(
            AuditLogsCompanion(
              id: Value(InputValidationService.generateSafeId()),
              operationType: const Value('delete'),
              entityType: const Value('order'),
              entityId: Value(validatedId),
              oldValues: Value(_serializeOrderForAudit(order)),
              newValues: const Value(null), // No new values for deletion
              metadata: Value(
                jsonEncode({
                  'orderNumber': order.orderNumber,
                  'customerName': order.customerName,
                  'total': order.total,
                  'status': order.status,
                  'deletedAt': DateTime.now().toUtc().toIso8601String(),
                }),
              ),
              createdAt: Value(DateTime.now().toUtc()),
            ),
          );
        }

        // First, delete all related data
        await deleteAttachmentsForOrder(validatedId);

        // Delete notification logs - handled at the service level for better error handling

        // Delete sync logs for this order
        await (delete(
          syncLogs,
        )..where((s) => s.orderId.equals(validatedId))).go();

        // Finally, delete the order itself
        await (delete(orders)..where((o) => o.id.equals(validatedId))).go();

        // Log deletion for operational purposes
        DetailedLogger.db(
          'Order deleted completely with all related data',
          metadata: {'orderId': validatedId},
        );
      });
    });
  }

  Future<void> deleteAttachmentsForOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      await (delete(
        attachments,
      )..where((a) => a.orderId.equals(validatedId))).go();
    });
  }

  Future<void> markOrderDeleted(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      // Get the order data for audit logging before marking as deleted
      final order = await getOrderById(validatedId);
      if (order != null) {
        // Log the soft deletion in audit logs
        await insertAuditLog(
          AuditLogsCompanion(
            id: Value(InputValidationService.generateSafeId()),
            operationType: const Value('soft_delete'),
            entityType: const Value('order'),
            entityId: Value(validatedId),
            oldValues: Value(_serializeOrderForAudit(order)),
            newValues: Value(
              _serializeOrderForAudit(order.copyWith(deleted: true)),
            ),
            metadata: Value(
              jsonEncode({
                'reason': 'User requested soft deletion',
                'deletedAt': DateTime.now().toUtc().toIso8601String(),
              }),
            ),
            createdAt: Value(DateTime.now().toUtc()),
          ),
        );
      }

      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          deleted: const Value(true),
          syncStatus: const Value('pending'),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

      // Log soft deletion for operational purposes
      DetailedLogger.db(
        'Order marked as deleted (soft delete), sync status set to pending',
        metadata: {'orderId': validatedId},
      );
    });
  }

  Future<void> markOrderComplete(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          status: const Value('completed'),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  // Additional methods for app initialization
  Future<List<Order>> getUnsyncedOrders() async {
    return await (select(orders)..where(
          (o) => o.syncStatus.equals('pending') & o.deleted.equals(false),
        ))
        .get();
  }

  Future<List<Order>> getAllOrders({int? limit, int? offset}) async {
    PerformanceLogger.startTiming('getAllOrders');
    final query = select(orders)
      ..where((o) => o.deleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);

    if (limit != null) {
      query.limit(limit, offset: offset ?? 0);
    }

    final result = await query.get();
    final duration = PerformanceLogger.endTiming('getAllOrders');

    PerformanceLogger.logDatabaseOperation(
      'getAllOrders',
      duration,
      table: 'orders',
      rowCount: result.length,
    );

    // Log warning for slow queries
    if (duration.inMilliseconds > 100) {
      DetailedLogger.warning(
        'Slow getAllOrders query detected',
        metadata: {
          'duration_ms': duration.inMilliseconds,
          'result_count': result.length,
          'limit': limit,
          'offset': offset,
        },
      );
    }

    return result;
  }

  // Optimized method for getting paginated orders with better performance
  Future<List<Order>> getOrdersPaginated({
    int page = 1,
    int pageSize = 50,
    String? status,
    String? searchQuery,
  }) async {
    PerformanceLogger.startTiming('getOrdersPaginated');

    final offset = (page - 1) * pageSize;

    var query = select(orders)..where((o) => o.deleted.equals(false));

    // Apply status filter if provided
    if (status != null && status != 'all') {
      query = query..where((o) => o.status.equals(status));
    }

    // Apply search filter if provided
    if (searchQuery != null && searchQuery.isNotEmpty) {
      final lowerQuery = searchQuery.toLowerCase();
      query = query
        ..where(
          (o) =>
              o.customerName.lower().contains(lowerQuery) |
              o.phone.contains(searchQuery) |
              o.orderNumber.lower().contains(lowerQuery) |
              o.notes.lower().contains(lowerQuery),
        );
    }

    // Apply sorting and pagination
    query = query
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ])
      ..limit(pageSize, offset: offset);

    final result = await query.get();
    final duration = PerformanceLogger.endTiming('getOrdersPaginated');

    PerformanceLogger.logDatabaseOperation(
      'getOrdersPaginated',
      duration,
      table: 'orders',
      rowCount: result.length,
    );

    return result;
  }

  // Get total count for pagination (cached for better performance)
  Future<int> getOrdersCount({String? status, String? searchQuery}) async {
    PerformanceLogger.startTiming('getOrdersCount');

    final query = selectOnly(orders)..addColumns([orders.id.count()]);

    // Apply same filters as getOrdersPaginated for consistency
    if (status != null && status != 'all') {
      query.where(orders.status.equals(status));
    }

    if (searchQuery != null && searchQuery.isNotEmpty) {
      final lowerQuery = searchQuery.toLowerCase();
      query.where(
        orders.deleted.equals(false) &
            (orders.customerName.lower().contains(lowerQuery) |
                orders.phone.contains(searchQuery) |
                orders.orderNumber.lower().contains(lowerQuery) |
                orders.notes.lower().contains(lowerQuery)),
      );
    } else {
      query.where(orders.deleted.equals(false));
    }

    final result = await query.getSingle();
    final count = result.read(orders.id.count()) ?? 0;
    final duration = PerformanceLogger.endTiming('getOrdersCount');

    PerformanceLogger.logDatabaseOperation(
      'getOrdersCount',
      duration,
      table: 'orders',
      rowCount: count,
    );

    return count;
  }

  Future<List<Order>> getOrdersForYear(int year) async {
    PerformanceLogger.startTiming('getOrdersForYear');
    final likeYearNew = '$year-%';
    final likeYearOld = 'DH-$year-%';
    final result =
        await (select(orders)
              ..where(
                (o) =>
                    o.deleted.equals(false) &
                    (o.orderNumber.like(likeYearNew) |
                        o.orderNumber.like(likeYearOld)),
              )
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.orderNumber,
                  mode: OrderingMode.desc,
                ),
              ])
              ..limit(100))
            .get();
    PerformanceLogger.logDatabaseOperation(
      'getOrdersForYear',
      PerformanceLogger.endTiming('getOrdersForYear'),
      table: 'orders',
      rowCount: result.length,
    );
    return result;
  }

  Future<void> markOrderActive(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          status: const Value('active'),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<void> enableNotificationsForOrders(List<String> orderIds) async {
    final validatedIds = orderIds
        .map((id) => InputValidationService.validateOrderId(id))
        .toList();
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.isIn(validatedIds))).write(
        OrdersCompanion(
          reminderEnabled: const Value(true),
          reminderDaysBeforeDelivery: const Value(1),
          reminderTime: const Value('12:00'),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  Future<void> updateNotificationIds(
    Map<String, int> orderIdToNotificationId,
  ) async {
    await db.safeExecute(() async {
      for (final entry in orderIdToNotificationId.entries) {
        final validatedId = InputValidationService.validateOrderId(entry.key);
        await (update(orders)..where((o) => o.id.equals(validatedId))).write(
          OrdersCompanion(
            notificationId: Value(entry.value),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
      }
    });
  }

  // Order queries
  Stream<List<Order>> watchActiveOrders() {
    return (select(orders)
          ..where((o) => o.status.equals('active') & o.deleted.equals(false))
          ..orderBy([(t) => OrderingTerm(expression: t.deliveryDate)]))
        .watch();
  }

  Stream<List<Order>> watchCompletedOrders() {
    return (select(orders)
          ..where((o) => o.status.equals('completed') & o.deleted.equals(false))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
          ]))
        .watch();
  }

  Stream<List<Order>> watchAllOrders() {
    return (select(orders)
          ..where((o) => o.deleted.equals(false))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          ]))
        .watch();
  }

  Future<List<Order>> getActiveOrders() async {
    return await (select(orders)
          ..where((o) => o.status.equals('active') & o.deleted.equals(false))
          ..orderBy([(t) => OrderingTerm(expression: t.deliveryDate)]))
        .get();
  }

  Future<List<Order>> getActiveOrdersWithoutNotifications() async {
    return await (select(orders)
          ..where(
            (o) =>
                o.status.equals('active') &
                o.deleted.equals(false) &
                o.reminderEnabled.equals(false),
          )
          ..orderBy([(t) => OrderingTerm(expression: t.deliveryDate)]))
        .get();
  }

  Future<Order?> getOrderById(String id) async {
    final validatedId = InputValidationService.validateOrderId(id);
    return await db.safeExecute(() async {
      final query = select(orders)..where((o) => o.id.equals(validatedId));
      final order = await query.getSingleOrNull();

      if (order != null) {
        DetailedLogger.db(
          'Retrieved order with payment amounts',
          metadata: {
            'orderId': order.id,
            'total': order.total,
            'paid': order.paid,
            'remaining': order.remaining,
          },
        );
      }

      return order;
    });
  }

  Future<List<Order>> searchOrders(String query) async {
    final validatedQuery = InputValidationService.validateSearchQuery(query);
    final lowerQuery = validatedQuery.toLowerCase();
    return await db.safeExecute(() async {
      return await (select(orders)
            ..where(
              (o) =>
                  o.customerName.lower().contains(lowerQuery) |
                  o.phone.contains(validatedQuery) |
                  o.orderNumber.lower().contains(lowerQuery) |
                  o.notes.lower().contains(lowerQuery),
            )
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.createdAt,
                mode: OrderingMode.desc,
              ),
            ]))
          .get();
    });
  }

  Future<List<Order>> searchOrdersWithFilters({
    String? query,
    String? status,
    DateTime? startDate,
    DateTime? endDate,
    String sortBy = 'created_at',
    String sortOrder = 'desc',
  }) async {
    var queryBuilder = select(orders);

    // Apply search filter
    if (query != null && query.isNotEmpty) {
      final lowerQuery = query.toLowerCase();
      queryBuilder = queryBuilder
        ..where(
          (o) =>
              o.customerName.lower().contains(lowerQuery) |
              o.phone.contains(query) |
              o.orderNumber.lower().contains(lowerQuery) |
              o.notes.lower().contains(lowerQuery),
        );
    }

    // Apply status filter
    if (status != null && status != 'all') {
      queryBuilder = queryBuilder..where((o) => o.status.equals(status));
    }

    // Apply date range filter
    if (startDate != null) {
      queryBuilder = queryBuilder
        ..where((o) => o.createdAt.isBiggerOrEqualValue(startDate));
    }
    if (endDate != null) {
      queryBuilder = queryBuilder
        ..where((o) => o.createdAt.isSmallerOrEqualValue(endDate));
    }

    // Apply sorting
    OrderingMode mode = sortOrder == 'desc'
        ? OrderingMode.desc
        : OrderingMode.asc;
    switch (sortBy) {
      case 'customer_name':
        queryBuilder = queryBuilder
          ..orderBy([
            (t) => OrderingTerm(expression: t.customerName, mode: mode),
          ]);
        break;
      case 'order_number':
        queryBuilder = queryBuilder
          ..orderBy([
            (t) => OrderingTerm(expression: t.orderNumber, mode: mode),
          ]);
        break;
      case 'delivery_date':
        queryBuilder = queryBuilder
          ..orderBy([
            (t) => OrderingTerm(expression: t.deliveryDate, mode: mode),
          ]);
        break;
      case 'status':
        queryBuilder = queryBuilder
          ..orderBy([(t) => OrderingTerm(expression: t.status, mode: mode)]);
        break;
      case 'created_at':
      default:
        queryBuilder = queryBuilder
          ..orderBy([(t) => OrderingTerm(expression: t.createdAt, mode: mode)]);
        break;
    }

    return await queryBuilder.get();
  }

  Future<Order?> getOrderByNumber(String orderNumber) async {
    final validatedOrderNumber = InputValidationService.validateOrderNumber(
      orderNumber,
    );
    return await db.safeExecute(() async {
      return await (select(orders)
            ..where((o) => o.orderNumber.equals(validatedOrderNumber)))
          .getSingleOrNull();
    });
  }

  // Sync operations
  Future<List<Order>> getPendingSyncOrders() async {
    return await (select(
      orders,
    )..where((o) => o.syncStatus.isIn(['pending', 'failed']))).get();
  }

  Future<List<Order>> getDeletedOrdersPendingSync() async {
    return await (select(orders)..where(
          (o) => o.deleted.equals(true) & o.syncStatus.equals('pending'),
        ))
        .get();
  }

  Future<List<Order>> getDeletedOrders({DateTime? since, int? limit}) async {
    var query = select(orders)..where((o) => o.deleted.equals(true));

    if (since != null) {
      query = query..where((o) => o.updatedAt.isBiggerThanValue(since));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);

    if (limit != null) {
      query = query..limit(limit);
    }

    return await query.get();
  }

  Future<void> recoverOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      // Get the order data for audit logging before recovery
      final order = await getOrderById(validatedId);
      if (order != null) {
        // Log the recovery in audit logs
        await insertAuditLog(
          AuditLogsCompanion(
            id: Value(InputValidationService.generateSafeId()),
            operationType: const Value('recover'),
            entityType: const Value('order'),
            entityId: Value(validatedId),
            oldValues: Value(_serializeOrderForAudit(order)),
            newValues: Value(
              _serializeOrderForAudit(order.copyWith(deleted: false)),
            ),
            metadata: Value(
              jsonEncode({
                'reason': 'User requested order recovery',
                'recoveredAt': DateTime.now().toUtc().toIso8601String(),
              }),
            ),
            createdAt: Value(DateTime.now().toUtc()),
          ),
        );
      }

      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          deleted: const Value(false),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

      // Log recovery for operational purposes
      DetailedLogger.db(
        'Order recovered from deletion',
        metadata: {'orderId': validatedId},
      );
    });
  }

  Future<bool> canRecoverOrder(String orderId) async {
    final order = await getOrderById(orderId);
    if (order == null || !order.deleted) {
      return false;
    }

    // Check if order was deleted within recovery window (7 days)
    final recoveryWindow = DateTime.now().subtract(const Duration(days: 7));
    return order.updatedAt.isAfter(recoveryWindow);
  }

  Future<void> markOrderSyncing(String id) async {
    final validatedId = InputValidationService.validateOrderId(id);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(syncStatus: const Value('syncing')),
      );
    });
  }

  Future<void> markOrderSynced(
    String id,
    String remoteId,
    DateTime updatedAt,
  ) async {
    final validatedId = InputValidationService.validateOrderId(id);
    final validatedRemoteId = InputValidationService.validateOrderId(remoteId);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          syncStatus: const Value('synced'),
          remoteId: Value(validatedRemoteId),
          updatedAt: Value(updatedAt),
        ),
      );
    });
  }

  Future<void> markOrderSyncFailed(String id, String errorMessage) async {
    final validatedId = InputValidationService.validateOrderId(id);
    final validatedErrorMessage = InputValidationService.validateErrorMessage(
      errorMessage,
    );

    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(syncStatus: const Value('failed')),
      );

      // Log the error
      await insertSyncLog(
        SyncLogsCompanion(
          id: Value(InputValidationService.generateSafeId()),
          orderId: Value(validatedId),
          status: const Value('failed'),
          errorMessage: Value(validatedErrorMessage),
          attemptCount: const Value(1),
          createdAt: Value(DateTime.now().toUtc()),
          lastAttemptAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  Future<void> updateOrderRemoteId(String orderId, String remoteId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    final validatedRemoteId = InputValidationService.validateOrderId(remoteId);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          remoteId: Value(validatedRemoteId),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<void> batchUpdateSyncStatus(
    List<String> syncedOrderIds,
    Map<String, String> failedOrderIds,
  ) async {
    PerformanceLogger.startTiming('batchUpdateSyncStatus');
    await transaction(() async {
      final now = DateTime.now();
      for (final orderId in syncedOrderIds) {
        await (update(orders)..where((o) => o.id.equals(orderId))).write(
          OrdersCompanion(
            syncStatus: const Value('synced'),
            updatedAt: Value(now),
          ),
        );
      }
      for (final entry in failedOrderIds.entries) {
        await (update(orders)..where((o) => o.id.equals(entry.key))).write(
          OrdersCompanion(
            syncStatus: const Value('failed'),
            updatedAt: Value(now),
          ),
        );
      }
    });
    PerformanceLogger.endTiming(
      'batchUpdateSyncStatus',
      context:
          '${syncedOrderIds.length} synced, ${failedOrderIds.length} failed',
    );
  }

  // Attachment operations
  Future<List<Attachment>> getAttachmentsForOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    return await db.safeExecute(() async {
      return await (select(
        attachments,
      )..where((a) => a.orderId.equals(validatedId))).get();
    });
  }

  Future<void> insertAttachment(AttachmentsCompanion attachment) async {
    await into(attachments).insert(attachment);
  }

  Future<void> updateAttachment(AttachmentsCompanion attachment) async {
    await (update(
      attachments,
    )..where((a) => a.id.equals(attachment.id.value))).write(attachment);
  }

  Future<Attachment?> getAttachmentById(String attachmentId) async {
    final validatedId = InputValidationService.validateOrderId(attachmentId);
    return await db.safeExecute(() async {
      return await (select(
        attachments,
      )..where((a) => a.id.equals(validatedId))).getSingleOrNull();
    });
  }

  Future<void> deleteAttachment(String attachmentId) async {
    final validatedId = InputValidationService.validateOrderId(attachmentId);
    await db.safeExecute(() async {
      await (delete(attachments)..where((a) => a.id.equals(validatedId))).go();
    });
  }

  /// Delete all orders and related records (garments, attachments, sync logs)
  Future<void> deleteAllOrdersAndRelated() async {
    await db.safeExecute(() async {
      await transaction(() async {
        await delete(attachments).go();
        await delete(orders).go();
        await delete(syncLogs).go();
      });
    });
  }

  // Sync log operations
  Future<void> insertSyncLog(SyncLogsCompanion syncLog) async {
    await into(syncLogs).insert(syncLog);
  }

  // Audit log operations
  Future<void> insertAuditLog(AuditLogsCompanion auditLog) async {
    await into(auditLogs).insert(auditLog);
  }

  Future<List<AuditLog>> getAuditLogs({
    String? entityType,
    String? entityId,
    String? operationType,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    var query = select(auditLogs);

    if (entityType != null) {
      query = query..where((a) => a.entityType.equals(entityType));
    }
    if (entityId != null) {
      query = query..where((a) => a.entityId.equals(entityId));
    }
    if (operationType != null) {
      query = query..where((a) => a.operationType.equals(operationType));
    }
    if (fromDate != null) {
      query = query..where((a) => a.createdAt.isBiggerOrEqualValue(fromDate));
    }
    if (toDate != null) {
      query = query..where((a) => a.createdAt.isSmallerOrEqualValue(toDate));
    }

    return await (query..orderBy([
          (a) => OrderingTerm(expression: a.createdAt, mode: OrderingMode.desc),
        ]))
        .get();
  }

  Future<List<AuditLog>> getAuditLogsForOrder(String orderId) async {
    return await getAuditLogs(entityId: orderId, entityType: 'order');
  }

  Future<List<AuditLog>> getAllAuditLogs() async {
    return await (select(auditLogs)..orderBy([
          (a) => OrderingTerm(expression: a.createdAt, mode: OrderingMode.desc),
        ]))
        .get();
  }

  Future<List<SyncLog>> getSyncLogs() async {
    return await (select(
      syncLogs,
    )..orderBy([(s) => OrderingTerm.desc(s.createdAt)])).get();
  }

  Future<List<SyncLog>> getFailedSyncLogs() async {
    return await (select(syncLogs)
          ..where((s) => s.status.equals('failed'))
          ..orderBy([(s) => OrderingTerm.desc(s.createdAt)]))
        .get();
  }

  Future<List<SyncLog>> getSyncLogsForOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    return await db.safeExecute(() async {
      return await (select(syncLogs)
            ..where((s) => s.orderId.equals(validatedId))
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.createdAt,
                mode: OrderingMode.desc,
              ),
            ]))
          .get();
    });
  }

  Future<List<SyncLog>> getAllSyncLogs() async {
    return await (select(syncLogs)..orderBy([
          (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
        ]))
        .get();
  }

  // Statistics
  Future<int> getTotalOrdersCount() async {
    final result =
        await (selectOnly(orders)
              ..addColumns([orders.id.count()])
              ..where(orders.deleted.equals(false)))
            .getSingle();
    return result.read(orders.id.count()) ?? 0;
  }

  Future<int> getActiveOrdersCount() async {
    final result =
        await (selectOnly(orders)
              ..addColumns([orders.id.count()])
              ..where(
                orders.status.equals('active') & orders.deleted.equals(false),
              ))
            .getSingle();
    return result.read(orders.id.count()) ?? 0;
  }

  Future<int> getPendingSyncCount() async {
    final result =
        await (selectOnly(orders)
              ..addColumns([orders.id.count()])
              ..where(orders.syncStatus.isIn(['pending', 'failed'])))
            .getSingle();
    return result.read(orders.id.count()) ?? 0;
  }

  Future<int> getSyncedCount() async {
    final result =
        await (selectOnly(orders)
              ..addColumns([orders.id.count()])
              ..where(orders.syncStatus.equals('synced')))
            .getSingle();
    return result.read(orders.id.count()) ?? 0;
  }

  Future<void> clearSyncLogs() async {
    await delete(syncLogs).go();
  }

  Future<void> insertQueueOperation(
    NetworkOperationsQueueCompanion operation,
  ) async {
    await into(networkOperationsQueue).insert(operation);
  }

  Future<void> updateQueueOperation(
    NetworkOperationsQueueCompanion operation,
  ) async {
    await (update(
      networkOperationsQueue,
    )..where((t) => t.id.equals(operation.id.value))).write(operation);
  }

  Future<List<NetworkOperationsQueueData>> getQueuedOperations({
    int? limit,
  }) async {
    final query = select(networkOperationsQueue)
      ..where((t) => t.status.equals('queued'))
      ..orderBy([
        (t) => OrderingTerm(expression: t.priority),
        (t) => OrderingTerm(expression: t.createdAt),
      ]);

    if (limit != null) {
      query.limit(limit);
    }

    return await query.get();
  }

  Future<List<NetworkOperationsQueueData>> getInProgressOperations() async {
    return await (select(networkOperationsQueue)
          ..where((t) => t.status.equals('in_progress'))
          ..orderBy([(t) => OrderingTerm(expression: t.lastAttemptAt)]))
        .get();
  }

  Future<List<NetworkOperationsQueueData>> getPausedOperations() async {
    return await (select(networkOperationsQueue)
          ..where((t) => t.status.equals('paused'))
          ..orderBy([
            (t) => OrderingTerm(expression: t.priority),
            (t) => OrderingTerm(expression: t.lastAttemptAt),
          ]))
        .get();
  }

  Future<List<NetworkOperationsQueueData>> getFailedOperations() async {
    return await (select(networkOperationsQueue)
          ..where((t) => t.status.equals('failed'))
          ..orderBy([
            (t) => OrderingTerm(
              expression: t.lastAttemptAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .get();
  }

  Future<List<NetworkOperationsQueueData>> getAllQueueOperations() async {
    return await (select(networkOperationsQueue)..orderBy([
          (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
        ]))
        .get();
  }

  Future<NetworkOperationsQueueData?> getQueueOperationById(String id) async {
    return await (select(
      networkOperationsQueue,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<NetworkOperationsQueueData?> getQueueOperationByEntity({
    required String entityId,
    required String operationType,
  }) async {
    return await (select(networkOperationsQueue)..where(
          (t) =>
              t.entityId.equals(entityId) &
              t.operationType.equals(operationType) &
              t.status.isNotIn(['completed', 'failed']),
        ))
        .getSingleOrNull();
  }

  Future<void> deleteQueueOperation(String id) async {
    await (delete(networkOperationsQueue)..where((t) => t.id.equals(id))).go();
  }

  Future<void> cleanupCompletedOperations({
    Duration olderThan = const Duration(days: 7),
  }) async {
    final cutoffDate = DateTime.now().subtract(olderThan);
    await (delete(networkOperationsQueue)..where(
          (t) =>
              t.status.equals('completed') &
              t.completedAt.isSmallerThanValue(cutoffDate),
        ))
        .go();
  }

  Future<void> deleteFailedOperations() async {
    await (delete(
      networkOperationsQueue,
    )..where((t) => t.status.equals('failed'))).go();
  }

  Future<Map<String, int>> getQueueStatistics() async {
    final allOps = await getAllQueueOperations();

    return {
      'total': allOps.length,
      'queued': allOps.where((op) => op.status == 'queued').length,
      'in_progress': allOps.where((op) => op.status == 'in_progress').length,
      'paused': allOps.where((op) => op.status == 'paused').length,
      'completed': allOps.where((op) => op.status == 'completed').length,
      'failed': allOps.where((op) => op.status == 'failed').length,
    };
  }
}
