import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../shared/providers/providers.dart';

final pendingOrdersProvider = FutureProvider.autoDispose((ref) async {
  final ordersDao = ref.read(ordersDaoProvider);
  return await ordersDao.getPendingSyncOrders();
});

class OfflineQueueScreen extends ConsumerStatefulWidget {
  const OfflineQueueScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<OfflineQueueScreen> createState() => _OfflineQueueScreenState();
}

class _OfflineQueueScreenState extends ConsumerState<OfflineQueueScreen> {
  @override
  Widget build(BuildContext context) {
    final pendingOrdersAsync = ref.watch(pendingOrdersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync Queue'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.refresh(pendingOrdersProvider),
          ),
        ],
      ),
      body: pendingOrdersAsync.when(
        data: (orders) {
          if (orders.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle, size: 64, color: Colors.green),
                  SizedBox(height: 16),
                  Text('All orders synced!'),
                ],
              ),
            );
          }

          return ListView.builder(
            itemCount: orders.length,
            itemBuilder: (context, index) {
              final order = orders[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: ListTile(
                  leading: _buildSyncStatusIcon(order.syncStatus),
                  title: Text(order.orderNumber),
                  subtitle: Text('${order.customerName}\n${order.syncStatus}'),
                  isThreeLine: true,
                  trailing: order.syncStatus == 'failed'
                      ? IconButton(
                          icon: const Icon(Icons.refresh),
                          onPressed: () => _retrySync(order.id),
                        )
                      : null,
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('Error: $error')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _syncAll,
        icon: const Icon(Icons.sync),
        label: const Text('Sync All'),
      ),
    );
  }

  Widget _buildSyncStatusIcon(String status) {
    switch (status) {
      case 'synced':
        return const Icon(Icons.check_circle, color: Colors.green);
      case 'syncing':
        return const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case 'failed':
        return const Icon(Icons.error, color: Colors.red);
      default:
        return const Icon(Icons.schedule, color: Colors.orange);
    }
  }

  Future<void> _retrySync(String orderId) async {
    final syncService = ref.read(syncServiceProvider);
    try {
      await syncService.retryOrderSync(orderId);
      final _ = ref.refresh(pendingOrdersProvider);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Sync initiated')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Sync failed: $e')));
      }
    }
  }

  Future<void> _syncAll() async {
    final syncService = ref.read(syncServiceProvider);
    try {
      await syncService.syncPendingOrders();
      final _ = ref.refresh(pendingOrdersProvider);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Sync completed')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Sync failed: $e')));
      }
    }
  }
}
