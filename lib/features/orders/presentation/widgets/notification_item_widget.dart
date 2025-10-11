import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../shared/constants/ui_constants.dart';
import '../../../orders/data/db/app_database.dart';

class NotificationItemWidget extends StatelessWidget {
  final NotificationLog log;
  final Order? order;
  final VoidCallback? onTap;

  const NotificationItemWidget({
    Key? key,
    required this.log,
    this.order,
    this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUnread = !log.wasDelivered && !log.wasTapped;
    final isTapped = log.wasTapped;

    return Material(
      color: isUnread
          ? theme.colorScheme.primary.withOpacity(0.05)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: UIConstants.spacingMd,
            vertical: UIConstants.spacingSm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildIcon(context, isUnread, isTapped),
              const SizedBox(width: UIConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: isUnread
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: UIConstants.spacingXs),
                    Text(
                      log.body,
                      style: TextStyle(
                        fontSize: 14,
                        color: theme.colorScheme.onSurface.withOpacity(0.7),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: UIConstants.spacingXs),
                    Row(
                      children: [
                        Text(
                          _formatTimeAgo(log.scheduledAt),
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withOpacity(0.5),
                          ),
                        ),
                        const SizedBox(width: UIConstants.spacingSm),
                        _buildStatusBadge(context, log),
                      ],
                    ),
                  ],
                ),
              ),
              if (isUnread)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIcon(BuildContext context, bool isUnread, bool isTapped) {
    final theme = Theme.of(context);
    IconData icon;
    Color color;

    if (isTapped) {
      icon = Icons.notifications_active;
      color = theme.colorScheme.primary;
    } else if (isUnread) {
      icon = Icons.notifications;
      color = theme.colorScheme.primary;
    } else {
      icon = Icons.notifications_outlined;
      color = theme.colorScheme.onSurface.withOpacity(0.5);
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 24, color: color),
    );
  }

  Widget _buildStatusBadge(BuildContext context, NotificationLog log) {
    final theme = Theme.of(context);
    String text;
    Color color;

    if (log.wasTapped) {
      text = 'Viewed';
      color = theme.colorScheme.primary;
    } else if (log.wasDelivered) {
      text = 'Delivered';
      color = Colors.green;
    } else if (log.scheduledAt.isAfter(DateTime.now().toUtc())) {
      text = 'Scheduled';
      color = Colors.orange;
    } else {
      text = 'Pending';
      color = Colors.grey;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3), width: 1),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _formatTimeAgo(DateTime dateTime) {
    final now = DateTime.now().toUtc();
    final difference = now.difference(dateTime);

    if (difference.inSeconds < 60) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else if (difference.inDays == 1) {
      return 'Yesterday';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    } else if (difference.inDays < 30) {
      final weeks = (difference.inDays / 7).floor();
      return '${weeks}w ago';
    } else if (difference.inDays < 365) {
      final months = (difference.inDays / 30).floor();
      return '${months}mo ago';
    } else {
      return DateFormat('MMM d, yyyy').format(dateTime.toLocal());
    }
  }
}
