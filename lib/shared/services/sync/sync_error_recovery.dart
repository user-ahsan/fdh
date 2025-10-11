import 'dart:async';
import '../../../features/sync/data/sync_service.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../auth/auth_service.dart';
import '../core/error_handling_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum SyncErrorType {
  network,
  authentication,
  database,
  conflict,
  timeout,
  rateLimited,
  unknown,
}

class SyncError {
  final SyncErrorType type;
  final String message;
  final String? orderId;
  final dynamic originalError;
  final DateTime timestamp;

  SyncError({
    required this.type,
    required this.message,
    this.orderId,
    this.originalError,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class SyncErrorRecovery {
  final SyncService _syncService;
  final OrdersDao _ordersDao;

  SyncErrorRecovery(
    this._syncService,
    AuthService authService,
    this._ordersDao,
  );

  Future<bool> recoverFromError(SyncError error) async {
    switch (error.type) {
      case SyncErrorType.network:
        return await _recoverFromNetworkError(error);
      case SyncErrorType.authentication:
        return await _recoverFromAuthError(error);
      case SyncErrorType.database:
        return await _recoverFromDatabaseError(error);
      case SyncErrorType.conflict:
        return await _recoverFromConflict(error);
      case SyncErrorType.timeout:
        return await _recoverFromTimeout(error);
      case SyncErrorType.rateLimited:
        return await _recoverFromRateLimit(error);
      case SyncErrorType.unknown:
        return false;
    }
  }

  Future<bool> _recoverFromNetworkError(SyncError error) async {
    await Future.delayed(const Duration(seconds: 5));

    try {
      if (error.orderId != null) {
        await _syncService.retryOrderSync(error.orderId!);
      } else {
        await _syncService.syncPendingOrders();
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> _recoverFromAuthError(SyncError error) async {
    try {
      final response = await Supabase.instance.client.auth.refreshSession();
      if (response.session == null) {
        return false;
      }

      if (error.orderId != null) {
        await _syncService.retryOrderSync(error.orderId!);
      } else {
        await _syncService.syncPendingOrders();
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> _recoverFromDatabaseError(SyncError error) async {
    ErrorHandlingService.handleError(
      'Database error requires attention: ${error.message}',
      type: ErrorType.database,
      context: 'SyncErrorRecovery._recoverFromDatabaseError',
      metadata: {'orderId': error.orderId},
    );
    return false;
  }

  Future<bool> _recoverFromConflict(SyncError error) async {
    if (error.orderId == null) return false;

    try {
      final order = await _ordersDao.getOrderById(error.orderId!);
      if (order == null) return false;

      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return false;

      final remoteOrder = await Supabase.instance.client
          .from('orders')
          .select()
          .eq('id', order.remoteId ?? order.id)
          .maybeSingle();

      if (remoteOrder != null) {
        return true;
      }

      return false;
    } catch (e) {
      return false;
    }
  }

  Future<bool> _recoverFromTimeout(SyncError error) async {
    await Future.delayed(const Duration(seconds: 2));

    try {
      if (error.orderId != null) {
        await _syncService.retryOrderSync(error.orderId!);
      } else {
        await _syncService.syncPendingOrders();
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> _recoverFromRateLimit(SyncError error) async {
    await Future.delayed(const Duration(seconds: 60));

    try {
      if (error.orderId != null) {
        await _syncService.retryOrderSync(error.orderId!);
      } else {
        await _syncService.syncPendingOrders();
      }
      return true;
    } catch (e) {
      return false;
    }
  }

  static SyncErrorType categorizeError(dynamic error) {
    final errorStr = error.toString().toLowerCase();

    if (errorStr.contains('network') ||
        errorStr.contains('socket') ||
        errorStr.contains('connection')) {
      return SyncErrorType.network;
    }

    if (errorStr.contains('auth') ||
        errorStr.contains('token') ||
        errorStr.contains('session') ||
        errorStr.contains('401')) {
      return SyncErrorType.authentication;
    }

    if (errorStr.contains('database') ||
        errorStr.contains('sql') ||
        errorStr.contains('drift')) {
      return SyncErrorType.database;
    }

    if (errorStr.contains('conflict') || errorStr.contains('409')) {
      return SyncErrorType.conflict;
    }

    if (errorStr.contains('timeout')) {
      return SyncErrorType.timeout;
    }

    if (errorStr.contains('rate') ||
        errorStr.contains('429') ||
        errorStr.contains('too many')) {
      return SyncErrorType.rateLimited;
    }

    return SyncErrorType.unknown;
  }
}
