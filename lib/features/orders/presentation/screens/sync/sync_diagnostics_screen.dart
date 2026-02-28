import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../data/db/app_database.dart';

class SyncDiagnosticsScreen extends HookConsumerWidget {
  const SyncDiagnosticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = useState(false);
    final selectedTab = useState(0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync Diagnostics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: isLoading.value
                ? null
                : () => _performSync(context, ref, isLoading),
          ),
        ],
      ),
      body: Column(
        children: [
          // Tab bar
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.grey[300]!)),
            ),
            child: Row(
              children: [
                Expanded(child: _buildTabButton('Status', 0, selectedTab)),
                Expanded(child: _buildTabButton('Logs', 1, selectedTab)),
                Expanded(child: _buildTabButton('Failed', 2, selectedTab)),
              ],
            ),
          ),

          // Tab content
          Expanded(
            child: IndexedStack(
              index: selectedTab.value,
              children: [
                _buildStatusTab(context, ref, isLoading),
                _LogsTabWidget(),
                _FailedTabWidget(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(
    String title,
    int index,
    ValueNotifier<int> selectedTab,
  ) {
    final isSelected = selectedTab.value == index;
    return InkWell(
      onTap: () => selectedTab.value = index,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          border: isSelected
              ? const Border(bottom: BorderSide(color: Colors.blue, width: 2))
              : null,
        ),
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isSelected ? Colors.blue : Colors.grey[600],
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusTab(
    BuildContext context,
    WidgetRef ref,
    ValueNotifier<bool> isLoading,
  ) {
    final syncStatus = ref.watch(syncStatusProvider);
    final lastSyncTime = ref.watch(lastSyncTimeProvider);
    final pendingSyncCount = ref.watch(pendingSyncCountProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sync Status Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _buildSyncStatusIcon(syncStatus),
                      const SizedBox(width: 12),
                      Text(
                        'Database Sync Status',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _getSyncStatusText(syncStatus),
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  if (lastSyncTime != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Last database sync: ${_formatDateTime(lastSyncTime)}',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Statistics Cards
          Row(
            children: [
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.pending,
                          size: 32,
                          color: Colors.orange,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Pending Sync',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        pendingSyncCount.when(
                          data: (count) => Text(
                            count.toString(),
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  color: Colors.orange,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          loading: () => const CircularProgressIndicator(),
                          error: (_, __) => const Text('Error'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.cloud_done,
                          size: 32,
                          color: Colors.green,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Synced',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        ref
                            .watch(syncedCountProvider)
                            .when(
                              data: (count) => Text(
                                count.toString(),
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium
                                    ?.copyWith(
                                      color: Colors.green,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              loading: () => const CircularProgressIndicator(),
                              error: (_, __) => const Text('Error'),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Actions
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Actions',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isLoading.value
                              ? null
                              : () => _performSync(context, ref, isLoading),
                          icon: const Icon(Icons.cloud_sync),
                          label: const Text('Sync to Database'),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _clearSyncLogs(context, ref),
                          icon: const Icon(Icons.clear_all),
                          label: const Text('Clear Logs'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncStatusIcon(String status) {
    switch (status) {
      case 'syncing':
        return const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case 'synced':
        return const Icon(Icons.cloud_done, color: Colors.green, size: 24);
      case 'failed':
        return const Icon(Icons.cloud_off, color: Colors.red, size: 24);
      case 'connected':
        return const Icon(Icons.cloud_done, color: Colors.green, size: 24);
      case 'not_authenticated':
        return const Icon(Icons.cloud_off, color: Colors.orange, size: 24);
      case 'error':
        return const Icon(Icons.cloud_off, color: Colors.red, size: 24);
      default:
        return const Icon(Icons.cloud_sync, color: Colors.orange, size: 24);
    }
  }

  static Widget _buildLogStatusIcon(String status) {
    if (status.contains('error') ||
        status.contains('failed') ||
        status.contains('exception')) {
      return const Icon(Icons.error, color: Colors.red);
    } else if (status.contains('success') ||
        status.contains('complete') ||
        status.contains('synced')) {
      return const Icon(Icons.check_circle, color: Colors.green);
    } else if (status.contains('pending') ||
        status.contains('start') ||
        status.contains('queue')) {
      return const Icon(Icons.pending, color: Colors.orange);
    } else if (status.contains('upload') || status.contains('attachment')) {
      return const Icon(Icons.cloud_upload, color: Colors.blue);
    } else {
      return const Icon(Icons.sync, color: Colors.blue);
    }
  }

  static String _getSyncStatusText(String status) {
    switch (status) {
      case 'syncing':
        return 'Database sync in progress...';
      case 'synced':
        return 'All data synchronized with cloud database';
      case 'failed':
        return 'Database sync failed - check logs for details';
      case 'connected':
        return 'Connected to cloud database';
      case 'not_authenticated':
        return 'Not authenticated - sync unavailable';
      case 'error':
        return 'Database connection error';
      default:
        return 'Database sync pending';
    }
  }

  static String _formatDateTime(DateTime dateTime) {
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${localTime.day}/${localTime.month}/${localTime.year} ${localTime.hour}:${localTime.minute.toString().padLeft(2, '0')}';
  }

  static String _getLogMessage(String status, String message) {
    if (status.contains('error') ||
        status.contains('failed') ||
        status.contains('exception')) {
      return 'Error: $message';
    } else {
      return 'Message: $message';
    }
  }

  static TextStyle _getLogMessageStyle(String status) {
    if (status.contains('error') ||
        status.contains('failed') ||
        status.contains('exception')) {
      return const TextStyle(color: Colors.red);
    } else if (status.contains('success') ||
        status.contains('complete') ||
        status.contains('synced')) {
      return const TextStyle(color: Colors.green);
    } else {
      return const TextStyle(color: Colors.blue);
    }
  }

  Future<void> _performSync(
    BuildContext context,
    WidgetRef ref,
    ValueNotifier<bool> isLoading,
  ) async {
    isLoading.value = true;
    try {
      ref.read(syncStatusProvider.notifier).state = 'syncing';
      final ok = await ref
          .read(syncServiceProvider)
          .syncPendingOrdersWithResult();

      ref.read(syncStatusProvider.notifier).state = ok ? 'synced' : 'failed';
      if (ok) {
        ref.read(lastSyncTimeProvider.notifier).state = DateTime.now();
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Database sync completed successfully'
                  : 'Database sync failed — see logs',
            ),
          ),
        );
      }
    } catch (e) {
      ref.read(syncStatusProvider.notifier).state = 'failed';

      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Database sync failed: $e')));
      }
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _clearSyncLogs(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Sync Logs'),
        content: const Text(
          'Are you sure you want to clear all sync logs? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      try {
        await ref.read(ordersDaoProvider).clearSyncLogs();

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Sync logs cleared successfully')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Failed to clear logs: $e')));
        }
      }
    }
  }
}

class _LogsTabWidget extends HookConsumerWidget {
  const _LogsTabWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Memoize the future so we only fetch once per mount/refresh
    final logsFuture = useMemoized(
      () => ref.read(ordersDaoProvider).getSyncLogs(),
    );
    final snapshot = useFuture(logsFuture);

    if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                Text('Error loading logs: ${snapshot.error}'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    // Refresh
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        final logs = snapshot.data ?? [];

        if (logs.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.history, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text('No sync logs found'),
              ],
            ),
          );
        }

        return ListView.builder(
          itemCount: logs.length,
          itemBuilder: (context, index) {
            final log = logs[index];
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: ListTile(
                leading: SyncDiagnosticsScreen._buildLogStatusIcon(log.status),
                title: Text(log.status.toUpperCase()),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Order: ${log.orderId}'),
                    Text('Time: ${SyncDiagnosticsScreen._formatDateTime(log.createdAt)}'),
                    if (log.errorMessage != null)
                      Text(
                        SyncDiagnosticsScreen._getLogMessage(log.status, log.errorMessage!),
                        style: SyncDiagnosticsScreen._getLogMessageStyle(log.status),
                      ),
                  ],
                ),
                trailing: Text(
                  '${log.attemptCount} retries',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            );
          },
        );
  }
}

class _FailedTabWidget extends HookConsumerWidget {
  const _FailedTabWidget();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Memoize to prevent infinite re-renders or queries
    final failedLogsFuture = useMemoized(
      () => ref.read(ordersDaoProvider).getFailedSyncLogs(),
    );
    final snapshot = useFuture(failedLogsFuture);

    if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                Text('Error loading failed syncs: ${snapshot.error}'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    // Refresh
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        final failedLogs = snapshot.data ?? [];

        if (failedLogs.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.check_circle, size: 64, color: Colors.green),
                SizedBox(height: 16),
                Text('No failed syncs'),
                SizedBox(height: 8),
                Text('All syncs are working properly'),
              ],
            ),
          );
        }

        return ListView.builder(
          itemCount: failedLogs.length,
          itemBuilder: (context, index) {
            final log = failedLogs[index];
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: ListTile(
                leading: const Icon(Icons.error, color: Colors.red),
                title: Text('Failed Sync - ${log.orderId}'),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Time: ${SyncDiagnosticsScreen._formatDateTime(log.createdAt)}'),
                    Text(
                      'Error: ${log.errorMessage ?? 'Unknown error'}',
                      style: const TextStyle(color: Colors.red),
                    ),
                    Text('Retries: ${log.attemptCount}'),
                  ],
                ),
                trailing: ElevatedButton(
                  onPressed: () => _retrySync(context, ref, log),
                  child: const Text('Retry'),
                ),
              ),
            );
          },
        );
  }

  Future<void> _retrySync(
    BuildContext context,
    WidgetRef ref,
    SyncLog log,
  ) async {
    try {
      await ref.read(syncServiceProvider).retryOrderSync(log.orderId);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Retry initiated successfully')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Retry failed: $e')));
      }
    }
  }
}
