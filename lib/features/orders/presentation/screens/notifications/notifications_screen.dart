import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/services/notifications/notification_providers.dart';
import '../../../../../shared/constants/ui_constants.dart';
import '../../widgets/notification_item_widget.dart';
import '../orders/order_detail_screen.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(notificationsStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all),
            onPressed: () async {
              final dao = ref.read(notificationLogsDaoProvider);
              final logs = await dao.getAllLogs();
              for (final log in logs) {
                if (!log.log.wasDelivered) {
                  await dao.markAsDelivered(log.log.id);
                }
              }
            },
            tooltip: 'Mark all as read',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(notificationsStreamProvider);
        },
        child: notificationsAsync.when(
          data: (notifications) {
            if (notifications.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.notifications_none,
                      size: 64,
                      color: Colors.grey[400],
                    ),
                    const SizedBox(height: UIConstants.spacingMd),
                    Text(
                      'No notifications yet',
                      style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                    ),
                    const SizedBox(height: UIConstants.spacingSm),
                    Text(
                      'Order reminders will appear here',
                      style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                    ),
                  ],
                ),
              );
            }

            return ListView.builder(
              itemCount: notifications.length,
              padding: const EdgeInsets.symmetric(
                vertical: UIConstants.spacingSm,
              ),
              itemBuilder: (context, index) {
                final notification = notifications[index];
                return NotificationItemWidget(
                  log: notification.log,
                  order: notification.order,
                  onTap: () async {
                    final dao = ref.read(notificationLogsDaoProvider);
                    await dao.markAsTapped(notification.log.id);

                    if (notification.order != null && context.mounted) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => OrderDetailScreen(
                            orderId: notification.order!.id,
                          ),
                        ),
                      );
                    }
                  },
                );
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 48, color: Colors.red[300]),
                const SizedBox(height: UIConstants.spacingMd),
                Text(
                  'Failed to load notifications',
                  style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                ),
                const SizedBox(height: UIConstants.spacingSm),
                TextButton.icon(
                  onPressed: () {
                    ref.invalidate(notificationsStreamProvider);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
