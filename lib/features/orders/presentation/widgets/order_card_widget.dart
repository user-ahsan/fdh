import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/constants/ui_constants.dart';
import '../../../../shared/providers/providers.dart';
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/models/garment_type.dart';
import '../../data/db/app_database.dart' as app_db;
import '../screens/orders/order_detail_screen.dart';
import '../../../printing/presentation/print_preview_screen.dart';

class OrderCardWidget extends ConsumerWidget {
  final app_db.Order order;
  final VoidCallback? onTap;

  const OrderCardWidget({Key? key, required this.order, this.onTap})
    : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    DetailedLogger.ui(
      'OrderCardWidget built',
      metadata: {
        'orderId': order.id,
        'orderNumber': order.orderNumber,
        'customerName': order.customerName,
      },
    );

    final isOverdue = _isOverdue(order.deliveryDate);
    final daysUntilDelivery = order.deliveryDate
        .difference(DateTime.now())
        .inDays;
    final isUrgent = daysUntilDelivery <= 3 && daysUntilDelivery >= 0;
    final isCompleted = order.status == 'completed';

    return Dismissible(
      key: Key(order.id),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          // Swipe right - Mark as complete
          if (isCompleted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Order is already completed'),
                duration: Duration(seconds: 2),
              ),
            );
            return false;
          }
          return await _showCompleteConfirmation(context, ref);
        } else if (direction == DismissDirection.endToStart) {
          // Swipe left - View order
          _navigateToOrderDetail(context);
          return false;
        }
        return false;
      },
      background: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.green,
          borderRadius: UIConstants.cardBorderRadius,
        ),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.check_circle, color: Colors.white, size: 32),
            SizedBox(height: 4),
            Text(
              'Complete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.blue,
          borderRadius: UIConstants.cardBorderRadius,
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.arrow_forward, color: Colors.white, size: 32),
            SizedBox(height: 4),
            Text(
              'View',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        elevation: UIConstants.elevationSm,
        shape: RoundedRectangleBorder(
          borderRadius: UIConstants.cardBorderRadius,
        ),
        child: InkWell(
          onTap:
              onTap ??
              () {
                DetailedLogger.ui(
                  'Order card tapped',
                  metadata: {
                    'orderId': order.id,
                    'orderNumber': order.orderNumber,
                  },
                );
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => OrderDetailScreen(orderId: order.id),
                  ),
                );
              },
          borderRadius: UIConstants.cardBorderRadius,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context, isOverdue, isUrgent),
                const SizedBox(height: 16),
                _buildOrderNumber(context),
                const SizedBox(height: 12),
                _buildDeliveryInfo(context, isOverdue, isUrgent),
                const SizedBox(height: 16),
                _buildPaymentInfo(context),
                const SizedBox(height: 16),
                _buildGarmentPills(context, ref),
                const SizedBox(height: 16),
                _buildContactActions(context),
                const SizedBox(height: 12),
                _buildPrintActions(context, ref),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _navigateToOrderDetail(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => OrderDetailScreen(orderId: order.id),
      ),
    );
  }

  Future<bool> _showCompleteConfirmation(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Mark Order Complete'),
          content: Text(
            'Mark order ${order.orderNumber} for ${order.customerName} as complete?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
              child: const Text('Complete'),
            ),
          ],
        );
      },
    );

    if (result == true) {
      try {
        final ordersDao = ref.read(ordersDaoProvider);
        await ordersDao.markOrderComplete(order.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Order ${order.orderNumber} marked as complete'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error marking order complete: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }

    return false;
  }

  Widget _buildHeader(BuildContext context, bool isOverdue, bool isUrgent) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 48,
          decoration: BoxDecoration(
            color: _getStatusColor(isOverdue, isUrgent, context),
            borderRadius: BorderRadius.circular(UIConstants.radiusSm),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                order.customerName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.phone,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.phone,
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (isOverdue || isUrgent)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _getStatusColor(isOverdue, isUrgent, context),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isOverdue ? 'Overdue' : 'Urgent',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        const SizedBox(width: 8),
        _buildSyncStatusIcon(order.syncStatus),
      ],
    );
  }

  Widget _buildOrderNumber(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.receipt_long,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Text(
            order.orderNumber,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryInfo(
    BuildContext context,
    bool isOverdue,
    bool isUrgent,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _getStatusColor(isOverdue, isUrgent, context).withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _getStatusColor(isOverdue, isUrgent, context).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.event,
            size: 20,
            color: _getStatusColor(isOverdue, isUrgent, context),
          ),
          const SizedBox(width: 8),
          Text(
            'Delivery: ',
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            SettingsService.formatDate(order.deliveryDate),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _getStatusColor(isOverdue, isUrgent, context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentInfo(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          _buildPaymentRow(
            context,
            'Total',
            order.total,
            Theme.of(context).colorScheme.onSurface,
            Icons.account_balance_wallet,
          ),
          const Divider(height: 16),
          _buildPaymentRow(
            context,
            'Advance',
            order.paid,
            UIConstants.paymentPaid,
            Icons.check_circle,
          ),
          const Divider(height: 16),
          _buildPaymentRow(
            context,
            'Balance',
            order.remaining,
            order.remaining > 0
                ? UIConstants.paymentPending
                : UIConstants.paymentPaid,
            Icons.pending,
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentRow(
    BuildContext context,
    String label,
    double amount,
    Color color,
    IconData icon,
  ) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        const Spacer(),
        Text(
          SettingsService.formatCurrency(amount),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildGarmentPills(BuildContext context, WidgetRef ref) {
    final garmentsAsync = ref.watch(garmentsForOrderProvider(order.id));

    return garmentsAsync.when(
      data: (garments) {
        if (garments.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surfaceVariant.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  'No garments added',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.checkroom,
                  size: 16,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  'Garments (${garments.length})',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: garments.map((garment) {
                final garmentType = GarmentType.fromString(garment.type);
                final displayName = garmentType.displayName;
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primaryContainer.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withOpacity(0.3),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    '$displayName${garment.quantity > 1 ? ' x${garment.quantity}' : ''}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        );
      },
      loading: () => Container(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Loading garments...',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      error: (error, stack) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: UIConstants.statusOverdue.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline,
              size: 16,
              color: UIConstants.statusOverdue,
            ),
            const SizedBox(width: 8),
            const Text(
              'Error loading garments',
              style: TextStyle(fontSize: 13, color: UIConstants.statusOverdue),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactActions(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => _handleCall(context),
            icon: const Icon(Icons.call, size: 18),
            label: const Text('Call'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              elevation: 0,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => _handleMessage(context),
            icon: const Icon(Icons.message, size: 18),
            label: const Text('Message'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPrintActions(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _handlePrint(context, ref, 'customer_receipt'),
            icon: const Icon(Icons.receipt, size: 18),
            label: const Text('Receipt'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _handlePrint(context, ref, 'tailor_sheet'),
            icon: const Icon(Icons.description, size: 18),
            label: const Text('Job Sheet'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _handleCall(BuildContext context) async {
    final Uri phoneUri = Uri(scheme: 'tel', path: order.phone);
    try {
      if (await canLaunchUrl(phoneUri)) {
        await launchUrl(phoneUri);
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Cannot make phone calls on this device'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error making call: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _handleMessage(BuildContext context) async {
    final Uri smsUri = Uri(scheme: 'sms', path: order.phone);
    try {
      if (await canLaunchUrl(smsUri)) {
        await launchUrl(smsUri);
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Cannot send messages on this device'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error opening messages: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _handlePrint(
    BuildContext context,
    WidgetRef ref,
    String printType,
  ) async {
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      final ordersDao = ref.read(ordersDaoProvider);
      final garments = await ordersDao.getGarmentsForOrder(order.id);
      final garmentDetails = garments
          .map((g) => GarmentDetail.fromDatabaseGarment(g))
          .toList();
      final orderDetail = OrderDetail.fromDatabaseOrder(
        order,
        garments: garmentDetails,
      );

      if (context.mounted) {
        Navigator.of(context).pop();
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) =>
                PrintPreviewScreen(order: orderDetail, printType: printType),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading order details: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Color _getStatusColor(bool isOverdue, bool isUrgent, BuildContext context) {
    if (isOverdue) return UIConstants.statusOverdue;
    if (isUrgent) return UIConstants.warningOrange;
    return Theme.of(context).colorScheme.primary;
  }

  Widget _buildSyncStatusIcon(String syncStatus) {
    IconData icon;
    Color color;

    switch (syncStatus) {
      case 'synced':
        icon = Icons.cloud_done;
        color = UIConstants.syncSynced;
        break;
      case 'syncing':
        icon = Icons.cloud_sync;
        color = UIConstants.syncSyncing;
        break;
      case 'failed':
        icon = Icons.cloud_off;
        color = UIConstants.syncFailed;
        break;
      default:
        icon = Icons.cloud_upload;
        color = UIConstants.syncPending;
    }

    return Icon(icon, color: color, size: 20);
  }

  bool _isOverdue(DateTime deliveryDate) {
    return deliveryDate.isBefore(DateTime.now());
  }
}
