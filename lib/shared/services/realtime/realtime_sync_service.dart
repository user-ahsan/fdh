import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show Value;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../core/detailed_logger.dart';
import '../core/error_handling_service.dart';
import 'realtime_status_emitter.dart';

/// Realtime sync over a Supabase Postgres changes channel.
///
/// Crash fix (P0, 6 Dec 2026, two FATAL Sentry alerts):
/// "Bad state: Cannot add new events after calling close".
/// The old code closed its status StreamController inside dispose,
/// then a reconnect timer or a channel status callback added an event
/// to the closed controller. This version fixes that by:
/// - routing every status event through [RealtimeStatusEmitter],
///   whose emit never throws after close,
/// - splitting channel teardown ([_closeChannel]) from full dispose,
///   so reconnect never closes the status stream,
/// - making [dispose] idempotent with a guard flag,
/// - guarding every async callback against the disposed state,
/// - reopening the emitter on initialize after dispose so a hot
///   restart or manual reconnect works.
class RealtimeSyncService {
  RealtimeSyncService(this._ordersDao, this._supabase);

  final OrdersDao _ordersDao;
  final SupabaseClient _supabase;

  RealtimeChannel? _ordersChannel;
  StreamSubscription? _channelStatusSubscription;
  StreamSubscription? _connectivitySubscription;

  bool _isInitialized = false;
  bool _isConnected = false;
  bool _isConnecting = false;
  bool _disposed = false;
  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;
  static const int _maxReconnectAttempts = 5;
  static const Duration _reconnectBaseDelay = Duration(seconds: 1);
  static const Duration _reconnectMaxDelay = Duration(minutes: 5);

  final RealtimeStatusEmitter<RealtimeStatus> _statusEmitter =
      RealtimeStatusEmitter<RealtimeStatus>();

  Stream<RealtimeStatus> get statusStream => _statusEmitter.stream;
  bool get isConnected => _isConnected;
  bool get isDisposed => _disposed;

