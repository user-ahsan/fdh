import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'dart:typed_data';
import 'package:intl/intl.dart';
import '../../../../../shared/models/order_detail.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/constants/ui_constants.dart';
import '../../../../printing/domain/printers/pdf_printer.dart';
import '../../../../printing/domain/printers/job_sheet_printer.dart';

class JobSheetEditScreen extends HookConsumerWidget {
  final OrderDetail order;
  final String orderId;

  const JobSheetEditScreen({
    super.key,
    required this.order,
    required this.orderId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deliveryDateController = useTextEditingController(
      text: _formatDate(order.deliveryDate),
    );
    final deliveryDate = useState<DateTime>(order.deliveryDate);
    final jobSheetNotes = useState<String>('');
    final notesController = useTextEditingController();
    final deliveryDateFocusNode = useFocusNode();

    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        deliveryDateFocusNode.requestFocus();
        deliveryDateController.selection = TextSelection(
          baseOffset: 0,
          extentOffset: deliveryDateController.text.length,
        );
      });
      return null;
    }, []);

    final orderMeasurementsAsync = ref.watch(
      orderByIdProvider(orderId).select((order) {
        return order.when(
          data: (orderData) => orderData != null
              ? ref.read(ordersDaoProvider).decodeOrderMeasurements(orderData)
              : <String, String>{},
          loading: () => <String, String>{},
          error: (_, __) => <String, String>{},
        );
      }),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Job Sheet'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'Print Job Sheet',
            onPressed: () => _printJobSheet(
              context,
              deliveryDate.value,
              jobSheetNotes.value,
              orderMeasurementsAsync,
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: Container(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInfoSection(
                    context,
                    deliveryDateController,
                    deliveryDate,
                    deliveryDateFocusNode,
                  ),
                  const SizedBox(height: 24),
                  _buildGarmentsSection(),
                  const SizedBox(height: 24),
                  _buildMeasurementsSection(orderMeasurementsAsync, context),
                  const SizedBox(height: 24),
                  _buildPaymentSection(),
                  const SizedBox(height: 24),
                  _buildNotesSection(notesController, jobSheetNotes),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _printJobSheet(
          context,
          deliveryDate.value,
          jobSheetNotes.value,
          orderMeasurementsAsync,
        ),
        icon: const Icon(Icons.print),
        label: const Text('Print'),
      ),
    );
  }

  Widget _buildInfoSection(
    BuildContext context,
    TextEditingController deliveryDateController,
    ValueNotifier<DateTime> deliveryDate,
    FocusNode focusNode,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildReadOnlyField('Customer Name', order.customerName),
            const SizedBox(height: 12),
            _buildReadOnlyField('Order Number', order.orderNumber),
            const SizedBox(height: 12),
            TextField(
              controller: deliveryDateController,
              focusNode: focusNode,
              keyboardType: TextInputType.datetime,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9/\-\s]')),
                LengthLimitingTextInputFormatter(10),
              ],
              decoration: InputDecoration(
                labelText: 'Delivery Date (DD/MM/YYYY)',
                hintText: 'DD/MM/YYYY',
                border: const OutlineInputBorder(),
                helperText: 'Type date or tap calendar',
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (deliveryDateController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () {
                          deliveryDateController.clear();
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.calendar_today),
                      onPressed: () => _showDatePicker(
                        context,
                        deliveryDate,
                        deliveryDateController,
                      ),
                    ),
                  ],
                ),
              ),
              onChanged: (value) =>
                  _handleDateInput(value, deliveryDate, deliveryDateController),
              onSubmitted: (value) => _validateAndFormatDate(
                value,
                deliveryDate,
                deliveryDateController,
              ),
              onTap: () {
                if (deliveryDateController.text.isNotEmpty) {
                  deliveryDateController.selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: deliveryDateController.text.length,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReadOnlyField(String label, String value) {
    return Column(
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
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildGarmentsSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Garments:',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (order.garments.isEmpty)
              const Text('No garments')
            else
              ...order.garments.map((garment) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: Text(
                            '${garment.quantity}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue.shade700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          garment.displayName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildMeasurementsSection(
    Map<String, String> orderMeasurements,
    BuildContext context,
  ) {
    final allMeasurements = <String, String>{};

    allMeasurements.addAll(orderMeasurements);

    for (final garment in order.garments) {
      allMeasurements.addAll(garment.measurements);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Measurements:',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (allMeasurements.isEmpty)
              const Text('No measurements')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: allMeasurements.entries.map((entry) {
                  final value = entry.value;
                  final isNumeric = double.tryParse(value) != null;
                  final displayValue = isNumeric ? '$value"' : value;

                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Theme.of(
                          context,
                        ).colorScheme.outline.withOpacity(0.3),
                      ),
                    ),
                    child: Text(
                      '${entry.key}: $displayValue',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentSection() {
    final balance = order.total - order.paid;
    final paymentPercentage = order.total > 0
        ? ((order.paid / order.total) * 100).round()
        : 0;

    return Card(
      elevation: UIConstants.elevationSm,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.payments_outlined, size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Payment',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: paymentPercentage == 100
                        ? UIConstants.paymentPaid.withOpacity(0.1)
                        : paymentPercentage > 0
                        ? UIConstants.paymentPartial.withOpacity(0.1)
                        : UIConstants.paymentPending.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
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
                        ? 'Paid'
                        : paymentPercentage > 0
                        ? 'Partial'
                        : 'Pending',
                    style: TextStyle(
                      fontSize: 11,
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
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _buildPaymentField('Total', order.total)),
                const SizedBox(width: 16),
                Expanded(child: _buildPaymentField('Advance', order.paid)),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: balance > 0
                    ? UIConstants.paymentPending.withOpacity(0.05)
                    : UIConstants.paymentPaid.withOpacity(0.05),
                border: Border.all(
                  color: balance > 0
                      ? UIConstants.paymentPending.withOpacity(0.2)
                      : UIConstants.paymentPaid.withOpacity(0.2),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            balance > 0
                                ? Icons.pending_actions
                                : Icons.check_circle,
                            color: balance > 0
                                ? UIConstants.paymentPending
                                : UIConstants.paymentPaid,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Balance',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${SettingsService.currency} ${balance.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: balance > 0
                              ? UIConstants.paymentPending
                              : UIConstants.paymentPaid,
                        ),
                      ),
                    ],
                  ),
                  if (order.total > 0) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (order.paid / order.total).clamp(0.0, 1.0),
                        minHeight: 4,
                        backgroundColor: Colors.grey.shade300,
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

  Widget _buildPaymentField(String label, double value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${SettingsService.currency} ${value.toStringAsFixed(2)}',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildNotesSection(
    TextEditingController notesController,
    ValueNotifier<String> jobSheetNotes,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Notes:',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notesController,
              maxLines: null,
              minLines: 5,
              decoration: const InputDecoration(
                hintText: 'Add notes for the tailor...',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                jobSheetNotes.value = value;
              },
            ),
            const SizedBox(height: 8),
            Text(
              'These notes are for the job sheet only and will not be saved to the order.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return SettingsService.formatDate(date);
  }

  Future<void> _showDatePicker(
    BuildContext context,
    ValueNotifier<DateTime> deliveryDate,
    TextEditingController controller,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: deliveryDate.value,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      deliveryDate.value = picked;
      controller.text = _formatDate(picked);
    }
  }

  void _handleDateInput(
    String value,
    ValueNotifier<DateTime> deliveryDate,
    TextEditingController controller,
  ) {
    if (value.length == 8 && !value.contains('/')) {
      final day = value.substring(0, 2);
      final month = value.substring(2, 4);
      final year = value.substring(4, 8);
      final formatted = '$day/$month/$year';
      controller.value = controller.value.copyWith(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
      _tryParseDate(formatted, deliveryDate, controller);
    } else if (value.length == 10) {
      _tryParseDate(value, deliveryDate, controller);
    }
  }

  void _validateAndFormatDate(
    String value,
    ValueNotifier<DateTime> deliveryDate,
    TextEditingController controller,
  ) {
    if (value.isEmpty) return;
    _tryParseDate(value, deliveryDate, controller);
  }

  void _tryParseDate(
    String value,
    ValueNotifier<DateTime> deliveryDate,
    TextEditingController controller,
  ) {
    try {
      final formats = [
        DateFormat('dd/MM/yyyy'),
        DateFormat('dd-MM-yyyy'),
        DateFormat('dd MM yyyy'),
        DateFormat('ddMMyyyy'),
      ];

      for (final format in formats) {
        try {
          final parsed = format.parseStrict(value);
          deliveryDate.value = parsed;
          controller.text = _formatDate(parsed);
          return;
        } catch (_) {
          continue;
        }
      }
    } catch (_) {}
  }

  Future<void> _printJobSheet(
    BuildContext context,
    DateTime deliveryDate,
    String notes,
    Map<String, String> orderMeasurements,
  ) async {
    try {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Generating job sheet...')));

      final updatedOrder = OrderDetail(
        id: order.id,
        orderNumber: order.orderNumber,
        customerName: order.customerName,
        phone: order.phone,
        address: order.address,
        deliveryDate: deliveryDate,
        createdAt: order.createdAt,
        updatedAt: DateTime.now(),
        status: order.status,
        notes: notes.isNotEmpty ? notes : order.notes,
        garments: order.garments,
        shopName: order.shopName,
        shopAddress: order.shopAddress,
        shopPhone: order.shopPhone,
        paid: order.paid,
        orderMeasurements: orderMeasurements,
      );

      final printer = PdfPrinter();
      final Uint8List pdfBytes = await JobSheetPrinter().generate(
        updatedOrder,
        PdfPrinter.a5Format,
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error printing job sheet: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
