import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../shared/models/analytics_data.dart';
import '../../../../shared/constants/ui_constants.dart';
import '../../../../shared/services/core/performance_logger.dart';
import '../../providers/analytics_providers.dart';

class AnalyticsDashboardScreen extends HookConsumerWidget {
  const AnalyticsDashboardScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    PerformanceLogger.startTiming('AnalyticsDashboard.build');

    // Watch with memo to prevent unnecessary rebuilds
    final analyticsAsync = ref.watch(currentAnalyticsDataProvider);
    final selectedRange = ref.watch(analyticsDateRangeProvider);

    // Memoize currency format (constant, no need to recreate)
    final currencyFormat = useMemoized(
      () => NumberFormat.currency(symbol: 'PKR ', decimalDigits: 0),
      [],
    );

    // Debounce state for showing loading indicator
    final isRefreshing = useState(false);

    useEffect(() {
      PerformanceLogger.endTiming('AnalyticsDashboard.build');
      return null;
    }, []);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics Dashboard'),
        actions: [
          // Date range selector with smooth animation
          PopupMenuButton<AnalyticsDateRange>(
            icon: const Icon(Icons.calendar_today),
            tooltip: 'Select Date Range',
            onSelected: (range) {
              // Debounce UI update
              isRefreshing.value = true;
              ref.read(analyticsDateRangeProvider.notifier).setRange(range);

              // Reset refreshing state after short delay
              Future.delayed(const Duration(milliseconds: 100), () {
                if (context.mounted) {
                  isRefreshing.value = false;
                }
              });
            },
            itemBuilder: (context) => AnalyticsDateRange.values
                .where((r) => r != AnalyticsDateRange.custom)
                .map(
                  (range) => PopupMenuItem(
                    value: range,
                    child: Row(
                      children: [
                        if (range == selectedRange)
                          const Icon(Icons.check, size: 18)
                        else
                          const SizedBox(width: 18),
                        const SizedBox(width: 8),
                        Text(range.label),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          // Refresh button
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Data',
            onPressed: () {
              ref.read(analyticsRefreshProvider)();
            },
          ),
          // Export button
          analyticsAsync.when(
            data: (analytics) => IconButton(
              icon: const Icon(Icons.share),
              tooltip: 'Export Report',
              onPressed: () => _exportReport(context, ref, analytics),
            ),
            loading: () => const SizedBox(),
            error: (_, __) => const SizedBox(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          isRefreshing.value = true;
          ref.read(analyticsRefreshProvider)();
          // Wait for refresh to complete with proper timing
          await Future.delayed(const Duration(milliseconds: 300));
          if (context.mounted) {
            isRefreshing.value = false;
          }
        },
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          switchInCurve: Curves.easeInOut,
          switchOutCurve: Curves.easeInOut,
          child: analyticsAsync.when(
            data: (analytics) => _buildDashboard(
              context,
              analytics,
              currencyFormat,
              selectedRange,
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stack) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 64,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Error loading analytics',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      error.toString(),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () => ref.read(analyticsRefreshProvider)(),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboard(
    BuildContext context,
    AnalyticsData analytics,
    NumberFormat currencyFormat,
    AnalyticsDateRange selectedRange,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(UIConstants.spacing),
      physics: const BouncingScrollPhysics(), // Smooth scrolling
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Date range indicator (lightweight, no RepaintBoundary needed)
          _buildDateRangeIndicator(context, selectedRange),
          const SizedBox(height: UIConstants.spacing),

          // Financial summary cards (wrapped to prevent unnecessary repaints)
          RepaintBoundary(
            child: _buildFinancialSummary(context, analytics, currencyFormat),
          ),
          const SizedBox(height: UIConstants.spacing),

          // Order statistics cards (wrapped)
          RepaintBoundary(child: _buildOrderStatistics(context, analytics)),
          const SizedBox(height: UIConstants.spacing),

          // Revenue trend chart (heavy, needs isolation)
          if (analytics.dailyRevenueTrend.isNotEmpty)
            RepaintBoundary(
              child: _buildRevenueChart(context, analytics, currencyFormat),
            ),
          if (analytics.dailyRevenueTrend.isNotEmpty)
            const SizedBox(height: UIConstants.spacing),

          // Payment collection rate (chart, needs isolation)
          RepaintBoundary(child: _buildCollectionRateCard(context, analytics)),
          const SizedBox(height: UIConstants.spacing),

          // Top customers (list, can be heavy)
          if (analytics.topCustomers.isNotEmpty)
            RepaintBoundary(
              child: _buildTopCustomers(context, analytics, currencyFormat),
            ),
          if (analytics.topCustomers.isNotEmpty)
            const SizedBox(height: UIConstants.spacing),

          // Order status breakdown (list, wrapped)
          if (analytics.ordersByStatus.isNotEmpty)
            RepaintBoundary(
              child: _buildOrderStatusBreakdown(context, analytics),
            ),
        ],
      ),
    );
  }

  Widget _buildDateRangeIndicator(
    BuildContext context,
    AnalyticsDateRange range,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(
              Icons.date_range,
              color: Theme.of(context).colorScheme.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              'Showing: ${range.label}',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinancialSummary(
    BuildContext context,
    AnalyticsData analytics,
    NumberFormat currencyFormat,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Financial Overview',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: UIConstants.spacingSm),
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Total Revenue',
                value: currencyFormat.format(analytics.totalRevenue),
                icon: Icons.attach_money,
                color: Colors.blue,
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Total Paid',
                value: currencyFormat.format(analytics.totalPaid),
                icon: Icons.payment,
                color: Colors.green,
              ),
            ),
          ],
        ),
        const SizedBox(height: UIConstants.spacingSm),
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Remaining',
                value: currencyFormat.format(analytics.totalRemaining),
                icon: Icons.pending_actions,
                color: Colors.orange,
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Avg Order',
                value: currencyFormat.format(analytics.averageOrderValue),
                icon: Icons.analytics,
                color: Colors.purple,
              ),
            ),
          ],
        ),
        const SizedBox(height: UIConstants.spacingSm),
        // Period-based revenue
        Row(
          children: [
            Expanded(
              child: _buildSmallMetricCard(
                context,
                title: 'Today',
                value: currencyFormat.format(analytics.todayRevenue),
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildSmallMetricCard(
                context,
                title: 'This Week',
                value: currencyFormat.format(analytics.weekRevenue),
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildSmallMetricCard(
                context,
                title: 'This Month',
                value: currencyFormat.format(analytics.monthRevenue),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOrderStatistics(BuildContext context, AnalyticsData analytics) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Order Statistics',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: UIConstants.spacingSm),
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Total Orders',
                value: analytics.totalOrders.toString(),
                icon: Icons.shopping_bag,
                color: Colors.indigo,
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Active',
                value: analytics.activeOrders.toString(),
                icon: Icons.pending,
                color: Colors.amber,
              ),
            ),
          ],
        ),
        const SizedBox(height: UIConstants.spacingSm),
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Completed',
                value: analytics.completedOrders.toString(),
                icon: Icons.check_circle,
                color: Colors.teal,
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Overdue',
                value: analytics.overdueOrders.toString(),
                icon: Icons.warning,
                color: Colors.red,
              ),
            ),
          ],
        ),
        const SizedBox(height: UIConstants.spacingSm),
        // Completion rate
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.trending_up,
                  color: Theme.of(context).colorScheme.primary,
                  size: 32,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Completion Rate',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: analytics.completionRate / 100,
                        backgroundColor: Colors.grey[300],
                        minHeight: 8,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  '${analytics.completionRate.toStringAsFixed(1)}%',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 24),
                const Spacer(),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmallMetricCard(
    BuildContext context, {
    required String title,
    required String value,
  }) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRevenueChart(
    BuildContext context,
    AnalyticsData analytics,
    NumberFormat currencyFormat,
  ) {
    // Memoize max revenue calculation (expensive)
    final maxRevenue = analytics.dailyRevenueTrend
        .map((d) => d.revenue)
        .reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Revenue Trend (Last 30 Days)',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: UIConstants.spacingSm),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: 250,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 1,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(color: Colors.grey[300]!, strokeWidth: 1);
                    },
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        interval: 5,
                        getTitlesWidget: (value, meta) {
                          if (value.toInt() >= 0 &&
                              value.toInt() <
                                  analytics.dailyRevenueTrend.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                analytics
                                    .dailyRevenueTrend[value.toInt()]
                                    .dateLabel,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            );
                          }
                          return const Text('');
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 50,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            currencyFormat.format(value).replaceAll('PKR ', ''),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  minX: 0,
                  maxX: (analytics.dailyRevenueTrend.length - 1).toDouble(),
                  minY: 0,
                  maxY: maxRevenue * 1.2,
                  lineBarsData: [
                    // Revenue line
                    LineChartBarData(
                      spots: analytics.dailyRevenueTrend
                          .asMap()
                          .entries
                          .map((e) => FlSpot(e.key.toDouble(), e.value.revenue))
                          .toList(),
                      isCurved: true,
                      color: Colors.blue,
                      barWidth: 3,
                      isStrokeCapRound: true,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: Colors.blue.withOpacity(0.1),
                      ),
                    ),
                    // Paid line
                    LineChartBarData(
                      spots: analytics.dailyRevenueTrend
                          .asMap()
                          .entries
                          .map((e) => FlSpot(e.key.toDouble(), e.value.paid))
                          .toList(),
                      isCurved: true,
                      color: Colors.green,
                      barWidth: 3,
                      isStrokeCapRound: true,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: Colors.green.withOpacity(0.1),
                      ),
                    ),
                  ],
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipItems: (touchedSpots) {
                        return touchedSpots.map((spot) {
                          final date = analytics
                              .dailyRevenueTrend[spot.x.toInt()]
                              .dateLabel;
                          final isRevenue = spot.barIndex == 0;
                          return LineTooltipItem(
                            '${isRevenue ? "Revenue" : "Paid"}\n$date\n${currencyFormat.format(spot.y)}',
                            TextStyle(
                              color: isRevenue ? Colors.blue : Colors.green,
                              fontWeight: FontWeight.bold,
                            ),
                          );
                        }).toList();
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Legend
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildLegendItem(context, 'Revenue', Colors.blue),
            const SizedBox(width: 24),
            _buildLegendItem(context, 'Paid', Colors.green),
          ],
        ),
      ],
    );
  }

  Widget _buildLegendItem(BuildContext context, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _buildCollectionRateCard(
    BuildContext context,
    AnalyticsData analytics,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Payment Collection',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: UIConstants.spacingSm),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Collection Rate',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${analytics.collectionRate.toStringAsFixed(1)}%',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 100,
                      width: 100,
                      child: PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: 30,
                          sections: [
                            PieChartSectionData(
                              color: Colors.green,
                              value: analytics.totalPaid,
                              title: '',
                              radius: 20,
                            ),
                            PieChartSectionData(
                              color: Colors.orange,
                              value: analytics.totalRemaining,
                              title: '',
                              radius: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildPaymentStat(
                      context,
                      'Fully Paid',
                      analytics.fullyPaidOrders.toString(),
                      Colors.green,
                    ),
                    _buildPaymentStat(
                      context,
                      'Partial',
                      analytics.partiallyPaidOrders.toString(),
                      Colors.orange,
                    ),
                    _buildPaymentStat(
                      context,
                      'Unpaid',
                      analytics.unpaidOrders.toString(),
                      Colors.red,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentStat(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    return Column(
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
        ),
      ],
    );
  }

  Widget _buildTopCustomers(
    BuildContext context,
    AnalyticsData analytics,
    NumberFormat currencyFormat,
  ) {
    if (analytics.topCustomers.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Top Customers',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: UIConstants.spacingSm),
        Card(
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: analytics.topCustomers.take(5).length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final customer = analytics.topCustomers[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primary.withOpacity(0.2),
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  customer.customerName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${customer.orderCount} orders • ${customer.phone}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      currencyFormat.format(customer.totalRevenue),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    if (customer.outstandingBalance > 0)
                      Text(
                        'Pending: ${currencyFormat.format(customer.outstandingBalance)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.orange[700],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildOrderStatusBreakdown(
    BuildContext context,
    AnalyticsData analytics,
  ) {
    if (analytics.ordersByStatus.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Orders by Status',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: UIConstants.spacingSm),
        Card(
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: analytics.ordersByStatus.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final status = analytics.ordersByStatus[index];
              final percentage = (status.count / analytics.totalOrders) * 100;
              return ListTile(
                leading: Icon(
                  _getStatusIcon(status.status),
                  color: _getStatusColor(status.status),
                ),
                title: Text(
                  _getStatusLabel(status.status),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: LinearProgressIndicator(
                  value: percentage / 100,
                  backgroundColor: Colors.grey[200],
                  color: _getStatusColor(status.status),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${status.count} orders',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      '${percentage.toStringAsFixed(1)}%',
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return Icons.check_circle;
      case 'active':
        return Icons.pending;
      case 'cancelled':
        return Icons.cancel;
      default:
        return Icons.circle;
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
        return Colors.green;
      case 'active':
        return Colors.blue;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getStatusLabel(String status) {
    return status[0].toUpperCase() + status.substring(1);
  }

  Future<void> _exportReport(
    BuildContext context,
    WidgetRef ref,
    AnalyticsData analytics,
  ) async {
    try {
      // Show loading
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Generating report...'),
          duration: Duration(seconds: 1),
        ),
      );

      final service = ref.read(analyticsServiceProvider);
      final csvData = await service.exportAnalyticsAsCSV(analytics);

      // Share the CSV
      await Share.share(
        csvData,
        subject:
            'DulhaHouse Analytics Report - ${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to export report: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
