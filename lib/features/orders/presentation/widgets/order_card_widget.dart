import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/constants/ui_constants.dart';
import '../../../../shared/providers/providers.dart';
import '../../../../shared/models/order_detail.dart';
import '../../data/db/app_database.dart' as app_db;
import '../screens/orders/order_detail_screen.dart';
import '../../../printing/presentation/editable_print_preview_screen.dart';
import '../../../printing/domain/printers/pdf_printer.dart';
import '../../../printing/domain/printers/job_sheet_printer.dart';

class OrderCardWidget extends ConsumerWidget {
  final app_db.Order order;
  final VoidCallback? onTap;
  final VoidCallback? onCustomNavigation;
  final bool isCurrentTabActive;

  const OrderCardWidget({
    Key? key,
    required this.order,
    this.onTap,
    this.onCustomNavigation,
    this.isCurrentTabActive = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final isOverdue = order.deliveryDate.isBefore(now);
    final daysUntilDelivery = order.deliveryDate.difference(now).inDays;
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
        margin: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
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
        margin: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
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
        margin: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
        elevation: UIConstants.elevationSm,
        shape: RoundedRectangleBorder(
          borderRadius: UIConstants.cardBorderRadius,
        ),
        child: InkWell(
          onTap:
              onTap ??
              () {
                FocusScope.of(context).unfocus();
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
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context, isOverdue, isUrgent),
                const SizedBox(height: 10),
                _buildOrderInfo(context),
                const SizedBox(height: 10),
                _buildPhoneRow(context),
                const SizedBox(height: 10),
                _buildPaymentInfo(context),
                if (order.notes?.isNotEmpty ?? false) ...[
                  const SizedBox(height: 10),
                  _buildNotesSection(context),
                ],
                const SizedBox(height: 14),
                _buildPrintActions(context, ref),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _navigateToOrderDetail(BuildContext context) {
    FocusScope.of(context).unfocus();

    if (onCustomNavigation != null) {
      onCustomNavigation!();
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => OrderDetailScreen(orderId: order.id),
        ),
      );
    }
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
    final isActive = order.status != 'completed';
    final isCrossTab =
        (isCurrentTabActive && !isActive) || (!isCurrentTabActive && isActive);

    return Row(
      children: [
        Expanded(
          child: Text(
            order.customerName,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 14),
        if (isCrossTab)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.orange,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade700, width: 1),
            ),
            child: Text(
              isActive ? 'Active' : 'Completed',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        const SizedBox(width: 8),
        if (isActive)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isOverdue ? UIConstants.statusOverdue : Colors.blue,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isOverdue
                    ? UIConstants.statusOverdue.withOpacity(0.8)
                    : Colors.blue.shade700,
                width: 1,
              ),
            ),
            child: Text(
              isOverdue ? 'Overdue' : 'Active',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.green,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.green.shade700, width: 1),
            ),
            child: const Text(
              'Completed',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildOrderInfo(BuildContext context) {
    final now = DateTime.now();
    final daysUntilDelivery = order.deliveryDate.difference(now).inDays;
    final isOverdue = order.deliveryDate.isBefore(now);

    final isNewOrder = now.difference(order.createdAt).inDays < 1;

    return Row(
      children: [
        Text(
          order.orderNumber,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        if (isNewOrder) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.blue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'NEW',
              style: TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
        const Spacer(),
        Icon(
          Icons.event,
          size: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Text(
          SettingsService.formatDate(order.deliveryDate),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          width: 4,
          height: 4,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          isOverdue
              ? 'Overdue'
              : 'Due in ${daysUntilDelivery} ${daysUntilDelivery == 1 ? 'day' : 'days'}',
          style: TextStyle(
            fontSize: 12,
            color: isOverdue
                ? UIConstants.statusOverdue
                : Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: isOverdue ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );
  }

  Widget _buildPhoneRow(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
        borderRadius: BorderRadius.circular(UIConstants.radius),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: () => _handleCall(context),
            borderRadius: BorderRadius.circular(UIConstants.radius),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Icon(
                Icons.phone,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              order.phone,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => _handleWhatsApp(context),
            borderRadius: BorderRadius.circular(UIConstants.radius),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF25D366),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                '💬',
                style: TextStyle(fontSize: 18, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentInfo(BuildContext context) {
    final paymentPercentage = order.total > 0
        ? ((order.paid / order.total) * 100).round()
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildPaymentRow(
          context,
          'Total',
          order.total,
          Theme.of(context).colorScheme.onSurface,
          Icons.credit_card,
        ),
        Divider(
          height: 16,
          thickness: 0.5,
          color: Theme.of(context).colorScheme.outlineVariant.withOpacity(0.5),
        ),
        _buildPaymentRow(
          context,
          'Advance',
          order.paid,
          Colors.green,
          Icons.check_circle,
        ),
        Divider(
          height: 16,
          thickness: 0.5,
          color: Theme.of(context).colorScheme.outlineVariant.withOpacity(0.5),
        ),
        _buildPaymentRow(
          context,
          'Balance',
          order.remaining,
          order.remaining > 0 ? Colors.red : Colors.green,
          Icons.warning_amber_rounded,
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: paymentPercentage == 100
                ? Colors.green.withOpacity(0.1)
                : Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                paymentPercentage == 100
                    ? Icons.check_circle
                    : Icons.info_outline,
                size: 14,
                color: paymentPercentage == 100
                    ? Colors.green
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                '$paymentPercentage% paid',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: paymentPercentage == 100
                      ? Colors.green
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentRow(
    BuildContext context,
    String label,
    double amount,
    Color color,
    IconData icon,
  ) {
    final isBalance = label == 'Balance';
    return Row(
      children: [
        Icon(icon, size: 16, color: color.withOpacity(0.7)),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        Text(
          SettingsService.formatCurrency(amount),
          style: TextStyle(
            fontSize: isBalance ? 16 : 15,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildNotesSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            Icons.notes,
            size: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              order.notes ?? '',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrintActions(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => _handlePrint(context, ref, 'customer_receipt'),
            icon: const Icon(Icons.receipt, size: 18),
            label: const Text('Print Receipt'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.lightBlue.shade300,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              elevation: 0,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: () => _handlePrint(context, ref, 'tailor_sheet'),
            icon: const Icon(Icons.description, size: 18),
            label: const Text('Job Sheet'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blueGrey.shade600,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _handleCall(BuildContext context) async {
    FocusScope.of(context).unfocus();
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

  Future<void> _handleWhatsApp(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final phoneNumber = order.phone.replaceAll(RegExp(r'\D'), '');

    final whatsappUri = Uri.parse('whatsapp://send?phone=$phoneNumber');
    final whatsappBusinessUri = Uri.parse(
      'whatsapp://send?phone=$phoneNumber&type=phone_number&app_absent=0',
    );
    final webWhatsappUri = Uri.parse('https://wa.me/$phoneNumber');

    try {
      if (await canLaunchUrl(whatsappUri)) {
        await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
        return;
      }

      if (await canLaunchUrl(whatsappBusinessUri)) {
        await launchUrl(
          whatsappBusinessUri,
          mode: LaunchMode.externalApplication,
        );
        return;
      }

      if (context.mounted) {
        final useWeb = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('WhatsApp Not Found'),
            content: const Text(
              'WhatsApp is not installed on your device.\n\n'
              'Would you like to open WhatsApp Web in your browser instead?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Use Web'),
              ),
            ],
          ),
        );

        if (useWeb == true && context.mounted) {
          await launchUrl(webWhatsappUri, mode: LaunchMode.platformDefault);
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error opening WhatsApp: $e'),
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
    FocusScope.of(context).unfocus();
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      final ordersDao = ref.read(ordersDaoProvider);
      final orderWithGarments = await ordersDao.getOrderByIdWithGarments(
        order.id,
      );
      if (orderWithGarments == null) {
        if (context.mounted) {
          Navigator.of(context).pop();
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Order not found')));
        }
        return;
      }

      // Get database order for measurements
      final dbOrder = await ordersDao.getOrderById(order.id);
      if (dbOrder == null) {
        if (context.mounted) {
          Navigator.of(context).pop();
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Order not found')));
        }
        return;
      }

      final garmentDetails = orderWithGarments.garments
          .map((g) => GarmentDetail.fromModelGarment(g))
          .toList();
      final orderMeasurements = ref
          .read(ordersDaoProvider)
          .decodeOrderMeasurements(dbOrder)
          .getData();

      final orderDetail = OrderDetail.fromDatabaseOrder(
        orderWithGarments,
        garments: garmentDetails,
        shopName: SettingsService.businessName,
        shopAddress: SettingsService.businessAddress.isNotEmpty
            ? SettingsService.businessAddress
            : null,
        shopPhone: SettingsService.businessPhone.isNotEmpty
            ? SettingsService.businessPhone
            : null,
        orderMeasurements: orderMeasurements,
      );

      if (context.mounted) {
        Navigator.of(context).pop();

        if (printType == 'tailor_sheet') {
          // Print job sheet directly
          try {
            final printer = PdfPrinter();
            final pdfBytes = await JobSheetPrinter().generate(
              orderDetail,
              PdfPrinter.getConfiguredPageFormat(),
              logoPath: SettingsService.businessLogo,
            );
            await printer.printPdf(pdfBytes);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Job sheet sent to printer'),
                  backgroundColor: Colors.green,
                ),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('Error printing: $e')));
            }
          }
        } else {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => EditablePrintPreviewScreen(
                order: orderDetail,
                printType: printType,
              ),
            ),
          );
        }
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
}
