import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../models/network_operation.dart';
import '../models/network_quality.dart';
import '../providers/network_operations_provider.dart';

class NetworkOperationsStatusWidget extends ConsumerWidget {
  final VoidCallback? onTap;

  const NetworkOperationsStatusWidget({Key? key, this.onTap}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statisticsAsync = ref.watch(networkOperationsStatisticsProvider);
    final qualityAsync = ref.watch(networkQualityProvider);

    return statisticsAsync.when(
      data: (stats) {
        final color = _getStatusColor(stats);
        final icon = _getStatusIcon(stats);
        final count = stats.pending + stats.inProgress;

        return Stack(
          children: [
            IconButton(
              icon: Icon(icon, color: color),
              onPressed:
                  onTap ??
                  () {
                    _showOperationsPanel(context, ref);
                  },
              tooltip: _getTooltip(stats, qualityAsync),
            ),
            if (count > 0)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 16,
                    minHeight: 16,
                  ),
                  child: Text(
                    count > 99 ? '99+' : count.toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        );
      },
      loading: () => IconButton(
        icon: const Icon(Icons.cloud_sync, color: Colors.orange),
        onPressed: null,
        tooltip: 'Checking sync status...',
      ),
      error: (_, __) => IconButton(
        icon: const Icon(Icons.cloud_off, color: Colors.red),
        onPressed: onTap,
        tooltip: 'Sync error',
      ),
    );
  }

  Color _getStatusColor(NetworkOperationStatistics stats) {
    if (stats.failed > 0) return Colors.red;
    if (stats.paused > 0) return Colors.orange;
    if (stats.inProgress > 0) return Colors.blue;
    if (stats.pending > 0) return Colors.amber;
    return Colors.green;
  }

  IconData _getStatusIcon(NetworkOperationStatistics stats) {
    if (stats.failed > 0) return Icons.cloud_off;
    if (stats.paused > 0) return Icons.pause_circle;
    if (stats.inProgress > 0) return Icons.cloud_sync;
    if (stats.pending > 0) return Icons.cloud_queue;
    return Icons.cloud_done;
  }

  String _getTooltip(
    NetworkOperationStatistics stats,
    AsyncValue<NetworkQuality> quality,
  ) {
    final parts = <String>[];

    if (stats.inProgress > 0) {
      parts.add('${stats.inProgress} syncing');
    }
    if (stats.queued > 0) {
      parts.add('${stats.queued} queued');
    }
    if (stats.paused > 0) {
      parts.add('${stats.paused} paused');
    }
    if (stats.failed > 0) {
      parts.add('${stats.failed} failed');
    }

    if (parts.isEmpty) {
      parts.add('All synced');
    }

    quality.whenData((q) {
      parts.add('Network: ${q.displayName}');
    });

    return parts.join(' • ');
  }

  void _showOperationsPanel(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => const NetworkOperationsPanel(),
    );
  }
}

