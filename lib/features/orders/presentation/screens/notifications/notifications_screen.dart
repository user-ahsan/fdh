import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/services/notifications/notification_providers.dart';
import '../../../../../shared/models/order.dart' as models;
import '../../../../../shared/constants/ui_constants.dart';
import '../../widgets/notification_item_widget.dart';
import '../orders/order_detail_screen.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({Key? key}) : super(key: key);

  Future<void> _enableNotificationsForAllActiveOrders(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Enabling notifications for active orders...'),
            ],
          ),
        ),
      );

      // Get orders without notifications enabled
      final ordersDao = ref.read(ordersDaoProvider);
      final ordersWithoutNotifications = await ordersDao
          .getActiveOrdersWithoutNotifications();

      if (ordersWithoutNotifications.isEmpty) {
        Navigator.of(context).pop(); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'All active orders already have notifications enabled',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      // Enable notifications for these orders
      final orderIds = ordersWithoutNotifications
          .map((order) => order.id)
          .toList();
      await ordersDao.enableNotificationsForOrders(orderIds);

      // Schedule notifications for these orders
      final notificationService = ref.read(reminderNotificationServiceProvider);
      final orderIdToNotificationId = <String, int>{};

      for (final order in ordersWithoutNotifications) {
        // Convert database Order to model Order for the notification service
        final modelOrder = models.Order(
          id: order.id,
          orderNumber: order.orderNumber,
          customerName: order.customerName,
          phone: order.phone,
          address: order.address,
          orderReceivedAt: order.orderReceivedAt,
          deliveryDate: order.deliveryDate,
          status: order.status,
          notes: order.notes,
          measurements: order.measurements,
          total: order.total,
          paid: order.paid,
          remaining: order.remaining,
          garments: const [], // Garments are not needed for notifications
          attachments: const [],
          createdAt: order.createdAt,
          updatedAt: order.updatedAt,
          syncStatus: order.syncStatus,
          remoteId: order.remoteId,
          deleted: order.deleted,
          reminderEnabled: order.reminderEnabled,
          reminderDaysBeforeDelivery: order.reminderDaysBeforeDelivery,
          reminderTime: order.reminderTime,
          notificationId: order.notificationId,
        );
        final notificationId = await notificationService.scheduleOrderReminder(
          modelOrder,
        );
        if (notificationId != null) {
          orderIdToNotificationId[order.id] = notificationId;
        }
      }

      // Update notification IDs in database
      if (orderIdToNotificationId.isNotEmpty) {
        await ordersDao.updateNotificationIds(orderIdToNotificationId);
      }

      Navigator.of(context).pop(); // Close loading dialog

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Successfully enabled notifications for ${ordersWithoutNotifications.length} active orders',
          ),
          backgroundColor: Colors.green,
        ),
      );

      // Refresh the notifications stream to show any new notifications
      ref.invalidate(notificationsStreamProvider);
    } catch (e) {
      Navigator.of(context).pop(); // Close loading dialog
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to enable notifications: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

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
          IconButton(
            icon: const Icon(Icons.notifications_active),
            onPressed: () =>
                _enableNotificationsForAllActiveOrders(context, ref),
            tooltip: 'Enable notifications for all active orders',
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
