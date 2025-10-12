import '../../../shared/models/analytics_data.dart';
import '../../../shared/services/core/performance_logger.dart';
import '../../../shared/services/core/detailed_logger.dart';
import '../../orders/data/db/app_database.dart';
import '../data/analytics_dao.dart';

/// Service for analytics data processing and business logic
class AnalyticsService {
  final AnalyticsDao _analyticsDao;

  AnalyticsService(AppDatabase database)
    : _analyticsDao = AnalyticsDao(database);

  /// Get analytics data for a specific date range
  Future<AnalyticsData> getAnalytics({
    AnalyticsDateRange range = AnalyticsDateRange.all,
    DateTime? customStart,
    DateTime? customEnd,
  }) async {
    PerformanceLogger.startTiming('AnalyticsService.getAnalytics');

    DetailedLogger.info(
      'Fetching analytics data',
      metadata: {
        'range': range.label,
        'customStart': customStart?.toIso8601String(),
        'customEnd': customEnd?.toIso8601String(),
      },
    );

    try {
      final now = DateTime.now();
      final dateRange = range.getRange(
        now,
        customStart: customStart,
        customEnd: customEnd,
      );

      DateTime? startDate;
      DateTime? endDate;

      if (range != AnalyticsDateRange.all) {
        startDate = dateRange.start;
        endDate = dateRange.end;
      }

      final analytics = await _analyticsDao.getAnalytics(
        startDate: startDate,
        endDate: endDate,
      );

      PerformanceLogger.endTiming('AnalyticsService.getAnalytics');

      DetailedLogger.success(
        'Analytics data fetched successfully',
        metadata: {
          'totalOrders': analytics.totalOrders,
          'totalRevenue': analytics.totalRevenue,
          'totalPaid': analytics.totalPaid,
        },
      );

      return analytics;
    } catch (e) {
      PerformanceLogger.endTiming(
        'AnalyticsService.getAnalytics',
        context: 'failed',
      );

      DetailedLogger.error('Failed to fetch analytics data', exception: e);

      rethrow;
    }
  }

  /// Get monthly revenue breakdown for a specific year
  Future<Map<int, double>> getMonthlyRevenue(int year) async {
    PerformanceLogger.startTiming('AnalyticsService.getMonthlyRevenue');

    try {
      final monthlyRevenue = await _analyticsDao.getMonthlyRevenue(year);
      PerformanceLogger.endTiming('AnalyticsService.getMonthlyRevenue');
      return monthlyRevenue;
    } catch (e) {
      PerformanceLogger.endTiming(
        'AnalyticsService.getMonthlyRevenue',
        context: 'failed',
      );

      DetailedLogger.error(
        'Failed to fetch monthly revenue',
        exception: e,
        metadata: {'year': year},
      );

      rethrow;
    }
  }

  /// Get payment collection statistics
  Future<Map<String, dynamic>> getPaymentCollectionStats() async {
    PerformanceLogger.startTiming('AnalyticsService.getPaymentCollectionStats');

    try {
      final stats = await _analyticsDao.getPaymentCollectionStats();
      PerformanceLogger.endTiming('AnalyticsService.getPaymentCollectionStats');
      return stats;
    } catch (e) {
      PerformanceLogger.endTiming(
        'AnalyticsService.getPaymentCollectionStats',
        context: 'failed',
      );

      DetailedLogger.error(
        'Failed to fetch payment collection stats',
        exception: e,
      );

      rethrow;
    }
  }

  /// Export analytics data as CSV
  Future<String> exportAnalyticsAsCSV(AnalyticsData analytics) async {
    PerformanceLogger.startTiming('AnalyticsService.exportAnalyticsAsCSV');

    try {
      final buffer = StringBuffer();

      // Header
      buffer.writeln('DulhaHouse Analytics Report');
      buffer.writeln('Generated: ${DateTime.now().toIso8601String()}');
      buffer.writeln();

      // Financial Summary
      buffer.writeln('Financial Summary');
      buffer.writeln(
        'Total Revenue,${analytics.totalRevenue.toStringAsFixed(2)}',
      );
      buffer.writeln('Total Paid,${analytics.totalPaid.toStringAsFixed(2)}');
      buffer.writeln(
        'Total Remaining,${analytics.totalRemaining.toStringAsFixed(2)}',
      );
      buffer.writeln(
        'Collection Rate,${analytics.collectionRate.toStringAsFixed(2)}%',
      );
      buffer.writeln();

      // Order Summary
      buffer.writeln('Order Summary');
      buffer.writeln('Total Orders,${analytics.totalOrders}');
      buffer.writeln('Active Orders,${analytics.activeOrders}');
      buffer.writeln('Completed Orders,${analytics.completedOrders}');
      buffer.writeln('Overdue Orders,${analytics.overdueOrders}');
      buffer.writeln(
        'Completion Rate,${analytics.completionRate.toStringAsFixed(2)}%',
      );
      buffer.writeln();

      // Top Customers
      buffer.writeln('Top Customers');
      buffer.writeln(
        'Customer Name,Phone,Order Count,Total Revenue,Total Paid,Outstanding',
      );
      for (final customer in analytics.topCustomers) {
        buffer.writeln(
          '${customer.customerName},${customer.phone},${customer.orderCount},'
          '${customer.totalRevenue.toStringAsFixed(2)},${customer.totalPaid.toStringAsFixed(2)},'
          '${customer.outstandingBalance.toStringAsFixed(2)}',
        );
      }
      buffer.writeln();

      // Daily Revenue Trend
      buffer.writeln('Daily Revenue Trend (Last 30 Days)');
      buffer.writeln('Date,Revenue,Paid,Order Count');
      for (final daily in analytics.dailyRevenueTrend) {
        buffer.writeln(
          '${daily.dateLabel},${daily.revenue.toStringAsFixed(2)},'
          '${daily.paid.toStringAsFixed(2)},${daily.orderCount}',
        );
      }

      PerformanceLogger.endTiming('AnalyticsService.exportAnalyticsAsCSV');

      return buffer.toString();
    } catch (e) {
      PerformanceLogger.endTiming(
        'AnalyticsService.exportAnalyticsAsCSV',
        context: 'failed',
      );

      DetailedLogger.error('Failed to export analytics as CSV', exception: e);

      rethrow;
    }
  }
}
