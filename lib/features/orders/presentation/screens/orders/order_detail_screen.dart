import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../shared/constants/measurement_fields.dart';
import '../../../../../shared/constants/ui_constants.dart';
import '../../../../../shared/models/order.dart' as models;
import '../../../../../shared/models/order_detail.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/services/core/detailed_logger.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/services/validation/validation_service.dart';
import '../../../../../shared/widgets/image_attachment_widget.dart';
import '../../../../printing/domain/printers/job_sheet_printer.dart';
import '../../../../printing/domain/printers/pdf_printer.dart';
import '../../../../printing/presentation/editable_print_preview_screen.dart';
import '../../../data/db/app_database.dart';
import 'create_order_screen.dart';

class OrderDetailScreen extends HookConsumerWidget {

  const OrderDetailScreen({required this.orderId, super.key});
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(orderByIdProvider(orderId));
    final isLoading = useState(false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () => _editOrder(context),
          ),
          PopupMenuButton<String>(
            onSelected: (value) => _handleMenuAction(
              context,
              ref,
              value,
              isLoading,
              order.maybeWhen(
                data: (orderData) => orderData,
                orElse: () => null,
              ),
            ),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'print_receipt',
                child: Row(
                  children: [
                    Icon(Icons.receipt),
                    SizedBox(width: 8),
                    Text('Print Receipt'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'print_job_sheet',
                child: Row(
                  children: [
                    Icon(Icons.assignment),
                    SizedBox(width: 8),
                    Text('Print Job Sheet'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'mark_completed',
                child: Row(
                  children: [
                    Icon(Icons.check_circle),
                    SizedBox(width: 8),
                    Text('Mark Completed'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete),
                    SizedBox(width: 8),
                    Text('Delete Order'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: order.when(
        data: (orderData) => orderData != null
            ? _buildOrderDetails(context, ref, orderData, isLoading)
            : const Center(child: Text('Order not found')),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error loading order: $error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(orderByIdProvider(orderId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOrderDetails(
    BuildContext context,
    WidgetRef ref,
    models.Order order,
    ValueNotifier<bool> isLoading,
  ) {
    final measurements =
        order.measurements != null && order.measurements!.isNotEmpty
        ? (jsonDecode(order.measurements!) as Map<String, dynamic>).map(
            (k, v) => MapEntry(k, v.toString()),
          )
        : <String, String>{};

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildOrderHeader(context, order),
          const SizedBox(height: 16),

          _buildCustomerInfo(context, order),
          const SizedBox(height: 16),

          _buildDeliveryDateSection(context, order),
          const SizedBox(height: 16),

          _buildReminderSection(ref, order),
          const SizedBox(height: 16),

          _buildGarmentsSection(ref, order),
          const SizedBox(height: 16),

          _buildMeasurementsSection(ref, order, measurements),
          const SizedBox(height: 16),

          if (order.notes != null && order.notes!.isNotEmpty)
            _buildNotesSection(context, order),
          if (order.notes != null && order.notes!.isNotEmpty)
            const SizedBox(height: 16),

          _buildPaymentSection(context, order),
          const SizedBox(height: 16),

          _buildAttachmentsSection(ref, order),
          const SizedBox(height: 16),

          _buildSyncStatusCard(order),
          const SizedBox(height: 24),

          if (isLoading.value)
            const Center(child: CircularProgressIndicator())
          else
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _printReceipt(context, ref, order),
                    icon: const Icon(Icons.receipt),
                    label: const Text('Print Receipt'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _printJobSheet(context, ref, order),
                    icon: const Icon(Icons.assignment),
                    label: const Text('Print Job Sheet'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildOrderHeader(BuildContext context, models.Order order) => Card(
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(borderRadius: UIConstants.cardBorderRadius),
      child: Padding(
        padding: UIConstants.padding,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order.orderNumber,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Created: ${_formatDateTime(order.createdAt)}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
            _buildStatusChip(order.status),
          ],
        ),
      ),
    );

  Widget _buildCustomerInfo(BuildContext context, models.Order order) => Card(
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(borderRadius: UIConstants.cardBorderRadius),
      child: Padding(
        padding: UIConstants.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(UIConstants.spacingSm),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(UIConstants.radius),
                  ),
                  child: Icon(
                    Icons.person,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Customer Information',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            _buildReadOnlyField(context, 'Name', order.customerName),
            const SizedBox(height: 16),
            _buildPhoneFieldWithActions(context, order.phone),
          ],
        ),
      ),
    );

  Widget _buildReadOnlyField(BuildContext context, String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ],
    );

  Widget _buildPhoneFieldWithActions(BuildContext context, String phone) {
    final formattedPhone = ValidationService.formatPhoneNumberForDisplay(phone);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Phone',
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                formattedPhone,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 12),
            InkWell(
              onTap: () => _handleCall(context, formattedPhone),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.phone, size: 20, color: Colors.white),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () => _handleWhatsApp(context, phone),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '💬',
                  style: TextStyle(fontSize: 20, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _handleCall(BuildContext context, String phone) async {
    final phoneUri = Uri(scheme: 'tel', path: phone);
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

  Future<void> _handleWhatsApp(BuildContext context, String phone) async {
    final phoneNumber = phone.replaceAll(RegExp(r'\D'), '');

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

      // If WhatsApp is not installed, automatically use web version
      if (context.mounted) {
        await launchUrl(webWhatsappUri);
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

  Widget _buildDeliveryDateSection(BuildContext context, models.Order order) {
    final daysUntilDelivery = order.deliveryDate
        .difference(DateTime.now())
        .inDays;
    final isOverdue = daysUntilDelivery < 0;
    final isUrgent = daysUntilDelivery <= 3 && daysUntilDelivery >= 0;

    return Card(
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(borderRadius: UIConstants.cardBorderRadius),
      child: Padding(
        padding: UIConstants.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(UIConstants.spacingSm),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(UIConstants.radius),
                  ),
                  child: Icon(
                    Icons.event_available,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Delivery Date',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const Spacer(),
                if (isOverdue || isUrgent)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: UIConstants.spacingMd,
                      vertical: UIConstants.spacingXs,
                    ),
                    decoration: BoxDecoration(
                      color: isOverdue
                          ? UIConstants.statusOverdue.withOpacity(0.1)
                          : UIConstants.warningOrange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(
                        UIConstants.radiusFull,
                      ),
                      border: Border.all(
                        color: isOverdue
                            ? UIConstants.statusOverdue
                            : UIConstants.warningOrange,
                        width: UIConstants.borderWidthThin,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isOverdue ? Icons.error : Icons.warning,
                          size: UIConstants.iconSizeXs,
                          color: isOverdue
                              ? UIConstants.statusOverdue
                              : UIConstants.warningOrange,
                        ),
                        const SizedBox(width: UIConstants.spacingXs),
                        Text(
                          isOverdue ? 'Overdue' : 'Urgent',
                          style: TextStyle(
                            fontSize: 12,
                            color: isOverdue
                                ? UIConstants.statusOverdue
                                : UIConstants.warningOrange,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            Container(
              padding: UIConstants.padding,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(
                      context,
                    ).colorScheme.primaryContainer.withOpacity(0.3),
                    Theme.of(
                      context,
                    ).colorScheme.primaryContainer.withOpacity(0.1),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                ),
                borderRadius: BorderRadius.circular(UIConstants.radius),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today,
                    color: Theme.of(context).colorScheme.primary,
                    size: UIConstants.iconSize,
                  ),
                  const SizedBox(width: UIConstants.spacingMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          SettingsService.formatDate(order.deliveryDate),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: UIConstants.fontSizeLg,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: UIConstants.spacingXs),
                        Text(
                          _getDeliveryDateLabel(daysUntilDelivery),
                          style: TextStyle(
                            fontSize: 12,
                            color: _getDeliveryDateColor(
                              daysUntilDelivery,
                              context,
                            ),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getDeliveryDateLabel(int daysUntilDelivery) {
    if (daysUntilDelivery < 0) {
      return '${daysUntilDelivery.abs()} day${daysUntilDelivery.abs() != 1 ? 's' : ''} overdue';
    } else if (daysUntilDelivery == 0) {
      return 'Due today';
    } else if (daysUntilDelivery == 1) {
      return 'Due tomorrow';
    } else {
      return 'In $daysUntilDelivery days';
    }
  }

  Color _getDeliveryDateColor(int daysUntilDelivery, BuildContext context) {
    if (daysUntilDelivery < 0) {
      return UIConstants.statusOverdue;
    } else if (daysUntilDelivery <= 3) {
      return UIConstants.warningOrange;
    } else {
      return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  Widget _buildNotesSection(BuildContext context, models.Order order) => Card(
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(borderRadius: UIConstants.cardBorderRadius),
      child: Padding(
        padding: UIConstants.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(UIConstants.spacingSm),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(UIConstants.radius),
                  ),
                  child: Icon(
                    Icons.note_outlined,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Notes',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            Text(order.notes ?? '', style: const TextStyle(fontSize: 14)),
          ],
        ),
      ),
    );

  Widget _buildPaymentSection(BuildContext context, models.Order order) {
    final paymentPercentage = order.total > 0
        ? ((order.paid / order.total) * 100).round()
        : 0;

    return Card(
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(borderRadius: UIConstants.cardBorderRadius),
      child: Padding(
        padding: UIConstants.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(UIConstants.spacingSm),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(UIConstants.radius),
                  ),
                  child: Icon(
                    Icons.payments_outlined,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Payment Information',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: UIConstants.spacingMd,
                    vertical: UIConstants.spacingXs,
                  ),
                  decoration: BoxDecoration(
                    color: paymentPercentage == 100
                        ? UIConstants.paymentPaid.withOpacity(0.1)
                        : paymentPercentage > 0
                        ? UIConstants.paymentPartial.withOpacity(0.1)
                        : UIConstants.paymentPending.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(UIConstants.radiusFull),
                    border: Border.all(
                      color: paymentPercentage == 100
                          ? UIConstants.paymentPaid
                          : paymentPercentage > 0
                          ? UIConstants.paymentPartial
                          : UIConstants.paymentPending,
                    ),
                  ),
                  child: Text(
                    paymentPercentage == 100
                        ? 'Fully Paid'
                        : paymentPercentage > 0
                        ? 'Partial'
                        : 'Pending',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: paymentPercentage == 100
                          ? UIConstants.paymentPaid
                          : paymentPercentage > 0
                          ? UIConstants.paymentPartial
                          : UIConstants.paymentPending,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total Amount',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${SettingsService.currency} ${order.total.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Advance Amount',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${SettingsService.currency} ${order.paid.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            Container(
              padding: UIConstants.padding,
              decoration: BoxDecoration(
                color: order.remaining > 0
                    ? UIConstants.paymentPending.withOpacity(0.05)
                    : UIConstants.paymentPaid.withOpacity(0.05),
                border: Border.all(
                  color: order.remaining > 0
                      ? UIConstants.paymentPending.withOpacity(0.2)
                      : UIConstants.paymentPaid.withOpacity(0.2),
                ),
                borderRadius: BorderRadius.circular(UIConstants.radius),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            order.remaining > 0
                                ? Icons.pending_actions
                                : Icons.check_circle,
                            color: order.remaining > 0
                                ? UIConstants.paymentPending
                                : UIConstants.paymentPaid,
                            size: UIConstants.iconSizeSm,
                          ),
                          const SizedBox(width: UIConstants.spacingSm),
                          const Text(
                            'Balance',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${SettingsService.currency} ${order.remaining.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: order.remaining > 0
                              ? UIConstants.paymentPending
                              : UIConstants.paymentPaid,
                        ),
                      ),
                    ],
                  ),
                  if (order.total > 0) ...[
                    const SizedBox(height: UIConstants.spacingMd),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(
                        UIConstants.radiusFull,
                      ),
                      child: LinearProgressIndicator(
                        value: (order.paid / order.total).clamp(0.0, 1.0),
                        minHeight: 4,
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.surfaceVariant,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          order.paid >= order.total
                              ? UIConstants.paymentPaid
                              : UIConstants.paymentPartial,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttachmentsSection(WidgetRef ref, models.Order order) => Builder(
      builder: (context) => Card(
        elevation: UIConstants.elevationSm,
        shape: RoundedRectangleBorder(
          borderRadius: UIConstants.cardBorderRadius,
        ),
        child: Padding(
          padding: UIConstants.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(UIConstants.spacingSm),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(UIConstants.radius),
                    ),
                    child: Icon(
                      Icons.attach_file,
                      size: UIConstants.iconSizeSm,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: UIConstants.spacingMd),
                  Expanded(
                    child: Text(
                      'Attachments',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: () async {
                      await ref
                          .read(imageAttachmentServiceProvider)
                          .refreshAttachmentsForOrder(order.id);
                      ref.invalidate(orderByIdProvider(orderId));
                    },
                  ),
                ],
              ),
              const SizedBox(height: UIConstants.spacingSm),
              _AttachmentsLoaderWidget(orderId: order.id),
            ],
          ),
        ),
      ),
    );

class _AttachmentsLoaderWidget extends HookConsumerWidget {
  final String orderId;

  const _AttachmentsLoaderWidget({required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Cache the future so we don't re-fetch from SQLite every rebuild
    final attachmentsFuture = useMemoized(
      () => ref.read(ordersDaoProvider).getAttachmentsForOrder(orderId),
      // We don't watch state here; we depend on standard refreshing behavior.
      // If we invalidate orderByIdProvider, we'll probably rebuild this widget.
      [orderId],
    );
    
    final snapshot = useFuture(attachmentsFuture);

    final attachments = snapshot.data ?? [];
    return ImageAttachmentWidget(
      orderId: orderId,
      attachments: attachments,
      onAttachmentsChanged: () {
        ref.invalidate(orderByIdProvider(orderId));
      },
    );
  }
}

  Widget _buildStatusChip(String status) {
    Color color;
    switch (status.toLowerCase()) {
      case 'active':
        color = Colors.blue;
        break;
      case 'completed':
        color = Colors.green;
        break;
      case 'cancelled':
        color = Colors.red;
        break;
      default:
        color = Colors.grey;
    }

    return Chip(
      label: Text(
        status.toUpperCase(),
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      backgroundColor: color,
    );
  }

  Widget _buildGarmentsSection(WidgetRef ref, models.Order order) {
    final garments = order.garments;

    return Builder(
      builder: (context) => Card(
        elevation: UIConstants.elevationSm,
        shape: RoundedRectangleBorder(
          borderRadius: UIConstants.cardBorderRadius,
        ),
        child: Padding(
          padding: UIConstants.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(UIConstants.spacingSm),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(UIConstants.radius),
                    ),
                    child: Icon(
                      Icons.checkroom,
                      size: UIConstants.iconSizeSm,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: UIConstants.spacingMd),
                  Text(
                    'Garments',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: UIConstants.spacing),
              if (garments.isEmpty)
                Column(
                  children: [
                    const Text('No garments found'),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.1),
                        border: Border.all(
                          color: Colors.orange.withOpacity(0.3),
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.orange[700],
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'If you expected garments to be here, there may be a data issue. Try refreshing or contact support.',
                              style: TextStyle(
                                color: Colors.orange[700],
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: garments
                      .map(
                        (garment) =>
                            _buildGarmentChipFromModel(context, garment),
                      )
                      .toList(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGarmentChipFromModel(
    BuildContext context,
    models.Garment garment,
  ) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.secondaryContainer.withOpacity(0.5),
        borderRadius: BorderRadius.circular(UIConstants.radius),
        border: Border.all(
          color: Theme.of(context).colorScheme.secondary.withOpacity(0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondary,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '${garment.quantity}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            garment.type.displayName,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSecondaryContainer,
            ),
          ),
        ],
      ),
    );

  Widget _buildMeasurementsSection(
    WidgetRef ref,
    models.Order order,
    Map<String, String> measurements,
  ) {
    DetailedLogger.ui(
      'Building measurements section',
      metadata: {'orderId': order.id, 'measurementsCount': measurements.length},
    );

    if (measurements.isEmpty) {
      return const SizedBox.shrink();
    }

    return Builder(
      builder: (context) => Card(
        elevation: UIConstants.elevationSm,
        shape: RoundedRectangleBorder(
          borderRadius: UIConstants.cardBorderRadius,
        ),
        child: Padding(
          padding: UIConstants.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(UIConstants.spacingSm),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(UIConstants.radius),
                    ),
                    child: Icon(
                      Icons.straighten,
                      size: UIConstants.iconSizeSm,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: UIConstants.spacingMd),
                  Text(
                    'Measurements',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: UIConstants.spacing),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isNarrow = constraints.maxWidth < 700;
                  if (isNarrow) {
                    return _buildMeasurementsNarrowLayout(
                      context,
                      measurements,
                    );
                  } else {
                    return _buildMeasurementsWideLayout(context, measurements);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMeasurementsNarrowLayout(
    BuildContext context,
    Map<String, String> measurements,
  ) {
    final shirtMeasurements = <String, String>{};
    final pantMeasurements = <String, String>{};

    for (final entry in measurements.entries) {
      if (shirtMeasurementFields.contains(entry.key)) {
        shirtMeasurements[entry.key] = entry.value;
      } else if (pantMeasurementFields.contains(entry.key)) {
        pantMeasurements[entry.key] = entry.value;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (shirtMeasurements.isNotEmpty) ...[
          _buildMeasurementGroup(context, 'Shirt', shirtMeasurements),
          const SizedBox(height: 20),
          Divider(
            height: 1,
            thickness: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          const SizedBox(height: 20),
        ],
        if (pantMeasurements.isNotEmpty)
          _buildMeasurementGroup(context, 'Pant/Trouser', pantMeasurements),
      ],
    );
  }

  Widget _buildMeasurementsWideLayout(
    BuildContext context,
    Map<String, String> measurements,
  ) {
    final shirtMeasurements = <String, String>{};
    final pantMeasurements = <String, String>{};

    for (final entry in measurements.entries) {
      if (shirtMeasurementFields.contains(entry.key)) {
        shirtMeasurements[entry.key] = entry.value;
      } else if (pantMeasurementFields.contains(entry.key)) {
        pantMeasurements[entry.key] = entry.value;
      }
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (shirtMeasurements.isNotEmpty)
            Expanded(
              child: _buildMeasurementGroup(
                context,
                'Shirt',
                shirtMeasurements,
              ),
            ),
          if (shirtMeasurements.isNotEmpty && pantMeasurements.isNotEmpty) ...[
            const SizedBox(width: 20),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            const SizedBox(width: 20),
          ],
          if (pantMeasurements.isNotEmpty)
            Expanded(
              child: _buildMeasurementGroup(
                context,
                'Pant/Trouser',
                pantMeasurements,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMeasurementGroup(
    BuildContext context,
    String title,
    Map<String, String> measurements,
  ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 12),
        ...measurements.entries.map((entry) {
          final label = measurementLabels[entry.key] ?? entry.key;
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 110,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceVariant,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.outline.withOpacity(0.2),
                    ),
                  ),
                  child: Text(
                    entry.value,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );

  Widget _buildSyncStatusCard(models.Order order) {
    Color statusColor;
    String statusText;

    switch (order.syncStatus) {
      case 'synced':
        statusColor = Colors.green;
        statusText = 'Synced';
        break;
      case 'syncing':
        statusColor = Colors.orange;
        statusText = 'Syncing...';
        break;
      case 'failed':
        statusColor = Colors.red;
        statusText = 'Sync Failed';
        break;
      default:
        statusColor = Colors.grey;
        statusText = 'Pending Sync';
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.sync, color: statusColor),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sync Status: $statusText',
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (order.remoteId != null)
                    Text(
                      'ID: ${order.remoteId}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) =>
      SettingsService.formatDateTime(dateTime);

  void _editOrder(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => CreateOrderScreen(orderId: orderId),
      ),
    );
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    WidgetRef ref,
    String action,
    ValueNotifier<bool> isLoading,
    models.Order? order,
  ) async {
    switch (action) {
      case 'print_receipt':
        await _printReceipt(context, ref, order);
        break;
      case 'print_job_sheet':
        await _printJobSheet(context, ref, order);
        break;
      case 'mark_completed':
        await _markCompleted(context, ref, isLoading);
        break;
      case 'delete':
        await _deleteOrder(context, ref);
        break;
    }
  }

  Future<void> _printReceipt(
    BuildContext context,
    WidgetRef ref,
    models.Order? order,
  ) async {
    var orderToUse = order;
    if (orderToUse == null) {
      final orderData = await ref
          .read(ordersDaoProvider)
          .getOrderByIdWithGarments(orderId);
      if (orderData == null) return;
      orderToUse = orderData;
    }

    _showPrintOptions(context, ref, orderToUse.id, 'customer_receipt');
  }

  Future<void> _printJobSheet(
    BuildContext context,
    WidgetRef ref,
    models.Order? order,
  ) async {
    var orderToUse = order;
    if (orderToUse == null) {
      final orderData = await ref
          .read(ordersDaoProvider)
          .getOrderByIdWithGarments(orderId);
      if (orderData == null) return;
      orderToUse = orderData;
    }

    try {
      final garmentDetails = orderToUse.garments
          .map(GarmentDetail.fromModelGarment)
          .toList();

      final orderMeasurements =
          orderToUse.measurements != null && orderToUse.measurements!.isNotEmpty
          ? (jsonDecode(orderToUse.measurements!) as Map<String, dynamic>).map(
              (k, v) => MapEntry(k, v.toString()),
            )
          : <String, String>{};

      final orderDetail = OrderDetail.fromDatabaseOrder(
        orderToUse,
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
                duration: Duration(seconds: 2),
              ),
            );
          }
        } catch (printError) {
          // On Android/Windows, printing is handled by OS
          // Don't show error - assume OS is handling it
          if (kDebugMode) {
            print('Print delegated to OS: $printError');
          }
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error opening job sheet: $e')));
      }
    }
  }

  Future<void> _markCompleted(
    BuildContext context,
    WidgetRef ref,
    ValueNotifier<bool> isLoading,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark Order Completed'),
        content: const Text(
          'Are you sure you want to mark this order as completed?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Mark Completed'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      isLoading.value = true;
      try {
        await ref.read(orderServiceProvider).markOrderCompleted(orderId);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Order marked as completed')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error marking order as completed: $e')),
          );
        }
      } finally {
        isLoading.value = false;
      }
    }
  }

  Future<void> _deleteOrder(BuildContext context, WidgetRef ref) async {
    // Get order details for better user feedback
    final order = await ref.read(orderServiceProvider).getOrderById(orderId);
    if (order == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Order not found')));
      }
      return;
    }

    // Check if order has been synced and provide appropriate warning
    final isSynced = order.syncStatus == 'synced' && order.remoteId != null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Order'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to delete order "${order.orderNumber}"?',
            ),
            const SizedBox(height: 8),
            if (isSynced) ...[
              const Text(
                '⚠️ This order has been synced to the server.',
                style: TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                'It will be marked as deleted on the server and can be recovered within 7 days.',
              ),
            ] else ...[
              const Text(
                'ℹ️ This order has not been synced to the server yet.',
                style: TextStyle(
                  color: Colors.blue,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text('It will be permanently removed from local storage.'),
            ],
            // Attachment warning removed for simplification - can be re-added later
            const SizedBox(height: 8),
            const Text(
              'This action can be undone within 7 days by going to Settings > Recovery.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete Order'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      // Show loading indicator
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Deleting order...'),
            duration: Duration(seconds: 1),
          ),
        );
      }

      try {
        await ref.read(orderServiceProvider).deleteOrder(orderId);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isSynced
                    ? 'Order marked for deletion and will sync to server'
                    : 'Order deleted from local storage',
              ),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (context.mounted) {
          // Provide more specific error messages based on error type
          var errorMessage = 'Failed to delete order';

          if (e.toString().contains('already deleted')) {
            errorMessage = 'Order is already deleted';
          } else if (e.toString().contains('not found')) {
            errorMessage = 'Order not found';
          } else if (e.toString().contains('high-value') ||
              e.toString().contains('completed')) {
            errorMessage =
                'Cannot delete high-value or completed orders. Contact admin for assistance.';
          }

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '$errorMessage: ${e.toString().split(':').last.trim()}',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _showPrintOptions(
    BuildContext context,
    WidgetRef ref,
    String orderId,
    String printType,
  ) async {
    try {
      // Get order with garments
      final orderWithGarments = await ref
          .read(ordersDaoProvider)
          .getOrderByIdWithGarments(orderId);
      if (orderWithGarments == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Order not found')));
        }
        return;
      }

      // Get database order for measurements
      final dbOrder = await ref.read(ordersDaoProvider).getOrderById(orderId);
      if (dbOrder == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Order not found')));
        }
        return;
      }

      // Build garment details from model garments
      final garmentDetails = orderWithGarments.garments
          .map(GarmentDetail.fromModelGarment)
          .toList();

      // Create OrderDetail with Business Info from Settings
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
        if (printType == 'tailor_sheet') {
          // For job sheets: print directly without preview
          try {
            final printer = PdfPrinter();
            final pdfBytes = await JobSheetPrinter().generate(
              orderDetail,
              PdfPrinter.getConfiguredPageFormat(),
              logoPath: SettingsService.businessLogo,
            );

            try {
              await printer.printPdf(pdfBytes);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Job sheet sent to printer'),
                    backgroundColor: Colors.green,
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            } catch (printError) {
              // On Android/Windows, printing is handled by OS
              // Don't show error - assume OS is handling it
              if (kDebugMode) {
                print('Print delegated to OS: $printError');
              }
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Error generating job sheet: $e'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          }
        } else {
          // For customer receipts: show editable preview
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening print preview: $e')),
        );
      }
    }
  }

  Widget _buildReminderSection(WidgetRef ref, models.Order order) => Builder(
      builder: (context) => Card(
        elevation: UIConstants.elevationSm,
        shape: RoundedRectangleBorder(
          borderRadius: UIConstants.cardBorderRadius,
        ),
        child: Padding(
          padding: UIConstants.padding,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(UIConstants.spacingSm),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(UIConstants.radius),
                ),
                child: Icon(
                  Icons.notifications_outlined,
                  size: UIConstants.iconSizeSm,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: UIConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Delivery Reminder',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      order.reminderEnabled
                          ? 'Reminder is enabled'
                          : 'Reminder is disabled',
                      style: TextStyle(
                        fontSize: 12,
                        color: order.reminderEnabled
                            ? Colors.green
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                order.reminderEnabled
                    ? Icons.notifications_active
                    : Icons.notifications_off,
                color: order.reminderEnabled
                    ? Colors.green
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
}
