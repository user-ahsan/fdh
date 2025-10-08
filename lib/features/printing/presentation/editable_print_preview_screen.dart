import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/models/order.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/orders/order_service.dart';
import '../../../../shared/providers/providers.dart';
import '../domain/printers/pdf_printer.dart';
import '../domain/print_data_provider.dart';

class EditablePrintPreviewScreen extends HookConsumerWidget {
  final OrderDetail order;
  final String printType; // 'customer_receipt' or 'tailor_sheet'

  const EditablePrintPreviewScreen({
    super.key,
    required this.order,
    required this.printType,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printData = ref.watch(printDataProvider);
    final printDataNotifier = ref.read(printDataProvider.notifier);
    final orderService = ref.read(orderServiceProvider);

    // Initialize with order data on first build
    useEffect(() {
      printDataNotifier.initializeWithOrder(order);
      return null;
    }, []);

    return Scaffold(
      appBar: AppBar(
        title: Text(_getTitle()),
        actions: [
          if (printData.garments.isNotEmpty) ...[
            IconButton(
              icon: const Icon(Icons.print),
              onPressed: () => _handlePrint(context, ref, orderService),
              tooltip: 'Print',
            ),
            IconButton(
              icon: const Icon(Icons.save),
              onPressed: () => _handleSave(context, ref, orderService),
              tooltip: 'Save',
            ),
            IconButton(
              icon: const Icon(Icons.share),
              onPressed: () => _handleShare(context, ref, orderService),
              tooltip: 'Share',
            ),
          ],
        ],
      ),
      body: _buildBody(
        context,
        printData,
        printDataNotifier,
        orderService,
        ref,
      ),
    );
  }

  String _getTitle() {
    switch (printType) {
      case 'customer_receipt':
        return 'Customer Receipt Preview';
      case 'tailor_sheet':
        return 'Tailor Job Sheet Preview';
      default:
        return 'Print Preview';
    }
  }

  Widget _buildBody(
    BuildContext context,
    PrintDataState printData,
    PrintDataNotifier printDataNotifier,
    OrderService orderService,
    WidgetRef ref,
  ) {
    if (printData.isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading...'),
          ],
        ),
      );
    }

    if (printData.error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text('Error', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              printData.error!,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => printDataNotifier.clearError(),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // Editable table
        Expanded(child: _buildEditableTable(printData, printDataNotifier)),
        // Action buttons
        _buildActionButtons(context, printData, orderService, ref),
      ],
    );
  }

  Widget _buildEditableTable(
    PrintDataState printData,
    PrintDataNotifier printDataNotifier,
  ) {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          // Table header
          _buildTableHeader(),
          // Table rows
          Expanded(
            child: ListView.builder(
              itemCount: printData.garments.length,
              itemBuilder: (context, index) {
                final garment = printData.garments[index];
                return _buildTableRow(garment, printDataNotifier);
              },
            ),
          ),
          // Summary section
          _buildSummarySection(printData, printDataNotifier),
        ],
      ),
    );
  }

  Widget _buildTableHeader() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: Colors.grey,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(8),
          topRight: Radius.circular(8),
        ),
      ),
      child: const Row(
        children: [
          Expanded(
            flex: 1,
            child: Text(
              'QT',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              'ITEM',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'RATE (per garment)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Sub-Total',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableRow(
    EditableGarmentItem garment,
    PrintDataNotifier printDataNotifier,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey[300]!)),
      ),
      child: Row(
        children: [
          // Quantity (fixed)
          Expanded(
            flex: 1,
            child: Text(
              garment.quantity.toString(),
              style: const TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
          // Item name (fixed)
          Expanded(
            flex: 3,
            child: Text(
              garment.displayName,
              style: const TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
          // Rate (editable)
          Expanded(
            flex: 2,
            child: TextFormField(
              initialValue: garment.rate.toString(),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                isDense: true,
              ),
              onChanged: (value) {
                final rate = double.tryParse(value) ?? 0.0;
                printDataNotifier.updateGarmentRate(garment.id, rate);
              },
            ),
          ),
          // Sub-total (calculated)
          Expanded(
            flex: 2,
            child: Text(
              garment.subTotal.toStringAsFixed(2),
              style: const TextStyle(fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummarySection(
    PrintDataState printData,
    PrintDataNotifier printDataNotifier,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(8),
          bottomRight: Radius.circular(8),
        ),
      ),
      child: Column(
        children: [
          // Total row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'TOTAL',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              Text(
                printData.total.toStringAsFixed(2),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Advanced row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'ADVANCED',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              SizedBox(
                width: 120,
                child: TextFormField(
                  initialValue: printData.advanced.toString(),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                  ],
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    isDense: true,
                  ),
                  onChanged: (value) {
                    final advanced = double.tryParse(value) ?? 0.0;
                    printDataNotifier.updateAdvanced(advanced);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Balance row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'BALANCE',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              Text(
                printData.balance.toStringAsFixed(2),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: printData.balance < 0 ? Colors.red : Colors.black,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    PrintDataState printData,
    OrderService orderService,
    WidgetRef ref,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _handlePrint(context, ref, orderService),
              icon: const Icon(Icons.print),
              label: const Text('Print'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _handleSave(context, ref, orderService),
              icon: const Icon(Icons.save),
              label: const Text('Save'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _handleShare(context, ref, orderService),
              icon: const Icon(Icons.share),
              label: const Text('Share'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePrint(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
  ) async {
    await _performAction(context, ref, orderService, 'print');
  }

  Future<void> _handleSave(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
  ) async {
    await _performAction(context, ref, orderService, 'save');
  }

  Future<void> _handleShare(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
  ) async {
    await _performAction(context, ref, orderService, 'share');
  }

  Future<void> _performAction(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
    String action,
  ) async {
    final printDataNotifier = ref.read(printDataProvider.notifier);
    final printData = ref.read(printDataProvider);

    // Validate inputs
    if (!printDataNotifier.validateInputs()) {
      return;
    }

    try {
      printDataNotifier.setLoading(true);

      // Update order in database
      await _updateOrderInDatabase(orderService, printData);

      // Generate PDF
      final printer = PdfPrinter();
      Uint8List pdfBytes;
      switch (printType) {
        case 'customer_receipt':
          pdfBytes = await printer.generateCustomerPdf(
            _createUpdatedOrderDetail(printData),
          );
          break;
        case 'tailor_sheet':
          pdfBytes = await printer.generateTailorPdf(
            _createUpdatedOrderDetail(printData),
          );
          break;
        default:
          throw Exception('Unknown print type: $printType');
      }

      // Perform the requested action
      switch (action) {
        case 'print':
          await printer.printPdf(pdfBytes);
          break;
        case 'save':
          final filename = _getFileName();
          final filePath = await printer.savePdfToFile(pdfBytes, filename);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('PDF saved to: $filePath'),
                backgroundColor: Colors.green,
              ),
            );
          }
          break;
        case 'share':
          await Share.shareXFiles([
            XFile.fromData(pdfBytes, name: _getFileName()),
          ], text: 'Order ${order.orderNumber}');
          break;
      }

      printDataNotifier.setLoading(false);
    } catch (e) {
      printDataNotifier.setError('Error performing $action: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _updateOrderInDatabase(
    OrderService orderService,
    PrintDataState printData,
  ) async {
    // Convert editable garments back to regular garments
    final updatedGarments = printData.garments.map((editableGarment) {
      return Garment.create(
        orderId: order.id,
        type: GarmentType.fromString(editableGarment.type),
        quantity: editableGarment.quantity,
        rate: editableGarment.rate,
        notes: editableGarment.notes,
      );
    }).toList();

    // Update the order
    await orderService.updateOrder(
      orderId: order.id,
      customerName: order.customerName,
      phone: order.phone,
      address: order.address,
      deliveryDate: order.deliveryDate,
      notes: order.notes,
      total: printData.total,
      paid: printData.advanced,
      garments: updatedGarments,
    );
  }

  OrderDetail _createUpdatedOrderDetail(PrintDataState printData) {
    final updatedGarments = printData.garments.map((editableGarment) {
      return GarmentDetail(
        id: editableGarment.id,
        type: editableGarment.type,
        displayName: editableGarment.displayName,
        quantity: editableGarment.quantity,
        rate: editableGarment.rate,
        notes: editableGarment.notes,
        measurements:
            const {}, // Will be populated from original order if needed
      );
    }).toList();

    return OrderDetail(
      id: order.id,
      orderNumber: order.orderNumber,
      customerName: order.customerName,
      phone: order.phone,
      address: order.address,
      deliveryDate: order.deliveryDate,
      createdAt: order.createdAt,
      updatedAt: DateTime.now(),
      status: order.status,
      notes: order.notes,
      garments: updatedGarments,
      shopName: order.shopName,
      shopAddress: order.shopAddress,
      shopPhone: order.shopPhone,
      paid: printData.advanced,
    );
  }

  String _getFileName() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    switch (printType) {
      case 'customer_receipt':
        return 'receipt_${order.orderNumber}_$timestamp.pdf';
      case 'tailor_sheet':
        return 'tailor_sheet_${order.orderNumber}_$timestamp.pdf';
      default:
        return 'order_${order.orderNumber}_$timestamp.pdf';
    }
  }
}
