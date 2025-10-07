import 'package:supabase_flutter/supabase_flutter.dart';
import '../../orders/data/db/orders_dao.dart';

/// Service for checking actual sync status by querying Supabase
class SyncStatusService {
  final OrdersDao _ordersDao;
  final SupabaseClient _supabase;

  SyncStatusService(this._ordersDao, this._supabase);

  /// Check if we can connect to Supabase and get actual sync status
  Future<SyncStatusResult> checkSyncStatus() async {
    try {
      // status log removed in production; rely on ErrorHandlingService for errors only

      // Check authentication first
      final session = _supabase.auth.currentSession;

      if (session == null) {
        return SyncStatusResult(
          status: 'not_authenticated',
          message: 'User not signed in',
          lastSyncTime: null,
          error: null,
        );
      }

      // Test database connection by trying to fetch orders
      final ordersResponse = await _supabase
          .from('orders')
          .select('updated_at')
          .eq('owner', session.user.id)
          // Favor delivery_date to align with idx_orders_delivery_date
          .order('delivery_date', ascending: false)
          .limit(1)
          .timeout(const Duration(seconds: 3));

      DateTime? lastSyncTime;
      if (ordersResponse.isNotEmpty) {
        try {
          final updatedAt = ordersResponse.first['updated_at'] as String?;
          if (updatedAt != null) {
            lastSyncTime = DateTime.parse(updatedAt);
          }
        } catch (_) {}
      }

      // If no orders found, try to get last sync from app_settings
      if (lastSyncTime == null) {
        try {
          final settingsResponse = await _supabase
              .from('app_settings')
              .select('updated_at')
              .eq('owner', session.user.id)
              // favor updated_at desc is fine; INFO-only indexes
              .maybeSingle()
              .timeout(const Duration(seconds: 3));

          if (settingsResponse != null) {
            final updatedAt = settingsResponse['updated_at'] as String?;
            if (updatedAt != null) {
              lastSyncTime = DateTime.parse(updatedAt);
            }
          }
        } catch (_) {}
      }

      // Check if we have pending local orders
      int pendingCount = 0;
      int localOrdersCount = 0;
      bool localDbError = false;
      String? localDbErrorMsg;

      try {
        final pendingOrders = await _ordersDao.getPendingSyncOrders();
        pendingCount = pendingOrders.length;

        // Check if we have any local orders at all
        localOrdersCount = await _ordersDao.getTotalOrdersCount();
      } catch (e) {
        localDbError = true;
        localDbErrorMsg = e.toString();
      }

      if (localDbError) {
        return SyncStatusResult(
          status: 'error',
          message:
              'Local database unavailable: ${localDbErrorMsg ?? 'unknown error'}',
          lastSyncTime: lastSyncTime,
          error: localDbErrorMsg,
        );
      }

      if (localOrdersCount == 0) {
        return SyncStatusResult(
          status: 'connected',
          message: 'Connected to database (no local data)',
          lastSyncTime: lastSyncTime,
          error: null,
        );
      }

      if (pendingCount > 0) {
        return SyncStatusResult(
          status: 'pending',
          message: '$pendingCount orders pending sync',
          lastSyncTime: lastSyncTime,
          error: null,
        );
      }

      return SyncStatusResult(
        status: 'synced',
        message: 'All data synced ($localOrdersCount orders)',
        lastSyncTime: lastSyncTime,
        error: null,
      );
    } catch (e) {
      return SyncStatusResult(
        status: 'error',
        message: 'Connection failed: ${e.toString()}',
        lastSyncTime: null,
        error: e.toString(),
      );
    }
  }

  /// Check if specific order is synced
  Future<bool> isOrderSynced(String localOrderId) async {
    try {
      final session = _supabase.auth.currentSession;
      if (session == null) return false;

      // Prefer checking by remote id if available
      final local = await _ordersDao.getOrderById(localOrderId);
      if (local?.remoteId != null) {
        final response = await _supabase
            .from('orders')
            .select('id')
            .eq('id', local!.remoteId!)
            .eq('owner', session.user.id)
            .maybeSingle();
        return response != null;
      }

      // Fallback: only query by local_id when it is a UUID
      final uuidRe = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        caseSensitive: false,
      );
      if (!uuidRe.hasMatch(localOrderId)) return false;

      final response = await _supabase
          .from('orders')
          .select('id')
          .eq('local_id', localOrderId)
          .eq('owner', session.user.id)
          .maybeSingle();

      return response != null;
    } catch (e) {
      print('Order sync check error: $e');
      return false;
    }
  }

  /// Get count of synced orders from database
  Future<int> getSyncedOrdersCount() async {
    try {
      final session = _supabase.auth.currentSession;
      if (session == null) return 0;

      final response = await _supabase
          .from('orders')
          .select('id')
          .eq('owner', session.user.id);

      return response.length;
    } catch (e) {
      print('Synced orders count error: $e');
      return 0;
    }
  }

  /// Get count of local orders
  Future<int> getLocalOrdersCount() async {
    try {
      final orders = await _ordersDao.getAllOrders();
      return orders.length;
    } catch (e) {
      print('Local orders count error: $e');
      return 0;
    }
  }

  /// Check if database has any data
  Future<bool> hasDatabaseData() async {
    try {
      final session = _supabase.auth.currentSession;
      if (session == null) return false;

      // Check orders table
      final ordersResponse = await _supabase
          .from('orders')
          .select('id')
          .eq('owner', session.user.id)
          .limit(1);

      if (ordersResponse.isNotEmpty) return true;

      // Check garments table
      final garmentsResponse = await _supabase
          .from('garments')
          .select('id')
          .eq('owner', session.user.id)
          .limit(1);

      if (garmentsResponse.isNotEmpty) return true;

      // Check attachments table
      final attachmentsResponse = await _supabase
          .from('attachments')
          .select('id')
          .eq('owner', session.user.id)
          .limit(1);

      return attachmentsResponse.isNotEmpty;
    } catch (e) {
      print('Database data check error: $e');
      return false;
    }
  }

  /// Force refresh sync status
  Future<SyncStatusResult> refreshSyncStatus() async {
    return await checkSyncStatus();
  }
}

/// Result of sync status check
class SyncStatusResult {
  final String
  status; // 'synced', 'pending', 'error', 'not_authenticated', 'connected'
  final String message;
  final DateTime? lastSyncTime;
  final String? error;

  SyncStatusResult({
    required this.status,
    required this.message,
    this.lastSyncTime,
    this.error,
  });

  bool get isConnected =>
      status == 'connected' || status == 'synced' || status == 'pending';
  bool get isError => status == 'error';
  bool get isNotAuthenticated => status == 'not_authenticated';
  bool get hasData => lastSyncTime != null;
}
