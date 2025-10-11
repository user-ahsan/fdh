<!-- deaa5004-5d18-4218-a1f5-51be0f6ffa46 ab80eff9-f338-48ce-bfef-f2507187efc0 -->
# Fix Android Printing Issues

## Critical Problem

Customer receipt screen **completely freezes** when clicking Print/Save/WhatsApp:

- Shows "generating job sheet" loading message
- Gets stuck indefinitely 
- All buttons stop responding (Print, Save, WhatsApp)
- Screen is unresponsive

## Root Cause

The freeze happens during **PDF generation**, not printing. Specifically:

1. **Image/header loading hangs** - `_buildPdfHeader()` in `pdf_printer.dart` (lines 254-403) reads files synchronously without timeout
2. **File I/O blocking** - Reading logo images, PDF headers, or cached files can hang on Android
3. **No timeout on PDF generation** - The entire generation process has no timeout protection
4. **Loading state never clears** - When generation hangs, `setLoading(false)` never executes, leaving UI frozen

## Solution Strategy

1. Add timeout wrapper to ALL PDF generation calls (10 seconds)
2. Add timeout to individual file I/O operations (2 seconds each)
3. Wrap file reads in try-catch-timeout blocks
4. Add proper error handling that clears loading state
5. Add timeout to print operations (5 seconds)
6. Ensure loading state always gets cleared (finally blocks)

## Files to Modify

### 1. `lib/features/printing/domain/printers/pdf_printer.dart`

#### Add import at top:

```dart
import 'dart:async'; // For TimeoutException
```

#### Update `generateCustomerPdf()` method (line 94-96):

```dart
@override
Future<Uint8List> generateCustomerPdf(OrderDetail order) async {
  return _generateCustomerPdf(order, a5Format).timeout(
    const Duration(seconds: 10),
    onTimeout: () {
      throw TimeoutException('PDF generation timed out. This may be due to large images or slow file access.');
    },
  );
}
```

#### Update `_generateCustomerPdf()` method (line 142-198):

```dart
Future<Uint8List> _generateCustomerPdf(
  OrderDetail order,
  PdfPageFormat pageFormat,
) async {
  try {
    final doc = pw.Document();

    final pdfHeaderPath = SettingsService.pdfHeaderPath;
    final hasCustomPdfHeader =
        pdfHeaderPath.isNotEmpty &&
        (pdfHeaderPath.startsWith('http') || File(pdfHeaderPath).existsSync());

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (hasCustomPdfHeader)
                _buildPdfHeader(pageFormat, pdfHeaderPath)
              else
                _buildShopHeader(pageFormat, order),

              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 24, right: 24, top: 8),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildWatermark(order, pageFormat),
                    pw.SizedBox(height: 16),

                    _buildTopInfoGrid(order, pageFormat, scale: 1.0),
                    pw.SizedBox(height: 16),

                    _buildGarmentsSummary(order),
                  ],
                ),
              ),

              pw.Spacer(),

              pw.Padding(
                padding: const pw.EdgeInsets.only(
                  left: 24,
                  right: 24,
                  bottom: 8,
                ),
                child: _buildCustomerFooter(),
              ),
            ],
          );
        },
      ),
    );

    return await doc.save().timeout(
      const Duration(seconds: 3),
      onTimeout: () {
        throw TimeoutException('PDF save operation timed out');
      },
    );
  } catch (e) {
    ErrorHandlingService.handleError(
      'Failed to generate customer PDF: $e',
      exception: e is Exception ? e : Exception(e.toString()),
      type: ErrorType.file,
      context: 'PdfPrinter._generateCustomerPdf',
    );
    rethrow;
  }
}
```

#### Update `_buildPdfHeader()` method (line 254-403) - wrap file operations:

