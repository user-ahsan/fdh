import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../shared/constants/ui_constants.dart';
import '../../../../shared/constants/app_theme.dart';
import '../../../../shared/models/analytics_data.dart';
import '../../../../shared/services/core/performance_logger.dart';
import '../../providers/analytics_providers.dart';

class AnalyticsDashboardScreen extends HookConsumerWidget {
  const AnalyticsDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    PerformanceLogger.startTiming('AnalyticsDashboard.build');

    // Watch with memo to prevent unnecessary rebuilds
    final analyticsAsync = ref.watch(currentAnalyticsDataProvider);
    final selectedRange = ref.watch(analyticsDateRangeProvider);

    // Memoize currency format (constant, no need to recreate)
    final currencyFormat = useMemoized(
      () => NumberFormat.currency(symbol: 'Rs ', decimalDigits: 0),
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
                      color: FdhColors.error,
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
  ) => SingleChildScrollView(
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

  Widget _buildDateRangeIndicator(
    BuildContext context,
    AnalyticsDateRange range,
  ) => Card(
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

  Widget _buildFinancialSummary(
    BuildContext context,
    AnalyticsData analytics,
    NumberFormat currencyFormat,
  ) => Column(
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
                title: 'Total',
                value: currencyFormat.format(analytics.totalRevenue),
                icon: Icons.attach_money,
                color: FdhColors.primary,
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Total Advance',
                value: currencyFormat.format(analytics.totalPaid),
                icon: Icons.payment,
                color: FdhColors.success,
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
                title: 'Total Balance',
                value: currencyFormat.format(analytics.totalRemaining),
                icon: Icons.pending_actions,
                color: FdhColors.warning,
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Avg Order',
                value: currencyFormat.format(analytics.averageOrderValue),
                icon: Icons.analytics,
                color: FdhColors.chartShades[1],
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

  Widget _buildOrderStatistics(BuildContext context, AnalyticsData analytics) => Column(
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
                color: FdhColors.chartShades[2],
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Active',
                value: analytics.activeOrders.toString(),
                icon: Icons.pending,
                color: FdhColors.chartShades[3],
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
                color: FdhColors.chartShades[1],
              ),
            ),
            const SizedBox(width: UIConstants.spacingSm),
            Expanded(
              child: _buildMetricCard(
                context,
                title: 'Overdue',
                value: analytics.overdueOrders.toString(),
                icon: Icons.warning,
                color: FdhColors.error,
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
                        backgroundColor: FdhColors.innerContainer,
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

  Widget _buildMetricCard(
    BuildContext context, {
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) => Card(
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
              ).textTheme.bodyMedium?.copyWith(color: FdhColors.muted),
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

  Widget _buildSmallMetricCard(
    BuildContext context, {
    required String title,
    required String value,
  }) => Card(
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
              ).textTheme.bodySmall?.copyWith(color: FdhColors.muted),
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

  Widget _buildCollectionRateCard(
    BuildContext context,
    AnalyticsData analytics,
  ) => Column(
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
                                  color: FdhColors.success,
                                ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 100,
                      width: 100,
                      child: _PieChartWidget(
                        totalPaid: analytics.totalPaid,
                        totalRemaining: analytics.totalRemaining,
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
                      FdhColors.success,
                    ),
                    _buildPaymentStat(
                      context,
                      'Partial',
                      analytics.partiallyPaidOrders.toString(),
                      FdhColors.warning,
                    ),
                    _buildPaymentStat(
                      context,
                      'Unpaid',
                      analytics.unpaidOrders.toString(),
                      FdhColors.error,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );

  Widget _buildPaymentStat(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) => Column(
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
          ).textTheme.bodySmall?.copyWith(color: FdhColors.muted),
        ),
      ],
    );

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
                          fontSize: 13,
                          color: FdhColors.warning,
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
                  backgroundColor: FdhColors.innerContainer,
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
                      style: TextStyle(fontSize: 13, color: FdhColors.muted),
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
        return FdhColors.success;
      case 'active':
        return FdhColors.primary;
      case 'cancelled':
        return FdhColors.error;
      default:
        return FdhColors.muted;
    }
  }

  String _getStatusLabel(String status) => status[0].toUpperCase() + status.substring(1);

  Future<void> _exportReport(
    BuildContext context,
    WidgetRef ref,
    AnalyticsData analytics,
  ) async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Generating report...'),
          duration: Duration(seconds: 1),
        ),
      );

      final service = ref.read(analyticsServiceProvider);
      final csvData = await service.exportAnalyticsAsCSV(analytics);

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
            backgroundColor: FdhColors.error,
          ),
        );
      }
    }
  }
}

class _PieChartWidget extends HookWidget {

  const _PieChartWidget({
    required this.totalPaid,
    required this.totalRemaining,
  });
  final double totalPaid;
  final double totalRemaining;

  @override
  Widget build(BuildContext context) {
    final chartData = useMemoized(
      () => PieChartData(
        sectionsSpace: 2,
        centerSpaceRadius: 30,
        sections: [
          PieChartSectionData(
            color: FdhColors.success,
            value: totalPaid,
            title: '',
            radius: 20,
          ),
          PieChartSectionData(
            color: FdhColors.warning,
            value: totalRemaining,
            title: '',
            radius: 20,
          ),
        ],
      ),
      [totalPaid, totalRemaining],
    );

    return PieChart(
      chartData,
      swapAnimationDuration: const Duration(milliseconds: 150),
    );
  }
}
