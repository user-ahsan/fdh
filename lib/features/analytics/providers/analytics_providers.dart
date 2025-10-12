import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../shared/models/analytics_data.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/services/core/cache_service.dart';
import '../../../shared/services/core/performance_logger.dart';
import '../services/analytics_service.dart';

/// Provider for analytics service (cached, long-lived)
final analyticsServiceProvider = Provider<AnalyticsService>((ref) {
  final database = ref.watch(databaseProvider);
  return AnalyticsService(database);
});

/// State notifier for selected date range
class AnalyticsDateRangeNotifier extends StateNotifier<AnalyticsDateRange> {
  AnalyticsDateRangeNotifier() : super(AnalyticsDateRange.month);

  void setRange(AnalyticsDateRange range) {
    state = range;
  }
}

/// Provider for selected date range
final analyticsDateRangeProvider =
    StateNotifierProvider<AnalyticsDateRangeNotifier, AnalyticsDateRange>((
      ref,
    ) {
      return AnalyticsDateRangeNotifier();
    });

/// Custom date range provider
final customDateRangeProvider = StateProvider<DateTimeRange?>((ref) => null);

/// Cached analytics data provider (offline-first, optimized)
/// Uses in-memory cache with 5-minute expiration to reduce DB queries
final analyticsDataProvider = FutureProvider.autoDispose
    .family<AnalyticsData, String>((ref, cacheKey) async {
      PerformanceLogger.startTiming('Analytics.fetch');

      final service = ref.watch(analyticsServiceProvider);
      final dateRange = ref.watch(analyticsDateRangeProvider);
      final customRange = ref.watch(customDateRangeProvider);

      // Try to get from cache first (offline-first principle)
      final cache = CacheService.instance;
      final cached = cache.get<AnalyticsData>(cacheKey);

      if (cached != null) {
        PerformanceLogger.endTiming('Analytics.fetch', context: 'cache hit');
        return cached;
      }

      // Cache miss - fetch from database
      AnalyticsData data;
      if (dateRange == AnalyticsDateRange.custom && customRange != null) {
        data = await service.getAnalytics(
          range: dateRange,
          customStart: customRange.start,
          customEnd: customRange.end,
        );
      } else {
        data = await service.getAnalytics(range: dateRange);
      }

      // Cache for 5 minutes
      cache.set(cacheKey, data, expiration: const Duration(minutes: 5));

      PerformanceLogger.endTiming('Analytics.fetch', context: 'db fetch');
      return data;
    });

/// Convenience provider that generates cache key automatically
final currentAnalyticsDataProvider = FutureProvider.autoDispose<AnalyticsData>((
  ref,
) async {
  final dateRange = ref.watch(analyticsDateRangeProvider);
  final customRange = ref.watch(customDateRangeProvider);

  // Generate cache key based on date range
  String cacheKey = 'analytics_${dateRange.name}';
  if (dateRange == AnalyticsDateRange.custom && customRange != null) {
    cacheKey +=
        '_${customRange.start.millisecondsSinceEpoch}_${customRange.end.millisecondsSinceEpoch}';
  }

  return ref.watch(analyticsDataProvider(cacheKey).future);
});

/// Provider for monthly revenue (cached)
final monthlyRevenueProvider = FutureProvider.autoDispose<Map<int, double>>((
  ref,
) async {
  final service = ref.watch(analyticsServiceProvider);
  final currentYear = DateTime.now().year;

  final cache = CacheService.instance;
  final cacheKey = 'monthly_revenue_$currentYear';
  final cached = cache.get<Map<int, double>>(cacheKey);

  if (cached != null) {
    return cached;
  }

  final data = await service.getMonthlyRevenue(currentYear);
  cache.set(cacheKey, data, expiration: const Duration(minutes: 10));
  return data;
});

/// Provider for payment collection statistics (cached)
final paymentCollectionStatsProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final service = ref.watch(analyticsServiceProvider);

      final cache = CacheService.instance;
      const cacheKey = 'payment_collection_stats';
      final cached = cache.get<Map<String, dynamic>>(cacheKey);

      if (cached != null) {
        return cached;
      }

      final data = await service.getPaymentCollectionStats();
      cache.set(cacheKey, data, expiration: const Duration(minutes: 5));
      return data;
    });

/// Provider to refresh analytics data manually
/// Clears cache and forces fresh fetch
final analyticsRefreshProvider = Provider<void Function()>((ref) {
  return () {
    // Clear all analytics cache
    final cache = CacheService.instance;
    final dateRange = ref.read(analyticsDateRangeProvider);

    // Clear current analytics cache
    String cacheKey = 'analytics_${dateRange.name}';
    cache.clear(cacheKey);
    cache.clear('monthly_revenue_${DateTime.now().year}');
    cache.clear('payment_collection_stats');

    // Invalidate providers to trigger refetch
    ref.invalidate(currentAnalyticsDataProvider);
    ref.invalidate(monthlyRevenueProvider);
    ref.invalidate(paymentCollectionStatsProvider);
  };
});