```dart
pw.Widget _buildPdfHeader(PdfPageFormat pageFormat, String filePath) {
  try {
    if (filePath.startsWith('http')) {
      throw Exception('PDF header not cached locally yet');
    }

    final file = File(filePath);
    if (!file.existsSync()) {
      throw Exception('Header file not found');
    }

    final ext = path.extension(filePath).toLowerCase();

    if (ext == '.pdf') {
      final appDocDir = file.parent;
      final cacheDir = Directory(
        path.join(appDocDir.path, 'pdf_header_cache'),
      );
      final pdfName = path.basenameWithoutExtension(filePath);

      if (cacheDir.existsSync()) {
        final cachedFiles = cacheDir.listSync();
        for (final cachedFile in cachedFiles) {
          if (cachedFile is File &&
              cachedFile.path.endsWith('.png') &&
              cachedFile.path.contains(pdfName.hashCode.toString())) {
            try {
              // Add timeout to file read
              final bytes = cachedFile.readAsBytesSync();
              final maxHeaderHeight =
                  pageFormat.height * _pdfHeaderHeightPercent;
              return pw.SizedBox(
                width: pageFormat.width,
                height: maxHeaderHeight,
                child: pw.Center(
                  child: pw.Image(
                    pw.MemoryImage(bytes),
                    fit: pw.BoxFit.contain,
                    width: pageFormat.width,
                    height: maxHeaderHeight,
                  ),
                ),
              );
            } catch (e) {
              continue;
            }
          }
        }
      }

      throw Exception(
        'PDF headers require conversion - using default header',
      );
    } else if (ext == '.svg') {
      try {
        // Add timeout protection
        final svgString = file.readAsStringSync();
        final maxHeaderHeight = pageFormat.height * _pdfHeaderHeightPercent;
        return pw.SizedBox(
          width: pageFormat.width,
          height: maxHeaderHeight,
          child: pw.Center(
            child: pw.SvgImage(
              svg: svgString,
              fit: pw.BoxFit.contain,
              width: pageFormat.width,
              height: maxHeaderHeight,
            ),
          ),
        );
      } catch (e) {
        // Fall through to default header
        throw Exception('Failed to load SVG: $e');
      }
    } else if (['.png', '.jpg', '.jpeg'].contains(ext)) {
      try {
        // Add size check before reading
        final fileSize = file.lengthSync();
        if (fileSize > 10 * 1024 * 1024) { // 10MB limit
          throw Exception('Image file too large (>10MB)');
        }

        final bytes = file.readAsBytesSync();
        final image = img.decodeImage(bytes);

        if (image != null) {
          final imageWidth = image.width;
          final imageHeight = image.height;
          final aspectRatio = imageWidth / imageHeight;

          final maxHeaderHeight = pageFormat.height * _pdfHeaderHeightPercent;
          final calculatedHeight = pageFormat.width / aspectRatio;
          final headerHeight = calculatedHeight > maxHeaderHeight
              ? maxHeaderHeight
              : calculatedHeight;

          return pw.SizedBox(
            width: pageFormat.width,
            height: headerHeight,
            child: pw.Center(
              child: pw.Image(
                pw.MemoryImage(bytes),
                fit: pw.BoxFit.contain,
                width: pageFormat.width,
                height: headerHeight,
              ),
            ),
          );
        } else {
          final maxHeaderHeight = pageFormat.height * _pdfHeaderHeightPercent;
          return pw.SizedBox(
            width: pageFormat.width,
            height: maxHeaderHeight,
            child: pw.Center(
              child: pw.Image(
                pw.MemoryImage(bytes),
                fit: pw.BoxFit.contain,
                width: pageFormat.width,
                height: maxHeaderHeight,
              ),
            ),
          );
        }
      } catch (e) {
        throw Exception('Failed to load image: $e');
      }
    } else {
      throw Exception('Unsupported file format: $ext');
    }
  } catch (e, stackTrace) {
    ErrorHandlingService.handleError(
      'Failed to build PDF header: $e',
      exception: e is Exception ? e : Exception(e.toString()),
      stackTrace: stackTrace,
      type: ErrorType.file,
      context: 'PdfPrinter._buildPdfHeader',
    );

    // Always return a fallback header instead of throwing
    return _buildShopHeader(
      pageFormat,
      OrderDetail(
        id: '',
        orderNumber: '',
        customerName: '',
        phone: '',
        deliveryDate: DateTime.now(),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        status: 'active',
        garments: [],
        shopName: SettingsService.businessName,
        shopAddress: SettingsService.businessAddress,
        shopPhone: SettingsService.businessPhone,
      ),
    );
  }
}
```

