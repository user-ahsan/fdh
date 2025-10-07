import 'package:flutter/material.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../data/db/app_database.dart' as app_db;

/// Production-grade order card widget
///
/// Features:
/// - Clean card design with proper touch targets
/// - Displays: Name (bold), order number, phone, delivery date (red if overdue), sync icon
/// - Min height 72px for touch target
/// - Comprehensive logging
class OrderCardWidget extends StatelessWidget {
  final app_db.Order order;
  final VoidCallback onTap;

  const OrderCardWidget({Key? key, required this.order, required this.onTap})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui(
      'OrderCardWidget built',
      metadata: {
        'orderId': order.id,
        'orderNumber': order.orderNumber,
        'customerName': order.customerName,
      },
    );

    final isOverdue = _isOverdue(order.deliveryDate);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      elevation: 2,
      child: InkWell(
        onTap: () {
          DetailedLogger.ui(
            'Order card tapped',
            metadata: {'orderId': order.id, 'orderNumber': order.orderNumber},
          );
          onTap();
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      order.customerName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      order.orderNumber,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      order.phone,
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Delivery: ${SettingsService.formatDate(order.deliveryDate)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: isOverdue ? Colors.red : null,
                        fontWeight: isOverdue ? FontWeight.w600 : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildSyncStatusIcon(order.syncStatus),
                  const SizedBox(height: 4),
                  Text(
                    'Active',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSyncStatusIcon(String syncStatus) {
    switch (syncStatus) {
      case 'synced':
        return const Icon(Icons.cloud_done, color: Colors.green, size: 20);
      case 'syncing':
        return const Icon(Icons.cloud_sync, color: Colors.blue, size: 20);
      case 'failed':
        return const Icon(Icons.cloud_off, color: Colors.red, size: 20);
      default:
        return const Icon(Icons.cloud_upload, color: Colors.orange, size: 20);
    }
  }

  bool _isOverdue(DateTime deliveryDate) {
    return deliveryDate.isBefore(DateTime.now());
  }
}
