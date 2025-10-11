import '../core/connectivity_service.dart';
import '../../models/network_quality.dart';
import '../../../features/sync/data/sync_service.dart';
import '../../../features/orders/data/db/orders_dao.dart';

class AdaptiveSyncService {
  final SyncService _syncService;
  final OrdersDao _ordersDao;

  AdaptiveSyncService(this._syncService, this._ordersDao);

  Future<void> syncWithNetworkAwareness() async {
    final quality = await ConnectivityService.detectNetworkQuality(
      useCache: false,
    );

    switch (quality) {
      case NetworkQuality.excellent:
        await _syncAllData();
        break;
      case NetworkQuality.good:
      case NetworkQuality.fair:
        await _syncPriorityData();
        break;
      case NetworkQuality.poor:
        await _syncCriticalOnly();
        break;
      case NetworkQuality.offline:
        return;
    }
  }

  Future<void> _syncAllData() async {
    await _syncService.syncPendingOrders();
  }

  Future<void> _syncPriorityData() async {
    final pendingOrders = await _ordersDao.getPendingSyncOrders();
    for (final order in pendingOrders) {
      final attachments = await _ordersDao.getAttachmentsForOrder(order.id);
      final hasLargeAttachments = attachments.any(
        (a) => a.fileSize > 1024 * 1024,
      );

      if (!hasLargeAttachments) {
        await _syncService.retryOrderSync(order.id);
      }
    }
  }

  Future<void> _syncCriticalOnly() async {
    final pendingOrders = await _ordersDao.getPendingSyncOrders();
    final criticalOrders = pendingOrders.take(5).toList();

    for (final order in criticalOrders) {
      await _syncService.retryOrderSync(order.id);
    }
  }

  Duration getTimeoutForQuality(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
        return const Duration(seconds: 5);
      case NetworkQuality.good:
      case NetworkQuality.fair:
        return const Duration(seconds: 10);
      case NetworkQuality.poor:
        return const Duration(seconds: 20);
      case NetworkQuality.offline:
        return const Duration(seconds: 30);
    }
  }
}
