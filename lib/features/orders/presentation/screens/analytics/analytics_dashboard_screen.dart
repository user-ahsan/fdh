import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
// import 'package:charts_flutter/charts.dart' as charts;
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/constants/app_theme.dart';
import '../../../../../shared/services/orders/order_numbering_service.dart';

class AnalyticsDashboardScreen extends HookConsumerWidget {
  const AnalyticsDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedPeriod = useState('month');
    final selectedYear = useState(DateTime.now().year);

    final totalOrders = ref.watch(totalOrdersCountProvider);
    final activeOrders = ref.watch(activeOrdersCountProvider);
    final syncedOrders = ref.watch(syncedCountProvider);
    final pendingSync = ref.watch(pendingSyncCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics Dashboard'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value.startsWith('year_')) {
                selectedYear.value = int.parse(value.substring(5));
              } else {
                selectedPeriod.value = value;
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'week', child: Text('This Week')),
              const PopupMenuItem(value: 'month', child: Text('This Month')),
              const PopupMenuItem(value: 'year', child: Text('This Year')),
              const PopupMenuDivider(),
              ...List.generate(5, (index) {
                final year = DateTime.now().year - index;
                return PopupMenuItem(
                  value: 'year_$year',
                  child: Text('Year $year'),
                );
              }),
            ],
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Overview Cards
            _buildOverviewCards(
              totalOrders,
              activeOrders,
              syncedOrders,
              pendingSync,
            ),
            const SizedBox(height: 24),

            // Charts Section
            _buildChartsSection(
              context,
              ref,
              selectedPeriod.value,
              selectedYear.value,
            ),
            const SizedBox(height: 24),

            // Order Statistics
            _buildOrderStatistics(context, ref, selectedYear.value),
            const SizedBox(height: 24),

            // Performance Metrics
            _buildPerformanceMetrics(context, ref),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewCards(
    AsyncValue<int> totalOrders,
    AsyncValue<int> activeOrders,
    AsyncValue<int> syncedOrders,
    AsyncValue<int> pendingSync,
  ) => GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.5,
      children: [
        _buildStatCard(
          'Total Orders',
          totalOrders.when(
            data: (count) => count.toString(),
            loading: () => '...',
            error: (_, __) => 'Error',
          ),
          Icons.shopping_cart,
          FdhColors.primary,
        ),
        _buildStatCard(
          'Active Orders',
          activeOrders.when(
            data: (count) => count.toString(),
            loading: () => '...',
            error: (_, __) => 'Error',
          ),
          Icons.assignment,
          FdhColors.warning,
        ),
        _buildStatCard(
          'Synced Orders',
          syncedOrders.when(
            data: (count) => count.toString(),
            loading: () => '...',
            error: (_, __) => 'Error',
          ),
          Icons.cloud_done,
          FdhColors.success,
        ),
        _buildStatCard(
          'Pending Sync',
          pendingSync.when(
            data: (count) => count.toString(),
            loading: () => '...',
            error: (_, __) => 'Error',
          ),
          Icons.sync_problem,
          FdhColors.error,
        ),
      ],
    );

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) => Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 32, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: const TextStyle(fontSize: 15, color: FdhColors.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );

  Widget _buildChartsSection(
    BuildContext context,
    WidgetRef ref,
    String period,
    int year,
  ) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Order Trends',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: Center(
                child: Text(
                  'Chart visualization would go here\n(Charts package not available)',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: FdhColors.muted),
                ),
              ),
            ),
          ],
        ),
      ),
    );

  // Chart functionality would be implemented here when charts package is available

  Widget _buildOrderStatistics(BuildContext context, WidgetRef ref, int year) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Order Statistics',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            _OrderStatisticsWidget(year: year),
          ],
        ),
      ),
    );
}

  Widget _buildPerformanceMetrics(BuildContext context, WidgetRef ref) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Performance Metrics',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            _buildMetricItem(
              'Database Sync Status',
              ref
                  .watch(databaseSyncStatusProvider)
                  .when(
                    data: _getSyncStatusText,
                    loading: () => 'Checking...',
                    error: (_, __) => 'Error',
                  ),
              _getSyncStatusIcon(
                ref
                    .watch(databaseSyncStatusProvider)
                    .when(
                      data: (status) => status,
                      loading: () => 'loading',
                      error: (_, __) => 'error',
                    ),
              ),
            ),
            _buildMetricItem(
              'Last Sync',
              ref.watch(cloudLastSyncProvider) != null
                  ? '${ref.watch(cloudLastSyncProvider)!.day}/${ref.watch(cloudLastSyncProvider)!.month}/${ref.watch(cloudLastSyncProvider)!.year} ${ref.watch(cloudLastSyncProvider)!.hour}:${ref.watch(cloudLastSyncProvider)!.minute.toString().padLeft(2, '0')}'
                  : 'Never',
              Icons.access_time,
            ),
            _buildMetricItem(
              'Connection Quality',
              ref
                  .watch(connectionQualityProvider)
                  .when(
                    data: (quality) =>
                        quality.toString().split('.').last.toUpperCase(),
                    loading: () => 'Checking...',
                    error: (_, __) => 'Unknown',
                  ),
              Icons.signal_cellular_alt,
            ),
          ],
        ),
      ),
    );

  Widget _buildMetricItem(String label, String value, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 28, color: FdhColors.muted),
          const SizedBox(width: 12),
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );

  String _getSyncStatusText(String status) {
    switch (status) {
      case 'connected':
        return 'Connected';
      case 'not_authenticated':
        return 'Not Authenticated';
      case 'error':
        return 'Connection Error';
      default:
        return 'Unknown';
    }
  }

  IconData _getSyncStatusIcon(String status) {
    switch (status) {
      case 'connected':
        return Icons.cloud_done;
      case 'not_authenticated':
        return Icons.cloud_off;
      case 'error':
        return Icons.error;
      default:
        return Icons.help;
    }
  }