  Future<void> initialize() async {
    if (_isInitialized) {
      DetailedLogger.info('Realtime already initialized');
      return;
    }

    // Hot restart path: the service was disposed and is being used
    // again. Reopen the emitter and reset state instead of adding
    // events to a closed controller.
    if (_disposed) {
      _statusEmitter.reopen();
      _disposed = false;
      _isConnected = false;
      _isConnecting = false;
      _reconnectAttempts = 0;
    }

    try {
      DetailedLogger.methodEntry('RealtimeSyncService.initialize');

      final session = _supabase.auth.currentSession;
      if (session == null) {
        DetailedLogger.error('Cannot initialize realtime: No session');
        return;
      }

      final userId = session.user.id;

      // Setup connectivity monitoring for automatic reconnection
      _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
        (results) async {
          final hasConnection = results.any(
            (result) =>
                result == ConnectivityResult.wifi ||
                result == ConnectivityResult.mobile ||
                result == ConnectivityResult.ethernet,
          );

          if (_disposed) return;

          if (hasConnection && !_isConnected && !_isConnecting) {
            DetailedLogger.info(
              'Network connection restored, attempting to reconnect realtime',
            );
            await _reconnectWithBackoff();
          } else if (!hasConnection && _isConnected) {
            DetailedLogger.warning(
              'Network connection lost, marking realtime as disconnected',
            );
            _isConnected = false;
            _emitStatus('disconnected');
          }
        },
        onError: (Object error) {
          DetailedLogger.error(
            'Realtime connectivity stream error: $error',
          );
        },
      );

      await _connectRealtimeChannel(userId);

      _isInitialized = true;
      DetailedLogger.success('Realtime sync initialized');
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to initialize realtime: $e',
        exception: e,
        context: 'RealtimeSyncService.initialize',
      );
    }
  }

  Future<void> _connectRealtimeChannel(String userId) async {
    if (_isConnecting || _disposed) return;

    _isConnecting = true;
    _reconnectAttempts = 0;

    try {
      DetailedLogger.info('Connecting to realtime channel for user: $userId');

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
            callback: _handleOrderInsert,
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
            callback: _handleOrderUpdate,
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
            callback: _handleOrderDelete,
          )
          .subscribe((status, error) {
            if (_disposed) return;
            _isConnecting = false;

            if (status == RealtimeSubscribeStatus.subscribed) {
              DetailedLogger.info('Realtime channel subscribed successfully');
              _isConnected = true;
              _reconnectAttempts = 0;
              _reconnectTimer?.cancel();
              _reconnectTimer = null;
            } else if (status == RealtimeSubscribeStatus.timedOut) {
              DetailedLogger.warning('Realtime channel subscription timed out');
              _isConnected = false;
              _scheduleReconnect();
            } else if (status == RealtimeSubscribeStatus.closed) {
              DetailedLogger.warning('Realtime channel closed');
              _isConnected = false;
              _scheduleReconnect();
            } else {
              _isConnected = status == RealtimeSubscribeStatus.subscribed;
            }

            _emitStatus(status.toString());

            if (error != null) {
              ErrorHandlingService.handleError(
                'Realtime subscription error: $error',
                type: ErrorType.network,
                context: 'RealtimeSyncService._connectRealtimeChannel',
              );
              _scheduleReconnect();
            }
          });

      DetailedLogger.success('Realtime channel setup completed');
    } catch (e) {
      _isConnecting = false;
      ErrorHandlingService.handleError(
        'Failed to connect realtime channel: $e',
        exception: e,
        type: ErrorType.network,
        context: 'RealtimeSyncService._connectRealtimeChannel',
      );
      _scheduleReconnect();
    }
  }

  /// Emits a status event. Never throws, even after dispose, because
  /// the emitter drops events once closed.
  void _emitStatus(String status) {
    _statusEmitter.emit(
      RealtimeStatus(
        isConnected: _isConnected,
        channel: 'orders',
        status: status,
      ),
    );
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      DetailedLogger.error('Max reconnection attempts reached, giving up');
      return;
    }

    _reconnectAttempts++;
    final delay = _calculateReconnectDelay(_reconnectAttempts);

    DetailedLogger.info(
      'Scheduling reconnection attempt $_reconnectAttempts in ${delay.inSeconds}s',
    );

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () async {
      if (_disposed) return;
      final session = _supabase.auth.currentSession;
      if (session != null) {
        await _connectRealtimeChannel(session.user.id);
      }
    });
  }

  Duration _calculateReconnectDelay(int attempt) {
    // Exponential backoff with jitter
    final baseDelay = _reconnectBaseDelay * (1 << (attempt - 1));
    final maxDelay = Duration(
      milliseconds:
          (baseDelay.inMilliseconds +
                  (DateTime.now().millisecondsSinceEpoch % 1000))
              .clamp(
                _reconnectBaseDelay.inMilliseconds,
                _reconnectMaxDelay.inMilliseconds,
              ),
    );
    return maxDelay;
  }

  Future<void> _reconnectWithBackoff() async {
    if (_isConnecting || _disposed) return;

    final session = _supabase.auth.currentSession;
    if (session == null) {
      DetailedLogger.warning('Cannot reconnect: No active session');
      return;
    }

    DetailedLogger.info('Starting reconnection with backoff');
    // Close only the channel, never the status stream. The old code
    // called dispose here, which closed the controller and crashed
    // on the next status event.
    await _closeChannel();
    await _connectRealtimeChannel(session.user.id);
  }

  Future<void> _handleOrderInsert(PostgresChangePayload payload) async {
    if (_disposed) return;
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
    if (_disposed) return;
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
    if (_disposed) return;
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
    // Log measurements for debugging
    if (record['measurements'] != null) {
      DetailedLogger.info(
        'Realtime INSERT: Order ${record['order_number']} has measurements',
        metadata: {
          'orderId': record['id'],
          'measurementsType': record['measurements'].runtimeType.toString(),
          'hasMeasurements': true,
        },
      );
    } else {
      DetailedLogger.info(
        'Realtime INSERT: Order ${record['order_number']} has NO measurements',
        metadata: {'orderId': record['id'], 'hasMeasurements': false},
      );
    }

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
      measurements: Value(
        record['measurements'] != null
            ? (record['measurements'] is String
                  ? (record['measurements'] as String).isNotEmpty &&
                            record['measurements'] != '{}' &&
                            record['measurements'] != 'null'
                        ? record['measurements'] as String
                        : null
                  : record['measurements'] is Map &&
                        (record['measurements'] as Map).isNotEmpty
                  ? jsonEncode(record['measurements'])
                  : null)
            : null,
      ),
      garments: Value(
        record['garments'] != null
            ? (record['garments'] is String
                  ? record['garments'] as String
                  : jsonEncode(record['garments']))
            : null,
      ),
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
    // Log measurements for debugging
    if (record['measurements'] != null) {
      DetailedLogger.info(
        'Realtime UPDATE: Order ${record['order_number']} has measurements',
        metadata: {
          'localId': localId,
          'remoteId': record['id'],
          'measurementsType': record['measurements'].runtimeType.toString(),
          'hasMeasurements': true,
        },
      );
    } else {
      DetailedLogger.info(
        'Realtime UPDATE: Order ${record['order_number']} has NO measurements',
        metadata: {
          'localId': localId,
          'remoteId': record['id'],
          'hasMeasurements': false,
        },
      );
    }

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
      measurements: Value(
        record['measurements'] != null
            ? (record['measurements'] is String
                  ? (record['measurements'] as String).isNotEmpty &&
                            record['measurements'] != '{}' &&
                            record['measurements'] != 'null'
                        ? record['measurements'] as String
                        : null
                  : record['measurements'] is Map &&
                        (record['measurements'] as Map).isNotEmpty
                  ? jsonEncode(record['measurements'])
                  : null)
            : null,
      ),
      garments: Value(
        record['garments'] != null
            ? (record['garments'] is String
                  ? record['garments'] as String
                  : jsonEncode(record['garments']))
            : null,
      ),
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

  /// Tears down the channel, timer and subscriptions, but keeps the
  /// status stream open so a reconnect can keep emitting. Safe to
  /// call repeatedly.
  Future<void> _closeChannel() async {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;

    if (_ordersChannel != null) {
      try {
        await _ordersChannel?.unsubscribe();
      } catch (_) {
        // Unsubscribe must never throw during teardown.
      }
      _ordersChannel = null;
    }

    await _channelStatusSubscription?.cancel();
    _channelStatusSubscription = null;

    _isConnected = false;
    _isConnecting = false;
  }

  /// Fully disposes the service. Idempotent: a second call, or a
  /// call racing with a reconnect, never throws and never closes an
  /// already closed controller.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    DetailedLogger.info('Disposing RealtimeSyncService');

    await _closeChannel();
    await _statusEmitter.dispose();

    _isInitialized = false;
    _reconnectAttempts = 0;

    DetailedLogger.success('RealtimeSyncService disposed');
  }

  Future<void> reconnect() async {
    DetailedLogger.info('Manual reconnection requested');
    await _closeChannel();

    final session = _supabase.auth.currentSession;
    if (session != null) {
      _isInitialized = false;
      await initialize();
    } else {
      DetailedLogger.warning('Cannot reconnect: No active session');
    }
  }
}

class RealtimeStatus {
  RealtimeStatus({
    required this.isConnected,
    required this.channel,
    required this.status,
  });

  final bool isConnected;
  final String channel;
  final String status;
}
