import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../core/error_handling_service.dart';
import '../core/detailed_logger.dart';
import 'package:drift/drift.dart' show Value;

class RealtimeSyncService {
  final OrdersDao _ordersDao;
  final SupabaseClient _supabase;

  RealtimeChannel? _ordersChannel;
  StreamSubscription? _channelStatusSubscription;

  bool _isInitialized = false;
  bool _isConnected = false;
  final StreamController<RealtimeStatus> _statusController =
      StreamController<RealtimeStatus>.broadcast();

  Stream<RealtimeStatus> get statusStream => _statusController.stream;
  bool get isConnected => _isConnected;

  RealtimeSyncService(this._ordersDao, this._supabase);

  Future<void> initialize() async {
    if (_isInitialized) {
      DetailedLogger.info('Realtime already initialized');
      return;
    }

    try {
      DetailedLogger.methodEntry('RealtimeSyncService.initialize');

      final session = _supabase.auth.currentSession;
      if (session == null) {
        DetailedLogger.error('Cannot initialize realtime: No session');
        return;
      }

      final userId = session.user.id;

      _ordersChannel = _supabase.channel('orders_realtime_$userId');

      _ordersChannel!
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'orders',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'owner',
              value: userId,
            ),
            callback: (payload) => _handleOrderInsert(payload),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'orders',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'owner',
              value: userId,
            ),
            callback: (payload) => _handleOrderUpdate(payload),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.delete,
            schema: 'public',
            table: 'orders',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'owner',
              value: userId,
            ),
            callback: (payload) => _handleOrderDelete(payload),
          )
          .subscribe((status, error) {
            DetailedLogger.info('Orders channel status: $status');
            _isConnected = status == RealtimeSubscribeStatus.subscribed;
            _statusController.add(
              RealtimeStatus(
                isConnected: _isConnected,
                channel: 'orders',
                status: status.toString(),
              ),
            );

            if (error != null) {
              ErrorHandlingService.handleError(
                'Realtime subscription error: $error',
                type: ErrorType.network,
                context: 'RealtimeSyncService.initialize',
              );
            }
          });

      _isInitialized = true;
      DetailedLogger.success('Realtime sync initialized');
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to initialize realtime: $e',
        exception: e,
        type: ErrorType.application,
        context: 'RealtimeSyncService.initialize',
      );
    }
  }

  Future<void> _handleOrderInsert(PostgresChangePayload payload) async {
    try {
      DetailedLogger.info(
        'Realtime: Order inserted',
        metadata: payload.newRecord,
      );

      final record = payload.newRecord;

      final remoteId = record['id'] as String;
      final localId = record['local_id'] as String?;

      Order? existingOrder;
      if (localId != null) {
        existingOrder = await _ordersDao.getOrderById(localId);
      }

      if (existingOrder == null) {
        await _insertOrderFromRemote(record);
      } else {
        if (existingOrder.remoteId != remoteId && localId != null) {
          await _ordersDao.updateOrderRemoteId(localId, remoteId);
        }
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to handle order insert: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'RealtimeSyncService._handleOrderInsert',
      );
    }
  }

  Future<void> _handleOrderUpdate(PostgresChangePayload payload) async {
    try {
      DetailedLogger.info(
        'Realtime: Order updated',
        metadata: payload.newRecord,
      );

      final record = payload.newRecord;

      final remoteId = record['id'] as String;
      final localId = record['local_id'] as String?;
      final remoteUpdatedAt = DateTime.parse(record['updated_at'] as String);

      Order? localOrder;
      if (localId != null) {
        localOrder = await _ordersDao.getOrderById(localId);
      }

      if (localOrder == null) {
        final allOrders = await _ordersDao.getAllOrders();
        try {
          localOrder = allOrders.firstWhere((o) => o.remoteId == remoteId);
        } catch (_) {
          return;
        }
      }

      if (remoteUpdatedAt.isAfter(localOrder.updatedAt)) {
        await _updateOrderFromRemote(localOrder.id, record);
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to handle order update: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'RealtimeSyncService._handleOrderUpdate',
      );
    }
  }

  Future<void> _handleOrderDelete(PostgresChangePayload payload) async {
    try {
      DetailedLogger.info(
        'Realtime: Order deleted',
        metadata: payload.oldRecord,
      );

      final record = payload.oldRecord;

      final remoteId = record['id'] as String;
      final localId = record['local_id'] as String?;

      if (localId != null) {
        await _ordersDao.deleteOrder(localId);
      } else {
        final allOrders = await _ordersDao.getAllOrders();
        try {
          final order = allOrders.firstWhere((o) => o.remoteId == remoteId);
          await _ordersDao.deleteOrder(order.id);
        } catch (_) {
          return;
        }
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to handle order delete: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'RealtimeSyncService._handleOrderDelete',
      );
    }
  }

  Future<void> _insertOrderFromRemote(Map<String, dynamic> record) async {
    final companion = OrdersCompanion(
      id: Value(record['local_id'] as String? ?? record['id'] as String),
      orderNumber: Value(record['order_number'] as String),
      customerName: Value(record['customer_name'] as String),
      phone: Value(record['phone'] as String),
      address: Value(record['address'] as String?),
      orderReceivedAt: Value(
        DateTime.parse(record['order_received_at'] as String),
      ),
      deliveryDate: Value(DateTime.parse(record['delivery_date'] as String)),
      status: Value(record['status'] as String),
      notes: Value(record['notes'] as String?),
      total: Value((record['total'] as num?)?.toDouble() ?? 0.0),
      paid: Value((record['paid'] as num?)?.toDouble() ?? 0.0),
      remaining: Value((record['remaining'] as num?)?.toDouble() ?? 0.0),
      createdAt: Value(DateTime.parse(record['created_at'] as String)),
      updatedAt: Value(DateTime.parse(record['updated_at'] as String)),
      syncStatus: const Value('synced'),
      remoteId: Value(record['id'] as String),
      deleted: Value(record['deleted'] as bool? ?? false),
    );

    await _ordersDao.insertOrder(companion, []);
  }

  Future<void> _updateOrderFromRemote(
    String localId,
    Map<String, dynamic> record,
  ) async {
    final companion = OrdersCompanion(
      id: Value(localId),
      orderNumber: Value(record['order_number'] as String),
      customerName: Value(record['customer_name'] as String),
      phone: Value(record['phone'] as String),
      address: Value(record['address'] as String?),
      orderReceivedAt: Value(
        DateTime.parse(record['order_received_at'] as String),
      ),
      deliveryDate: Value(DateTime.parse(record['delivery_date'] as String)),
      status: Value(record['status'] as String),
      notes: Value(record['notes'] as String?),
      total: Value((record['total'] as num?)?.toDouble() ?? 0.0),
      paid: Value((record['paid'] as num?)?.toDouble() ?? 0.0),
      remaining: Value((record['remaining'] as num?)?.toDouble() ?? 0.0),
      updatedAt: Value(DateTime.parse(record['updated_at'] as String)),
      syncStatus: const Value('synced'),
      remoteId: Value(record['id'] as String),
      deleted: Value(record['deleted'] as bool? ?? false),
    );

    await _ordersDao.updateOrder(companion);
  }

  Future<void> dispose() async {
    await _ordersChannel?.unsubscribe();
    await _channelStatusSubscription?.cancel();
    await _statusController.close();
    _isInitialized = false;
    _isConnected = false;
  }

  Future<void> reconnect() async {
    await dispose();
    await initialize();
  }
}

class RealtimeStatus {
  final bool isConnected;
  final String channel;
  final String status;

  RealtimeStatus({
    required this.isConnected,
    required this.channel,
    required this.status,
  });
}