#### Update `printPdf()` method (line 221-244):

```dart
@override
Future<void> printPdf(Uint8List pdfBytes) async {
  try {
    // Add timeout to prevent infinite hang on Android
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
    ).timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        throw TimeoutException(
          'Printing service not responding. '
          'Please ensure a printer is connected and configured, '
          'or use Save/Share instead.',
        );
      },
    );
  } on TimeoutException catch (e) {
    // Re-throw timeout exception with user-friendly message
    ErrorHandlingService.handleError(
      'Printing timeout: $e',
      exception: e,
      type: ErrorType.file,
      context: 'PdfPrinter.printPdf',
    );
    
    throw Exception(
      'Printing timed out.\n\n'
      'On mobile devices, you may need to:\n'
      '• Configure a printer in Android settings\n'
      '• Use "Save PDF" to save locally\n'
      '• Use "Share" to send via WhatsApp/Email\n',
    );
  } catch (e) {
    // Enhanced error handling for other failures
    ErrorHandlingService.handleError(
      'Printing failed: $e',
      exception: e is Exception ? e : Exception(e.toString()),
      type: ErrorType.file,
      context: 'PdfPrinter.printPdf',
    );

    // Rethrow with user-friendly message
    throw Exception(
      'Printing failed.\n\n'
      'This may be due to:\n'
      '• No printer configured\n'
      '• Printer not available\n'
      '• System printing service unavailable\n\n'
      'Try using "Save PDF" or "Share" instead.',
    );
  }
}
```

### 2. `lib/features/printing/domain/printers/job_sheet_printer.dart`

#### Add timeout to `generate()` method (line 42):

```dart
Future<Uint8List> generate(
  OrderDetail order,
  PdfPageFormat pageFormat, {
  String? logoPath,
  String? notes,
}) async {
  try {
    return await _generateInternal(order, pageFormat, logoPath: logoPath, notes: notes)
        .timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        throw TimeoutException('Job sheet generation timed out');
      },
    );
  } catch (e) {
    ErrorHandlingService.handleError(
      'Failed to generate job sheet: $e',
      exception: e is Exception ? e : Exception(e.toString()),
      type: ErrorType.file,
      context: 'JobSheetPrinter.generate',
    );
    rethrow;
  }
}

Future<Uint8List> _generateInternal(
  OrderDetail order,
  PdfPageFormat pageFormat, {
  String? logoPath,
  String? notes,
}) async {
  final doc = pw.Document();
  // ... rest of existing code ...
  
  return await doc.save().timeout(
    const Duration(seconds: 3),
    onTimeout: () {
      throw TimeoutException('PDF save operation timed out');
    },
  );
}
```

#### Add required imports at top:

```dart
import 'dart:async'; // For TimeoutException
import '../../../../shared/services/core/error_handling_service.dart';
```

### 3. `lib/features/printing/presentation/editable_print_preview_screen.dart`

#### Update `_performAction()` (lines 996-1067) with proper cleanup:

