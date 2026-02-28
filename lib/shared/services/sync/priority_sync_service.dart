import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/sync/data/sync_service.dart';

enum SyncPriority { critical, high, normal, low }

class PrioritySyncService {

  PrioritySyncService(this._ordersDao, this._syncService);
  final OrdersDao _ordersDao;
  final SyncService _syncService;

  Future<void> syncByPriority({
    int maxOrders = 10,
    SyncPriority minPriority = SyncPriority.normal,
  }) async {
    final pendingOrders = await _ordersDao.getPendingSyncOrders();

    final prioritized = <SyncPriority, List<Order>>{
      SyncPriority.critical: [],
      SyncPriority.high: [],
      SyncPriority.normal: [],
      SyncPriority.low: [],
    };

    final now = DateTime.now();
    for (final order in pendingOrders) {
      final priority = _calculatePriority(order, now);
      prioritized[priority]!.add(order);
    }

    var synced = 0;
    for (final priority in SyncPriority.values) {
      if (synced >= maxOrders) break;
      if (priority.index < minPriority.index) continue;

      final orders = prioritized[priority]!;
      for (final order in orders) {
        if (synced >= maxOrders) break;

        try {
          await _syncService.retryOrderSync(order.id);
          synced++;
        } catch (e) {
          // Continue with next order
        }
      }
    }
  }

  SyncPriority _calculatePriority(Order order, DateTime now) {
    if (order.updatedAt.isAfter(now.subtract(const Duration(days: 1)))) {
      return SyncPriority.critical;
    }

    final daysUntilDelivery = order.deliveryDate.difference(now).inDays;
    if (daysUntilDelivery <= 7) {
      return SyncPriority.high;
    }

    if (daysUntilDelivery <= 30) {
      return SyncPriority.normal;
    }

    return SyncPriority.low;
  }

  Future<Map<SyncPriority, int>> getPendingCountsByPriority() async {
    final pendingOrders = await _ordersDao.getPendingSyncOrders();
    final counts = <SyncPriority, int>{
      SyncPriority.critical: 0,
      SyncPriority.high: 0,
      SyncPriority.normal: 0,
      SyncPriority.low: 0,
    };

    final now = DateTime.now();
    for (final order in pendingOrders) {
      final priority = _calculatePriority(order, now);
      counts[priority] = counts[priority]! + 1;
    }

    return counts;
  }
}
