/// Analytics data models for financial and order statistics
library;

/// Represents comprehensive analytics data for the dashboard
class AnalyticsData {
  // Financial metrics
  final double totalRevenue;
  final double totalPaid;
  final double totalRemaining;
  final double todayRevenue;
  final double weekRevenue;
  final double monthRevenue;

  // Order statistics
  final int totalOrders;
  final int activeOrders;
  final int completedOrders;
  final int todayOrders;
  final int weekOrders;
  final int monthOrders;
  final int overdueOrders;

  // Payment statistics
  final int fullyPaidOrders;
  final int partiallyPaidOrders;
  final int unpaidOrders;

  // Trend data
  final List<DailyRevenue> dailyRevenueTrend;
  final List<OrderStatusCount> ordersByStatus;
  final List<CustomerOrderCount> topCustomers;

  // Average metrics
  final double averageOrderValue;
  final double averagePaymentReceived;

  const AnalyticsData({
    required this.totalRevenue,
    required this.totalPaid,
    required this.totalRemaining,
    required this.todayRevenue,
    required this.weekRevenue,
    required this.monthRevenue,
    required this.totalOrders,
    required this.activeOrders,
    required this.completedOrders,
    required this.todayOrders,
    required this.weekOrders,
    required this.monthOrders,
    required this.overdueOrders,
    required this.fullyPaidOrders,
    required this.partiallyPaidOrders,
    required this.unpaidOrders,
    required this.dailyRevenueTrend,
    required this.ordersByStatus,
    required this.topCustomers,
    required this.averageOrderValue,
    required this.averagePaymentReceived,
  });

  factory AnalyticsData.empty() {
    return const AnalyticsData(
      totalRevenue: 0,
      totalPaid: 0,
      totalRemaining: 0,
      todayRevenue: 0,
      weekRevenue: 0,
      monthRevenue: 0,
      totalOrders: 0,
      activeOrders: 0,
      completedOrders: 0,
      todayOrders: 0,
      weekOrders: 0,
      monthOrders: 0,
      overdueOrders: 0,
      fullyPaidOrders: 0,
      partiallyPaidOrders: 0,
      unpaidOrders: 0,
      dailyRevenueTrend: [],
      ordersByStatus: [],
      topCustomers: [],
      averageOrderValue: 0,
      averagePaymentReceived: 0,
    );
  }

  /// Calculate collection rate (percentage of revenue collected)
  double get collectionRate {
    if (totalRevenue == 0) return 0;
    return (totalPaid / totalRevenue) * 100;
  }

  /// Calculate pending collection rate
  double get pendingRate {
    if (totalRevenue == 0) return 0;
    return (totalRemaining / totalRevenue) * 100;
  }

  /// Calculate order completion rate
  double get completionRate {
    if (totalOrders == 0) return 0;
    return (completedOrders / totalOrders) * 100;
  }
}

/// Daily revenue data for trend charts
class DailyRevenue {
  final DateTime date;
  final double revenue;
  final double paid;
  final int orderCount;

  const DailyRevenue({
    required this.date,
    required this.revenue,
    required this.paid,
    required this.orderCount,
  });

  String get dateLabel {
    return '${date.day}/${date.month}';
  }
}

/// Order count by status
class OrderStatusCount {
  final String status;
  final int count;
  final double totalValue;

  const OrderStatusCount({
    required this.status,
    required this.count,
    required this.totalValue,
  });
}

/// Customer order statistics
class CustomerOrderCount {
  final String customerName;
  final String phone;
  final int orderCount;
  final double totalRevenue;
  final double totalPaid;

  const CustomerOrderCount({
    required this.customerName,
    required this.phone,
    required this.orderCount,
    required this.totalRevenue,
    required this.totalPaid,
  });

  double get outstandingBalance => totalRevenue - totalPaid;
}

/// Date range filter for analytics
enum AnalyticsDateRange {
  today,
  week,
  month,
  threeMonths,
  sixMonths,
  year,
  all,
  custom;

  String get label {
    switch (this) {
      case AnalyticsDateRange.today:
        return 'Today';
      case AnalyticsDateRange.week:
        return 'This Week';
      case AnalyticsDateRange.month:
        return 'This Month';
      case AnalyticsDateRange.threeMonths:
        return '3 Months';
      case AnalyticsDateRange.sixMonths:
        return '6 Months';
      case AnalyticsDateRange.year:
        return 'This Year';
      case AnalyticsDateRange.all:
        return 'All Time';
      case AnalyticsDateRange.custom:
        return 'Custom Range';
    }
  }

  /// Get date range from current date
  DateTimeRange getRange(
    DateTime now, {
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    switch (this) {
      case AnalyticsDateRange.today:
        final today = DateTime(now.year, now.month, now.day);
        return DateTimeRange(start: today, end: now);
      case AnalyticsDateRange.week:
        final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
        final weekStart = DateTime(
          startOfWeek.year,
          startOfWeek.month,
          startOfWeek.day,
        );
        return DateTimeRange(start: weekStart, end: now);
      case AnalyticsDateRange.month:
        final monthStart = DateTime(now.year, now.month, 1);
        return DateTimeRange(start: monthStart, end: now);
      case AnalyticsDateRange.threeMonths:
        final threeMonthsAgo = DateTime(now.year, now.month - 3, now.day);
        return DateTimeRange(start: threeMonthsAgo, end: now);
      case AnalyticsDateRange.sixMonths:
        final sixMonthsAgo = DateTime(now.year, now.month - 6, now.day);
        return DateTimeRange(start: sixMonthsAgo, end: now);
      case AnalyticsDateRange.year:
        final yearStart = DateTime(now.year, 1, 1);
        return DateTimeRange(start: yearStart, end: now);
      case AnalyticsDateRange.all:
        final allTimeStart = DateTime(2020, 1, 1);
        return DateTimeRange(start: allTimeStart, end: now);
      case AnalyticsDateRange.custom:
        if (customStart != null && customEnd != null) {
          return DateTimeRange(start: customStart, end: customEnd);
        }
        return DateTimeRange(start: now, end: now);
    }
  }
}

/// Date time range for custom filters
class DateTimeRange {
  final DateTime start;
  final DateTime end;

  const DateTimeRange({required this.start, required this.end});

  bool contains(DateTime date) {
    return date.isAfter(start.subtract(const Duration(seconds: 1))) &&
        date.isBefore(end.add(const Duration(days: 1)));
  }
}
