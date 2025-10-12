import 'package:drift/drift.dart';
import '../../../shared/models/analytics_data.dart';
import '../../../shared/services/core/performance_logger.dart';
import '../../orders/data/db/app_database.dart';
import '../../orders/data/db/drift_tables.dart';

part 'analytics_dao.g.dart';

@DriftAccessor(tables: [Orders])
class AnalyticsDao extends DatabaseAccessor<AppDatabase>
    with _$AnalyticsDaoMixin {
  AnalyticsDao(super.db);

  /// Get comprehensive analytics data for a date range
  Future<AnalyticsData> getAnalytics({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    PerformanceLogger.startTiming('getAnalytics');

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startOfWeek = today.subtract(Duration(days: today.weekday - 1));
    final startOfMonth = DateTime(now.year, now.month, 1);

    // Get all non-deleted orders
    final allOrders = await (select(
      orders,
    )..where((o) => o.deleted.equals(false))).get();

    // Filter by date range if provided
    final filteredOrders = (startDate != null && endDate != null)
        ? allOrders.where((o) {
            return o.createdAt.isAfter(
                  startDate.subtract(const Duration(seconds: 1)),
                ) &&
                o.createdAt.isBefore(endDate.add(const Duration(days: 1)));
          }).toList()
        : allOrders;

    // Calculate financial metrics
    final totalRevenue = filteredOrders.fold<double>(
      0,
      (sum, order) => sum + order.total,
    );
    final totalPaid = filteredOrders.fold<double>(
      0,
      (sum, order) => sum + order.paid,
    );
    final totalRemaining = totalRevenue - totalPaid;

    // Today's revenue
    final todayOrders = allOrders.where((o) {
      final orderDate = DateTime(
        o.createdAt.year,
        o.createdAt.month,
        o.createdAt.day,
      );
      return orderDate.isAtSameMomentAs(today);
    });
    final todayRevenue = todayOrders.fold<double>(
      0,
      (sum, order) => sum + order.total,
    );

    // Week revenue
    final weekOrders = allOrders.where((o) {
      return o.createdAt.isAfter(
        startOfWeek.subtract(const Duration(seconds: 1)),
      );
    });
    final weekRevenue = weekOrders.fold<double>(
      0,
      (sum, order) => sum + order.total,
    );

    // Month revenue
    final monthOrders = allOrders.where((o) {
      return o.createdAt.isAfter(
        startOfMonth.subtract(const Duration(seconds: 1)),
      );
    });
    final monthRevenue = monthOrders.fold<double>(
      0,
      (sum, order) => sum + order.total,
    );

    // Order statistics
    final activeOrders = filteredOrders
        .where((o) => o.status != 'completed')
        .length;
    final completedOrders = filteredOrders
        .where((o) => o.status == 'completed')
        .length;
    final overdueOrders = allOrders.where((o) {
      return o.status != 'completed' && o.deliveryDate.isBefore(now);
    }).length;

    // Payment statistics
    final fullyPaidOrders = filteredOrders
        .where((o) => o.remaining <= 0)
        .length;
    final unpaidOrders = filteredOrders.where((o) => o.paid <= 0).length;
    final partiallyPaidOrders = filteredOrders
        .where((o) => o.paid > 0 && o.remaining > 0)
        .length;

    // Daily revenue trend (last 30 days)
    final dailyRevenueTrend = await _getDailyRevenueTrend(allOrders, 30);

    // Orders by status
    final ordersByStatus = _getOrdersByStatus(filteredOrders);

    // Top customers
    final topCustomers = _getTopCustomers(filteredOrders, limit: 10);

    // Average metrics
    final averageOrderValue = filteredOrders.isEmpty
        ? 0.0
        : totalRevenue / filteredOrders.length;
    final averagePaymentReceived = filteredOrders.isEmpty
        ? 0.0
        : totalPaid / filteredOrders.length;

    PerformanceLogger.endTiming('getAnalytics');

    return AnalyticsData(
      totalRevenue: totalRevenue,
      totalPaid: totalPaid,
      totalRemaining: totalRemaining,
      todayRevenue: todayRevenue,
      weekRevenue: weekRevenue,
      monthRevenue: monthRevenue,
      totalOrders: filteredOrders.length,
      activeOrders: activeOrders,
      completedOrders: completedOrders,
      todayOrders: todayOrders.length,
      weekOrders: weekOrders.length,
      monthOrders: monthOrders.length,
      overdueOrders: overdueOrders,
      fullyPaidOrders: fullyPaidOrders,
      partiallyPaidOrders: partiallyPaidOrders,
      unpaidOrders: unpaidOrders,
      dailyRevenueTrend: dailyRevenueTrend,
      ordersByStatus: ordersByStatus,
      topCustomers: topCustomers,
      averageOrderValue: averageOrderValue,
      averagePaymentReceived: averagePaymentReceived,
    );
  }

  /// Get daily revenue trend for the last N days
  Future<List<DailyRevenue>> _getDailyRevenueTrend(
    List<Order> orders,
    int days,
  ) async {
    final now = DateTime.now();
    final trendData = <DailyRevenue>[];

    for (int i = days - 1; i >= 0; i--) {
      final date = now.subtract(Duration(days: i));
      final dayStart = DateTime(date.year, date.month, date.day);
      final dayEnd = dayStart.add(const Duration(days: 1));

      final dayOrders = orders.where((o) {
        return o.createdAt.isAfter(
              dayStart.subtract(const Duration(seconds: 1)),
            ) &&
            o.createdAt.isBefore(dayEnd);
      }).toList();

      final revenue = dayOrders.fold<double>(
        0,
        (sum, order) => sum + order.total,
      );
      final paid = dayOrders.fold<double>(0, (sum, order) => sum + order.paid);

      trendData.add(
        DailyRevenue(
          date: dayStart,
          revenue: revenue,
          paid: paid,
          orderCount: dayOrders.length,
        ),
      );
    }

    return trendData;
  }

  /// Get order counts and values by status
  List<OrderStatusCount> _getOrdersByStatus(List<Order> orders) {
    final statusMap = <String, List<Order>>{};

    for (final order in orders) {
      statusMap.putIfAbsent(order.status, () => []).add(order);
    }

    return statusMap.entries.map((entry) {
      final totalValue = entry.value.fold<double>(
        0,
        (sum, order) => sum + order.total,
      );
      return OrderStatusCount(
        status: entry.key,
        count: entry.value.length,
        totalValue: totalValue,
      );
    }).toList()..sort((a, b) => b.count.compareTo(a.count));
  }

  /// Get top customers by order count and revenue
  List<CustomerOrderCount> _getTopCustomers(
    List<Order> orders, {
    int limit = 10,
  }) {
    final customerMap = <String, List<Order>>{};

    for (final order in orders) {
      final key = '${order.customerName}|${order.phone}';
      customerMap.putIfAbsent(key, () => []).add(order);
    }

    final customerStats = customerMap.entries.map((entry) {
      final parts = entry.key.split('|');
      final customerName = parts[0];
      final phone = parts.length > 1 ? parts[1] : '';

      final totalRevenue = entry.value.fold<double>(
        0,
        (sum, order) => sum + order.total,
      );
      final totalPaid = entry.value.fold<double>(
        0,
        (sum, order) => sum + order.paid,
      );

      return CustomerOrderCount(
        customerName: customerName,
        phone: phone,
        orderCount: entry.value.length,
        totalRevenue: totalRevenue,
        totalPaid: totalPaid,
      );
    }).toList()..sort((a, b) => b.totalRevenue.compareTo(a.totalRevenue));

    return customerStats.take(limit).toList();
  }

  /// Get monthly revenue for a specific year
  Future<Map<int, double>> getMonthlyRevenue(int year) async {
    final orders =
        await (select(this.orders)
              ..where((o) => o.deleted.equals(false))
              ..where((o) => o.createdAt.year.equals(year)))
            .get();

    final monthlyRevenue = <int, double>{};
    for (int month = 1; month <= 12; month++) {
      monthlyRevenue[month] = 0;
    }

    for (final order in orders) {
      final month = order.createdAt.month;
      monthlyRevenue[month] = (monthlyRevenue[month] ?? 0) + order.total;
    }

    return monthlyRevenue;
  }

  /// Get payment collection statistics
  Future<Map<String, dynamic>> getPaymentCollectionStats() async {
    final orders = await (select(
      this.orders,
    )..where((o) => o.deleted.equals(false))).get();

    final totalOrders = orders.length;
    final fullyPaid = orders.where((o) => o.remaining <= 0).length;
    final partiallyPaid = orders
        .where((o) => o.paid > 0 && o.remaining > 0)
        .length;
    final unpaid = orders.where((o) => o.paid <= 0).length;

    final totalRevenue = orders.fold<double>(
      0,
      (sum, order) => sum + order.total,
    );
    final totalCollected = orders.fold<double>(
      0,
      (sum, order) => sum + order.paid,
    );
    final totalPending = totalRevenue - totalCollected;

    return {
      'totalOrders': totalOrders,
      'fullyPaid': fullyPaid,
      'partiallyPaid': partiallyPaid,
      'unpaid': unpaid,
      'totalRevenue': totalRevenue,
      'totalCollected': totalCollected,
      'totalPending': totalPending,
      'collectionRate': totalRevenue > 0
          ? (totalCollected / totalRevenue) * 100
          : 0,
    };
  }
}
