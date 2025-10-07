import 'package:flutter/material.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/constants/ui_constants.dart';
import '../../data/db/app_database.dart' as app_db;

/// Production-grade order card widget
///
/// Features:
/// - Clean card design with proper touch targets
/// - Displays: Name (bold), order number, phone, delivery date (red if overdue), sync icon
/// - Min height 72px for touch target
/// - Comprehensive logging
/// - Professional gradient background and enhanced styling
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
    final daysUntilDelivery = order.deliveryDate
        .difference(DateTime.now())
        .inDays;
    final isUrgent = daysUntilDelivery <= 3 && daysUntilDelivery >= 0;
    final paymentStatus = _getPaymentStatus();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(borderRadius: UIConstants.cardBorderRadius),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Theme.of(context).colorScheme.surface,
              Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.15),
            ],
          ),
          borderRadius: UIConstants.cardBorderRadius,
        ),
        child: InkWell(
          onTap: () {
            DetailedLogger.ui(
              'Order card tapped',
              metadata: {'orderId': order.id, 'orderNumber': order.orderNumber},
            );
            onTap();
          },
          borderRadius: UIConstants.cardBorderRadius,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: UIConstants.cardMinHeight,
            ),
            padding: UIConstants.padding,
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 60,
                  decoration: BoxDecoration(
                    color: _getStatusColor(isOverdue, isUrgent, context),
                    borderRadius: BorderRadius.circular(UIConstants.radiusSm),
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              order.customerName,
                              style: UITextStyles.subtitle(context),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isOverdue || isUrgent)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: UIConstants.spacingSm,
                                vertical: UIConstants.spacing2xs,
                              ),
                              decoration: BoxDecoration(
                                color: _getStatusColor(
                                  isOverdue,
                                  isUrgent,
                                  context,
                                ).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(
                                  UIConstants.radiusSm,
                                ),
                              ),
                              child: Text(
                                isOverdue ? 'Overdue' : 'Urgent',
                                style: UITextStyles.caption(context).copyWith(
                                  color: _getStatusColor(
                                    isOverdue,
                                    isUrgent,
                                    context,
                                  ),
                                  fontWeight: UIConstants.fontWeightSemiBold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: UIConstants.spacingXs),
                      Row(
                        children: [
                          Icon(
                            Icons.receipt_long,
                            size: UIConstants.iconSizeXs,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: UIConstants.spacingXs),
                          Text(
                            order.orderNumber,
                            style: UITextStyles.bodyMedium(context).copyWith(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: UIConstants.fontWeightSemiBold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: UIConstants.spacing2xs),
                      Row(
                        children: [
                          Icon(
                            Icons.phone,
                            size: UIConstants.iconSizeXs,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: UIConstants.spacingXs),
                          Expanded(
                            child: Text(
                              order.phone,
                              style: UITextStyles.bodySmall(context),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: UIConstants.spacingXs),
                      Row(
                        children: [
                          Icon(
                            Icons.event,
                            size: UIConstants.iconSizeXs,
                            color: _getStatusColor(
                              isOverdue,
                              isUrgent,
                              context,
                            ),
                          ),
                          const SizedBox(width: UIConstants.spacingXs),
                          Text(
                            SettingsService.formatDate(order.deliveryDate),
                            style: UITextStyles.bodySmall(context).copyWith(
                              color: _getStatusColor(
                                isOverdue,
                                isUrgent,
                                context,
                              ),
                              fontWeight: isOverdue || isUrgent
                                  ? UIConstants.fontWeightSemiBold
                                  : UIConstants.fontWeightNormal,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _buildSyncStatusIcon(order.syncStatus),
                    const SizedBox(height: UIConstants.spacingSm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: UIConstants.spacingSm,
                        vertical: UIConstants.spacing2xs,
                      ),
                      decoration: BoxDecoration(
                        color: _getPaymentStatusColor(
                          paymentStatus,
                        ).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(
                          UIConstants.radiusSm,
                        ),
                        border: Border.all(
                          color: _getPaymentStatusColor(
                            paymentStatus,
                          ).withOpacity(0.3),
                          width: UIConstants.borderWidthThin,
                        ),
                      ),
                      child: Text(
                        paymentStatus,
                        style: UITextStyles.caption(context).copyWith(
                          color: _getPaymentStatusColor(paymentStatus),
                          fontWeight: UIConstants.fontWeightSemiBold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _getStatusColor(bool isOverdue, bool isUrgent, BuildContext context) {
    if (isOverdue) return UIConstants.statusOverdue;
    if (isUrgent) return UIConstants.warningOrange;
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }

  String _getPaymentStatus() {
    if (order.paid >= order.total) return 'Paid';
    if (order.paid > 0) return 'Partial';
    return 'Pending';
  }

  Color _getPaymentStatusColor(String status) {
    switch (status) {
      case 'Paid':
        return UIConstants.paymentPaid;
      case 'Partial':
        return UIConstants.paymentPartial;
      default:
        return UIConstants.paymentPending;
    }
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

    return Icon(icon, color: color, size: UIConstants.iconSizeSm);
  }

  bool _isOverdue(DateTime deliveryDate) {
    return deliveryDate.isBefore(DateTime.now());
  }
}