class _OrderStatisticsWidget extends HookConsumerWidget {

  const _OrderStatisticsWidget({required this.year});
  final int year;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsFuture = useMemoized(
      () => ref.read(orderNumberingServiceProvider).getOrderYearStats(year),
      [year],
    );
    final snapshot = useFuture(statsFuture);

    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }

    if (snapshot.hasError) {
      return Text('Error: ${snapshot.error}');
    }

                final stats =
                    snapshot.data ??
                    OrderYearStats(
                      year: year,
                      totalOrders: 0,
                      activeOrders: 0,
                      completedOrders: 0,
                      cancelledOrders: 0,
                      localOrders: 0,
                      serverOrders: 0,
                    );

                return Column(
                  children: [
                    _buildStatRow('Total Orders', stats.totalOrders.toString()),
                    _buildStatRow(
                      'Active Orders',
                      stats.activeOrders.toString(),
                    ),
                    _buildStatRow(
                      'Completed Orders',
                      stats.completedOrders.toString(),
                    ),
                    _buildStatRow(
                      'Cancelled Orders',
                      stats.cancelledOrders.toString(),
                    ),
                    const Divider(),
                    _buildStatRow(
                      'Completion Rate',
                      '${(stats.completionRate * 100).toStringAsFixed(1)}%',
                    ),
                    _buildStatRow(
                      'Cancellation Rate',
                      '${(stats.cancellationRate * 100).toStringAsFixed(1)}%',
                    ),
                    const Divider(),
                    _buildStatRow('Local Orders', stats.localOrders.toString()),
                    _buildStatRow(
                      'Server Orders',
                      stats.serverOrders.toString(),
                    ),
                  ],
                );
  }

  Widget _buildStatRow(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );

}

class TimeSeriesData {

  TimeSeriesData(this.time, this.value);
  final DateTime time;
  final int value;
}