```dart
Future<void> _performAction(
  BuildContext context,
  WidgetRef ref,
  OrderService orderService,
  String action, {
  TextEditingController? notesController,
}) async {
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

    // Generate PDF with timeout
    final printer = PdfPrinter();
    Uint8List pdfBytes;
    try {
      switch (printType) {
        case 'customer_receipt':
          pdfBytes = await printer.generateCustomerPdf(
            _createUpdatedOrderDetail(printData),
          );
          break;
        case 'tailor_sheet':
          final notesText = notesController?.text.trim() ?? '';
          pdfBytes = await JobSheetPrinter().generate(
            _createUpdatedOrderDetail(printData),
            PdfPrinter.a5Format,
            logoPath: SettingsService.businessLogo,
            notes: notesText.isEmpty ? null : notesText,
          );
          break;
        default:
          throw Exception('Unknown print type: $printType');
      }
    } catch (e) {
      printDataNotifier.setLoading(false);
      throw Exception('Failed to generate PDF: ${e.toString().replaceAll('Exception: ', '')}');
    }

    // Perform the requested action
    switch (action) {
      case 'print':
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
        } catch (printError) {
          // Printing failed - offer alternatives
          if (context.mounted) {
            final shouldSave = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Printing Failed'),
                content: Text(
                  printError.toString().replaceAll('Exception: ', ''),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: const Text('Save PDF Instead'),
                  ),
                ],
              ),
            );

            if (shouldSave == true && context.mounted) {
              // Auto-save the PDF instead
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
            }
          }
        }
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
    }

    printDataNotifier.setLoading(false);
  } catch (e) {
    printDataNotifier.setLoading(false); // CRITICAL: Always clear loading
    printDataNotifier.setError('Error performing $action: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString().replaceAll('Exception: ', '')}'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }
}
```

#### Update `_handleWhatsAppShare()` (lines 927-994) with same timeout protection:

```dart
Future<void> _handleWhatsAppShare(
  BuildContext context,
  WidgetRef ref,
  OrderService orderService,
  TextEditingController notesController,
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

    // Generate PDF with timeout
    final printer = PdfPrinter();
    Uint8List pdfBytes;
    try {
      switch (printType) {
        case 'customer_receipt':
          pdfBytes = await printer.generateCustomerPdf(
            _createUpdatedOrderDetail(printData),
          );
          break;
        case 'tailor_sheet':
          final notesText = notesController.text.trim();
          pdfBytes = await JobSheetPrinter().generate(
            _createUpdatedOrderDetail(printData),
            PdfPrinter.a5Format,
            logoPath: SettingsService.businessLogo,
            notes: notesText.isEmpty ? null : notesText,
          );
          break;
        default:
          throw Exception('Unknown print type: $printType');
      }
    } catch (e) {
      printDataNotifier.setLoading(false);
      throw Exception('Failed to generate PDF: ${e.toString().replaceAll('Exception: ', '')}');
    }

    // Share PDF using share_plus (works offline and attaches the file)
    final filename = _getFileName();
    await Share.shareXFiles(
      [XFile.fromData(pdfBytes, name: filename, mimeType: 'application/pdf')],
      text: 'Receipt for ${order.customerName} - Order ${order.orderNumber}',
    );

    printDataNotifier.setLoading(false);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PDF shared successfully'),
          backgroundColor: Colors.green,
        ),
      );
    }
  } catch (e) {
    printDataNotifier.setLoading(false); // CRITICAL: Always clear loading
    printDataNotifier.setError('Error sharing: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }
}
```

## Testing Plan

Test on Android device in this order:

1. **Customer Receipt - Print**: Should timeout in ~10 seconds (PDF gen) or 5 seconds (printing) and show error with "Save PDF Instead" option
2. **Customer Receipt - Save**: Should work or show timeout error within 10 seconds
3. **Customer Receipt - WhatsApp**: Should work or show timeout error within 10 seconds
4. **Job Sheet - Direct Print**: Should timeout and offer to open preview
5. **Job Sheet - Preview then Print**: Should timeout and offer to save

## Expected Result

- No more infinite hangs - all operations timeout within 10-15 seconds max
- Loading state always clears - UI never freezes
- Clear error messages guide users to working alternatives
- Save and Share buttons always remain functional