class NetworkOperationsPanel extends ConsumerWidget {
  const NetworkOperationsPanel({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statisticsAsync = ref.watch(networkOperationsStatisticsProvider);
    final activeAsync = ref.watch(activeOperationsProvider);
    final pendingAsync = ref.watch(pendingOperationsProvider);
    final failedAsync = ref.watch(failedOperationsProvider);
    final qualityAsync = ref.watch(networkQualityProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Text(
                      'Network Operations',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    qualityAsync.when(
                      data: (quality) => Chip(
                        avatar: Icon(
                          _getQualityIcon(quality),
                          size: 16,
                          color: _getQualityColor(quality),
                        ),
                        label: Text(quality.displayName),
                        backgroundColor: _getQualityColor(
                          quality,
                        ).withOpacity(0.1),
                      ),
                      loading: () => const SizedBox.shrink(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              statisticsAsync.when(
                data: (stats) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _StatChip(
                        label: 'Active',
                        count: stats.inProgress,
                        color: Colors.blue,
                      ),
                      _StatChip(
                        label: 'Pending',
                        count: stats.pending,
                        color: Colors.amber,
                      ),
                      _StatChip(
                        label: 'Failed',
                        count: stats.failed,
                        color: Colors.red,
                      ),
                    ],
                  ),
                ),
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  children: [
                    activeAsync.when(
                      data: (operations) {
                        if (operations.isEmpty) return const SizedBox.shrink();
                        return _OperationSection(
                          title: 'Active Operations',
                          operations: operations,
                          showProgress: true,
                        );
                      },
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                    pendingAsync.when(
                      data: (operations) {
                        if (operations.isEmpty) return const SizedBox.shrink();
                        return _OperationSection(
                          title: 'Pending Operations',
                          operations: operations,
                          showProgress: false,
                        );
                      },
                      loading: () => const SizedBox.shrink(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                    failedAsync.when(
                      data: (operations) {
                        if (operations.isEmpty) return const SizedBox.shrink();
                        return _OperationSection(
                          title: 'Failed Operations',
                          operations: operations,
                          showProgress: false,
                          showRetry: true,
                        );
                      },
                      loading: () => const SizedBox.shrink(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              _buildActions(context, ref),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActions(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          TextButton.icon(
            onPressed: () async {
              final retry = ref.read(retryFailedOperationsProvider);
              await retry();
            },
            icon: const Icon(Icons.refresh),
            label: const Text('Retry Failed'),
          ),
          TextButton.icon(
            onPressed: () async {
              final clear = ref.read(clearFailedOperationsProvider);
              await clear();
            },
            icon: const Icon(Icons.clear_all),
            label: const Text('Clear Failed'),
          ),
        ],
      ),
    );
  }

  IconData _getQualityIcon(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
      case NetworkQuality.good:
        return Icons.signal_cellular_alt;
      case NetworkQuality.fair:
        return Icons.signal_cellular_alt_2_bar;
      case NetworkQuality.poor:
        return Icons.signal_cellular_alt_1_bar;
      case NetworkQuality.offline:
        return Icons.signal_cellular_off;
    }
  }

  Color _getQualityColor(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
      case NetworkQuality.good:
        return Colors.green;
      case NetworkQuality.fair:
        return Colors.orange;
      case NetworkQuality.poor:
        return Colors.red;
      case NetworkQuality.offline:
        return Colors.grey;
    }
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _StatChip({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
      ],
    );
  }
}

class _OperationSection extends ConsumerWidget {
  final String title;
  final List<NetworkOperation> operations;
  final bool showProgress;
  final bool showRetry;

  const _OperationSection({
    required this.title,
    required this.operations,
    this.showProgress = false,
    this.showRetry = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
        ...operations.map(
          (op) => _OperationTile(
            operation: op,
            showProgress: showProgress,
            showRetry: showRetry,
          ),
        ),
      ],
    );
  }
}

class _OperationTile extends ConsumerWidget {
  final NetworkOperation operation;
  final bool showProgress;
  final bool showRetry;

  const _OperationTile({
    required this.operation,
    this.showProgress = false,
    this.showRetry = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: Icon(
        _getOperationIcon(operation.operationType),
        color: _getStatusColor(operation.status),
      ),
      title: Text(_getOperationTitle(operation.operationType)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_getStatusText(operation)),
          if (showProgress && operation.hasProgress)
            LinearProgressIndicator(
              value: (operation.progressPercentage ?? 0) / 100,
            ),
          if (operation.errorMessage != null)
            Text(
              operation.errorMessage!,
              style: const TextStyle(color: Colors.red, fontSize: 12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      trailing: showRetry
          ? IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () async {
                final retry = ref.read(retryFailedOperationsProvider);
                await retry();
              },
            )
          : null,
    );
  }

  IconData _getOperationIcon(NetworkOperationType type) {
    switch (type) {
      case NetworkOperationType.orderSync:
        return Icons.sync;
      case NetworkOperationType.attachmentUpload:
        return Icons.cloud_upload;
      case NetworkOperationType.batchSync:
        return Icons.sync_alt;
    }
  }

  Color _getStatusColor(NetworkOperationStatus status) {
    switch (status) {
      case NetworkOperationStatus.queued:
        return Colors.amber;
      case NetworkOperationStatus.inProgress:
        return Colors.blue;
      case NetworkOperationStatus.paused:
        return Colors.orange;
      case NetworkOperationStatus.completed:
        return Colors.green;
      case NetworkOperationStatus.failed:
        return Colors.red;
    }
  }

  String _getOperationTitle(NetworkOperationType type) {
    switch (type) {
      case NetworkOperationType.orderSync:
        return 'Order Sync';
      case NetworkOperationType.attachmentUpload:
        return 'Attachment Upload';
      case NetworkOperationType.batchSync:
        return 'Batch Sync';
    }
  }

  String _getStatusText(NetworkOperation operation) {
    if (operation.hasProgress) {
      return '${operation.progressPercentage?.toStringAsFixed(0)}% complete';
    }
    return operation.status.value;
  }
}
