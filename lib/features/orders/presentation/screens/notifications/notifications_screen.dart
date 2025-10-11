import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/services/notifications/notification_providers.dart';
import '../../../../../shared/models/order.dart' as models;
import '../../../../../shared/constants/ui_constants.dart';
import '../../widgets/notification_item_widget.dart';
import '../orders/order_detail_screen.dart';
import '../../../data/db/notification_logs_dao.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({Key? key}) : super(key: key);

  Future<void> _enableNotificationsForAllActiveOrders(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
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

      final ordersDao = ref.read(ordersDaoProvider);
      final ordersWithoutNotifications = await ordersDao
          .getActiveOrdersWithoutNotifications();

      if (ordersWithoutNotifications.isEmpty) {
        Navigator.of(context).pop();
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

      final orderIds = ordersWithoutNotifications
          .map((order) => order.id)
          .toList();
      await ordersDao.enableNotificationsForOrders(orderIds);

      final notificationService = ref.read(reminderNotificationServiceProvider);
      final orderIdToNotificationId = <String, int>{};

      for (final order in ordersWithoutNotifications) {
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
          garments: const [],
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

      if (orderIdToNotificationId.isNotEmpty) {
        await ordersDao.updateNotificationIds(orderIdToNotificationId);
      }

      Navigator.of(context).pop();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Successfully enabled notifications for ${ordersWithoutNotifications.length} active orders',
          ),
          backgroundColor: Colors.green,
        ),
      );

      ref.invalidate(notificationsStreamProvider);
    } catch (e) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to enable notifications: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _clearPastReminders(BuildContext context, WidgetRef ref) async {
    final dao = ref.read(notificationLogsDaoProvider);
    final notifications = await dao.getAllLogs();
    final now = DateTime.now().toUtc();

    final pastNotifications = notifications
        .where((n) => n.log.scheduledAt.isBefore(now))
        .toList();

    if (pastNotifications.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No past reminders to clear'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Past Reminders'),
        content: Text(
          'Clear ${pastNotifications.length} past reminder${pastNotifications.length == 1 ? '' : 's'}?',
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

    if (confirmed == true && context.mounted) {
      for (final notification in pastNotifications) {
        await dao.deleteLog(notification.log.id);
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cleared ${pastNotifications.length} past reminders'),
          backgroundColor: Colors.green,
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
                if (!log.log.wasDelivered || !log.log.wasTapped) {
                  await dao.markAsDelivered(log.log.id);
                  await dao.markAsTapped(log.log.id);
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

            final now = DateTime.now().toUtc();
            final pastReminders = notifications
                .where((n) => n.log.scheduledAt.isBefore(now))
                .toList();
            final scheduledReminders = notifications
                .where(
                  (n) =>
                      n.log.scheduledAt.isAfter(now) ||
                      n.log.scheduledAt.isAtSameMomentAs(now),
                )
                .toList();

            return ListView(
              padding: const EdgeInsets.symmetric(
                vertical: UIConstants.spacingSm,
              ),
              children: [
                _PastRemindersSection(
                  reminders: pastReminders,
                  onClearAll: () => _clearPastReminders(context, ref),
                ),
                if (pastReminders.isNotEmpty && scheduledReminders.isNotEmpty)
                  const Divider(height: 32, thickness: 1),
                _ScheduledRemindersSection(reminders: scheduledReminders),
              ],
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

class _PastRemindersSection extends ConsumerWidget {
  final List<NotificationLogWithOrder> reminders;
  final VoidCallback onClearAll;

  const _PastRemindersSection({
    required this.reminders,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: UIConstants.spacingMd,
            vertical: UIConstants.spacingSm,
          ),
          child: Row(
            children: [
              Icon(Icons.history, size: 20, color: Colors.grey[600]),
              const SizedBox(width: UIConstants.spacingSm),
              Text(
                'Past Reminders',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[700],
                ),
              ),
              if (reminders.isNotEmpty) ...[
                const Spacer(),
                TextButton.icon(
                  onPressed: onClearAll,
                  icon: const Icon(Icons.clear_all, size: 18),
                  label: const Text('Clear All'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (reminders.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: UIConstants.spacingMd,
              vertical: UIConstants.spacingLg,
            ),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 48,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: UIConstants.spacingSm),
                  Text(
                    'No past reminders',
                    style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                  ),
                ],
              ),
            ),
          )
        else
          ...reminders.map(
            (notification) =>
                _DismissibleNotificationItem(notification: notification),
          ),
      ],
    );
  }
}

class _ScheduledRemindersSection extends StatelessWidget {
  final List<NotificationLogWithOrder> reminders;

  const _ScheduledRemindersSection({required this.reminders});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: UIConstants.spacingMd,
            vertical: UIConstants.spacingSm,
          ),
          child: Row(
            children: [
              Icon(Icons.schedule, size: 20, color: Colors.grey[600]),
              const SizedBox(width: UIConstants.spacingSm),
              Text(
                'Scheduled Reminders',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[700],
                ),
              ),
            ],
          ),
        ),
        if (reminders.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: UIConstants.spacingMd,
              vertical: UIConstants.spacingLg,
            ),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.notifications_none,
                    size: 48,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: UIConstants.spacingSm),
                  Text(
                    'No scheduled reminders',
                    style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                  ),
                ],
              ),
            ),
          )
        else
          ...reminders.map(
            (notification) =>
                _ScheduledNotificationItem(notification: notification),
          ),
      ],
    );
  }
}

class _DismissibleNotificationItem extends ConsumerWidget {
  final NotificationLogWithOrder notification;

  const _DismissibleNotificationItem({required this.notification});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Dismissible(
      key: Key(notification.log.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: UIConstants.spacingMd),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (direction) async {
        final dao = ref.read(notificationLogsDaoProvider);
        await dao.deleteLog(notification.log.id);

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Reminder dismissed'),
            duration: Duration(seconds: 2),
          ),
        );
      },
      child: NotificationItemWidget(
        log: notification.log,
        order: notification.order,
        onTap: () async {
          final dao = ref.read(notificationLogsDaoProvider);
          await dao.markAsTapped(notification.log.id);

          if (notification.order != null && context.mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    OrderDetailScreen(orderId: notification.order!.id),
              ),
            );
          }
        },
      ),
    );
  }
}

class _ScheduledNotificationItem extends ConsumerWidget {
  final NotificationLogWithOrder notification;

  const _ScheduledNotificationItem({required this.notification});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NotificationItemWidget(
      log: notification.log,
      order: notification.order,
      onTap: () async {
        final dao = ref.read(notificationLogsDaoProvider);
        await dao.markAsTapped(notification.log.id);

        if (notification.order != null && context.mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  OrderDetailScreen(orderId: notification.order!.id),
            ),
          );
        }
      },
    );
  }
}
