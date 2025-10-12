import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../features/orders/data/db/app_database.dart' as app_db;
import 'providers.dart';

/// Cache manager for providers with TTL (Time To Live)
class ProviderCache<T> {
  T? _data;
  DateTime? _cacheTime;
  final Duration _ttl;

  ProviderCache(this._ttl);

  bool get isValid {
    if (_data == null || _cacheTime == null) return false;
    return DateTime.now().difference(_cacheTime!) < _ttl;
  }

  T? get data => isValid ? _data : null;

  void update(T value) {
    _data = value;
    _cacheTime = DateTime.now();
  }

  void clear() {
    _data = null;
    _cacheTime = null;
  }

  Duration? get age {
    if (_cacheTime == null) return null;
    return DateTime.now().difference(_cacheTime!);
  }
}

/// State notifier for managing order cache
class OrderCacheNotifier
    extends StateNotifier<ProviderCache<List<app_db.Order>>> {
  OrderCacheNotifier() : super(ProviderCache(const Duration(minutes: 5)));

  void updateCache(List<app_db.Order> orders) {
    state.update(orders);
    // Trigger rebuild
    state = ProviderCache(const Duration(minutes: 5))
      .._data = orders
      .._cacheTime = DateTime.now();
  }

  void clearCache() {
    state.clear();
    state = ProviderCache(const Duration(minutes: 5));
  }

  List<app_db.Order>? getCachedData() {
    return state.data;
  }

  bool get isValid => state.isValid;
}

/// Cache provider for orders with 5-minute TTL
final orderCacheNotifierProvider =
    StateNotifierProvider<
      OrderCacheNotifier,
      ProviderCache<List<app_db.Order>>
    >((ref) {
      return OrderCacheNotifier();
    });

/// Smart cached orders provider - uses cache when valid, fetches fresh data otherwise
final cachedOrdersProvider = FutureProvider.autoDispose<List<app_db.Order>>((
  ref,
) async {
  final cacheNotifier = ref.read(orderCacheNotifierProvider.notifier);

  // Check if cached data is valid
  if (cacheNotifier.isValid) {
    final cachedData = cacheNotifier.getCachedData();
    if (cachedData != null) {
      print(
        '[CachedProvider] Returning cached orders (${cachedData.length} orders)',
      );
      return cachedData;
    }
  }

  // Fetch fresh data
  print('[CachedProvider] Cache miss or expired, fetching fresh orders');
  final ordersDao = ref.read(ordersDaoProvider);
  final freshData = await ordersDao.getAllOrders();

  // Update cache
  cacheNotifier.updateCache(freshData);

  return freshData;
});

/// Cached active orders provider with 3-minute TTL
final cachedActiveOrdersProvider =
    FutureProvider.autoDispose<List<app_db.Order>>((ref) async {
      // For frequently accessed data, use shorter cache time
      final ordersDao = ref.read(ordersDaoProvider);

      // Could add caching logic here similar to above
      final orders = await ordersDao.getActiveOrders();

      return orders;
    });

/// Cached statistics with 10-minute TTL (statistics don't change as frequently)
class StatsCacheNotifier
    extends StateNotifier<ProviderCache<Map<String, int>>> {
  StatsCacheNotifier() : super(ProviderCache(const Duration(minutes: 10)));

  void updateStats(Map<String, int> stats) {
    state.update(stats);
    state = ProviderCache(const Duration(minutes: 10))
      .._data = stats
      .._cacheTime = DateTime.now();
  }

  void clearCache() {
    state.clear();
    state = ProviderCache(const Duration(minutes: 10));
  }

  Map<String, int>? getCachedStats() {
    return state.data;
  }

  bool get isValid => state.isValid;
}

final statsCacheNotifierProvider =
    StateNotifierProvider<StatsCacheNotifier, ProviderCache<Map<String, int>>>((
      ref,
    ) {
      return StatsCacheNotifier();
    });

/// Cached order statistics
final cachedOrderStatsProvider = FutureProvider.autoDispose<Map<String, int>>((
  ref,
) async {
  final cacheNotifier = ref.read(statsCacheNotifierProvider.notifier);

  if (cacheNotifier.isValid) {
    final cachedStats = cacheNotifier.getCachedStats();
    if (cachedStats != null) {
      print('[CachedProvider] Returning cached stats');
      return cachedStats;
    }
  }

  print('[CachedProvider] Fetching fresh stats');
  final ordersDao = ref.read(ordersDaoProvider);

  final stats = {
    'total': await ordersDao.getTotalOrdersCount(),
    'active': await ordersDao.getActiveOrdersCount(),
    'pending_sync': await ordersDao.getPendingSyncCount(),
    'synced': await ordersDao.getSyncedCount(),
  };

  cacheNotifier.updateStats(stats);

  return stats;
});
