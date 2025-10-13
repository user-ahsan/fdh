import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../../../shared/models/order_detail.dart';
import '../../../shared/services/core/settings_service.dart';
import '../domain/printers/pdf_printer.dart';
import '../domain/printers/printer_interface.dart';
import '../domain/printers/job_sheet_printer.dart';

class PrintPreviewScreen extends HookConsumerWidget {
  final OrderDetail order;
  final String printType; // 'customer_receipt' or 'tailor_sheet'

  const PrintPreviewScreen({
    super.key,
    required this.order,
    required this.printType,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printer = useMemoized(() => PdfPrinter(), []);
    final pdfBytes = useState<Uint8List?>(null);
    final isLoading = useState(true);
    final error = useState<String?>(null);

    useEffect(() {
      _generatePdf(printer, pdfBytes, isLoading, error);
      return null;
    }, []);

    return Scaffold(
      appBar: AppBar(title: Text(_getTitle())),
      body: Column(
        children: [
          Expanded(
            child: _buildBody(
              context,
              pdfBytes.value,
              isLoading.value,
              error.value,
            ),
          ),
          if (pdfBytes.value != null)
            SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _printPdf(context, printer, pdfBytes.value!),
                        icon: const Icon(Icons.print),
                        label: const Text('Print'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _savePdf(context, printer, pdfBytes.value!),
                        icon: const Icon(Icons.save),
                        label: const Text('Save'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _sharePdf(context, pdfBytes.value!),
                        icon: const Icon(Icons.share),
                        label: const Text('Share'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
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
    Uint8List? pdfBytes,
    bool isLoading,
    String? error,
  ) {
    if (isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Generating PDF...'),
          ],
        ),
      );
    }

    if (error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              'Error generating PDF',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              error,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Go Back'),
            ),
          ],
        ),
      );
    }

    if (pdfBytes == null) {
      return const Center(child: Text('No PDF data available'));
    }

    return Column(
      children: [
        // PDF preview
        Expanded(
          child: PdfPreview(
            build: (format) => pdfBytes,
            allowPrinting: true,
            allowSharing: true,
            canChangePageFormat: false,
            canChangeOrientation: false,
            canDebug: false,
            pdfFileName: _getFileName(),
          ),
        ),
      ],
    );
  }

  Future<void> _generatePdf(
    PrinterInterface printer,
    ValueNotifier<Uint8List?> pdfBytes,
    ValueNotifier<bool> isLoading,
    ValueNotifier<String?> error,
  ) async {
    try {
      isLoading.value = true;
      error.value = null;

      Uint8List bytes;
      switch (printType) {
        case 'customer_receipt':
          bytes = await printer.generateCustomerPdf(order);
          break;
        case 'tailor_sheet':
          // Route to dedicated JobSheetPrinter for generation
          bytes = await JobSheetPrinter().generate(
            order,
            PdfPrinter.getConfiguredPageFormat(),
            logoPath: SettingsService.businessLogo,
          );
          break;
        default:
          throw Exception('Unknown print type: $printType');
      }

      pdfBytes.value = bytes;
    } catch (e) {
      error.value = e.toString();
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _printPdf(
    BuildContext context,
    PrinterInterface printer,
    Uint8List pdfBytes,
  ) async {
    try {
      await printer.printPdf(pdfBytes);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sent to printer successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  Future<void> _savePdf(
    BuildContext context,
    PrinterInterface printer,
    Uint8List pdfBytes,
  ) async {
    try {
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
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving PDF: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _sharePdf(BuildContext context, Uint8List pdfBytes) async {
    try {
      final filename = _getFileName();
      await Share.shareXFiles([
        XFile.fromData(pdfBytes, name: filename, mimeType: 'application/pdf'),
      ], text: 'Order ${order.orderNumber} - ${_getTitle()}');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error sharing PDF: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _getFileName() {
    // Sanitize customer name for filename
    final sanitizedCustomerName = order.customerName
        .replaceAll(
          RegExp(r'[<>:"/\\|?*]'),
          '',
        ) // Remove invalid filename chars
        .replaceAll(' ', '-') // Replace spaces with hyphens
        .trim();

    switch (printType) {
      case 'customer_receipt':
        return '${sanitizedCustomerName}-${order.orderNumber}-receipt.pdf';
      case 'tailor_sheet':
        return '${sanitizedCustomerName}-${order.orderNumber}-jobsheet.pdf';
      default:
        return '${sanitizedCustomerName}-${order.orderNumber}.pdf';
    }
  }
}
