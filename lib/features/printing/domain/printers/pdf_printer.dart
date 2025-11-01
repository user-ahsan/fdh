import 'dart:io';
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:image/image.dart' as img;
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/error_handling_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import 'printer_interface.dart';
import 'job_sheet_printer.dart';

/// PDF printer implementation using pdf and printing packages
class PdfPrinter implements PrinterInterface {
  static const String _shopName = 'DulhaHouse';
  static const String _shopAddress = '123 Fashion Street, City Center';
  static const String _shopPhone = '+1 (555) 123-4567';

  /// PDF header height percentage (10-30% range, default 20%)
  static const double _pdfHeaderHeightPercent = 0.20;

  /// Clamp helper for doubles
  double _clampDouble(double value, double min, double max) {
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }

  /// Returns the fixed header height used across all header variants
  double _headerHeight(PdfPageFormat pageFormat) =>
      pageFormat.height * _pdfHeaderHeightPercent;

  // Job-sheet-specific height estimations moved into JobSheetPrinter

  /// Convert millimeters to PDF points
  /// 1 mm = 2.8346456693 PDF points (72 DPI)
  static double mmToPdfPoints(double mm) => mm * 2.8346456693;

  /// Convert inches to PDF points
  /// 1 inch = 72 PDF points (72 DPI)
  static double inchesToPdfPoints(double inches) => inches * 72.0;

  /// Thermal roll page format (80mm width)
  static final PdfPageFormat thermal80mm = PdfPageFormat(
    mmToPdfPoints(80),
    PdfPageFormat.a4.height,
    marginAll: mmToPdfPoints(5),
  );

  /// A4 page format for desktop printing with proper margins
  static final PdfPageFormat a4Format = PdfPageFormat(
    PdfPageFormat.a4.width,
    PdfPageFormat.a4.height,
    marginAll: 1.5 * PdfPageFormat.cm,
  );

  /// A5 page format for customer receipt
  static final PdfPageFormat a5Format = PdfPageFormat(
    PdfPageFormat.a5.width,
    PdfPageFormat.a5.height,
    marginAll: mmToPdfPoints(3),
  );

  /// Letter page format (8.5" x 11")
  static final PdfPageFormat letterFormat = PdfPageFormat(
    inchesToPdfPoints(8.5),
    inchesToPdfPoints(11),
    marginAll: 1.5 * PdfPageFormat.cm,
  );

  /// Legal page format (8.5" x 14")
  static final PdfPageFormat legalFormat = PdfPageFormat(
    inchesToPdfPoints(8.5),
    inchesToPdfPoints(14),
    marginAll: 1.5 * PdfPageFormat.cm,
  );

  /// Create custom page format from dimensions in inches
  static PdfPageFormat customFormat(
    double widthInches,
    double heightInches, {
    double marginInches = 0.3,
  }) {
    return PdfPageFormat(
      inchesToPdfPoints(widthInches),
      inchesToPdfPoints(heightInches),
      marginAll: inchesToPdfPoints(marginInches),
    );
  }

  /// Get page format based on user settings
  static PdfPageFormat getConfiguredPageFormat() {
    final type = SettingsService.printPageSizeType;

    DetailedLogger.info(
      '📄 Getting configured page format',
      metadata: {'type': type},
    );

    switch (type) {
      case 'a4':
        DetailedLogger.info(
          'Using A4 format: ${PdfPageFormat.a4.width}x${PdfPageFormat.a4.height} points',
        );
        return a4Format;
      case 'a5':
        DetailedLogger.info(
          'Using A5 format: ${PdfPageFormat.a5.width}x${PdfPageFormat.a5.height} points',
        );
        return a5Format;
      case 'letter':
        DetailedLogger.info(
          'Using Letter format: ${letterFormat.width}x${letterFormat.height} points',
        );
        return letterFormat;
      case 'legal':
        DetailedLogger.info(
          'Using Legal format: ${legalFormat.width}x${legalFormat.height} points',
        );
        return legalFormat;
      case 'custom':
        final width = SettingsService.printCustomWidth;
        final height = SettingsService.printCustomHeight;
        final unit = SettingsService.printCustomUnit;

        DetailedLogger.info(
          'Using custom page size',
          metadata: {'width': width, 'height': height, 'unit': unit},
        );

        // Convert to inches based on unit
        double widthInches, heightInches;
        if (unit == 'mm') {
          widthInches = width / 25.4;
          heightInches = height / 25.4;
          DetailedLogger.info(
            'Converted from mm to inches: ${widthInches}" x ${heightInches}"',
          );
        } else if (unit == 'cm') {
          widthInches = width / 2.54;
          heightInches = height / 2.54;
          DetailedLogger.info(
            'Converted from cm to inches: ${widthInches}" x ${heightInches}"',
          );
        } else {
          widthInches = width;
          heightInches = height;
          DetailedLogger.info(
            'Using inches directly: ${widthInches}" x ${heightInches}"',
          );
        }

        final format = customFormat(widthInches, heightInches);
        DetailedLogger.success(
          'Created custom format: ${format.width}x${format.height} points with ${format.marginLeft * 4} points total margin',
        );
        return format;
      default:
        DetailedLogger.warning(
          'Unknown page size type, falling back to A5',
          metadata: {'type': type},
        );
        return a5Format; // fallback
    }
  }

  @override
  Future<Uint8List> generateCustomerPdf(OrderDetail order) async {
    return _generateCustomerPdf(order, getConfiguredPageFormat()).timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        throw TimeoutException(
          'PDF generation timed out. This may be due to large images or slow file access.',
        );
      },
    );
  }

  /// Configurable watermark for receipts
  pw.Widget _buildWatermark(OrderDetail order, PdfPageFormat pageFormat) {
    // Check if watermark is enabled for receipts
    if (!SettingsService.receiptWatermarkEnabled) {
      return pw.SizedBox();
    }

    final watermarkText = SettingsService.receiptWatermarkText.isEmpty
        ? (order.shopName ?? SettingsService.businessName)
        : SettingsService.receiptWatermarkText;

    if (watermarkText.isEmpty) return pw.SizedBox();

    final opacity = SettingsService.receiptWatermarkOpacity.clamp(0.01, 1.0);

    return pw.Container(
      alignment: pw.Alignment.center,
      height: 0, // occupy no height in layout stack
      child: pw.Stack(
        children: [
          pw.Positioned(
            left: 0,
            right: 0,
            top: _clampDouble(pageFormat.height * 0.45, 120, 220),
            child: pw.Center(
              child: pw.Opacity(
                opacity: opacity,
                child: pw.Transform.rotate(
                  angle: -0.5,
                  child: pw.Text(
                    watermarkText,
                    style: pw.TextStyle(
                      fontSize: 72,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Generate customer PDF with specific page format
  Future<Uint8List> generateCustomerPdfWithFormat(
    OrderDetail order,
    PdfPageFormat pageFormat,
  ) async {
    return _generateCustomerPdf(order, pageFormat);
  }

  Future<Uint8List> _generateCustomerPdf(
    OrderDetail order,
    PdfPageFormat pageFormat,
  ) async {
    try {
      DetailedLogger.info(
        '🎨 Starting customer PDF generation',
        metadata: {
          'orderId': order.id,
          'orderNumber': order.orderNumber,
          'customerName': order.customerName,
        },
      );

      final doc = pw.Document();

      final pdfHeaderPath = SettingsService.pdfHeaderPath;
      final hasCustomPdfHeader =
          pdfHeaderPath.isNotEmpty &&
          (pdfHeaderPath.startsWith('http') ||
              File(pdfHeaderPath).existsSync());

      // Calculate scale factor based on page size
      final double paperScale = _calculateScaleFactor(pageFormat);

      DetailedLogger.info(
        '📏 Page format calculated',
        metadata: {
          'widthPoints': pageFormat.width,
          'heightPoints': pageFormat.height,
          'marginPoints': pageFormat.marginLeft * 4,
          'scaleFactor': paperScale.toStringAsFixed(3),
          'hasCustomHeader': hasCustomPdfHeader,
        },
      );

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
                  _buildShopHeader(pageFormat, order, scale: paperScale),

                pw.Padding(
                  padding: pw.EdgeInsets.only(
                    left: 24 * paperScale,
                    right: 24 * paperScale,
                    top: 8 * paperScale,
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildWatermark(order, pageFormat),
                      pw.SizedBox(height: 16 * paperScale),

                      _buildTopInfoGrid(order, pageFormat, scale: paperScale),
                      pw.SizedBox(height: 16 * paperScale),

                      _buildGarmentsSummary(order, scale: paperScale),
                    ],
                  ),
                ),

                pw.Spacer(),

                pw.Padding(
                  padding: pw.EdgeInsets.only(
                    left: 24 * paperScale,
                    right: 24 * paperScale,
                    bottom: 8 * paperScale,
                  ),
                  child: _buildCustomerFooter(paperScale),
                ),
              ],
            );
          },
        ),
      );

      final bytes = await doc.save().timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          throw TimeoutException('PDF save operation timed out');
        },
      );

      DetailedLogger.success(
        '✅ Customer PDF generated successfully',
        metadata: {
          'sizeBytes': bytes.length,
          'sizeKB': (bytes.length / 1024).toStringAsFixed(2),
        },
      );

      return bytes;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to generate customer PDF: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        type: ErrorType.file,
        context: 'PdfPrinter._generateCustomerPdf',
      );
      DetailedLogger.error(
        '❌ Customer PDF generation failed',
        metadata: {'error': e.toString(), 'orderId': order.id},
      );
      rethrow;
    }
  }

  @override
  Future<Uint8List> generateTailorPdf(OrderDetail order) async {
    // Delegate to dedicated JobSheetPrinter for clearer separation
    final js = JobSheetPrinter();
    return js.generate(order, a5Format, logoPath: SettingsService.businessLogo);
  }

  /// Generate tailor PDF with specific page format
  Future<Uint8List> generateTailorPdfWithFormat(
    OrderDetail order,
    PdfPageFormat pageFormat,
  ) async {
    final js = JobSheetPrinter();
    return js.generate(
      order,
      pageFormat,
      logoPath: SettingsService.businessLogo,
    );
  }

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

  @override
  Future<String> savePdfToFile(Uint8List pdfBytes, String filename) async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File(path.join(directory.path, filename));
    await file.writeAsBytes(pdfBytes);
    return file.path;
  }

  /// Build PDF header from uploaded file (supports PNG, JPG, SVG, PDF)
  /// Renders edge-to-edge (full width, no margins)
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
          throw Exception('Failed to load SVG: $e');
        }
      } else if (['.png', '.jpg', '.jpeg'].contains(ext)) {
        try {
          // Add size check before reading
          final fileSize = file.lengthSync();
          if (fileSize > 10 * 1024 * 1024) {
            // 10MB limit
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

  /// Build shop header section (no logo for customer receipts)
  pw.Widget _buildShopHeader(
    PdfPageFormat pageFormat,
    OrderDetail order, {
    double scale = 1.0,
  }) {
    final isThermal = pageFormat.width < 300; // Thermal format check
    // Customer receipts don't include logos
    final businessName = order.shopName ?? SettingsService.businessName;
    final businessAddress =
        order.shopAddress ??
        (SettingsService.businessAddress.isNotEmpty
            ? SettingsService.businessAddress
            : null);
    final businessPhone =
        order.shopPhone ??
        (SettingsService.businessPhone.isNotEmpty
            ? SettingsService.businessPhone
            : null);

    final headerHeight = _headerHeight(pageFormat);
    final content = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        // Customer receipts don't include logos - just empty space
        pw.SizedBox(
          width: (isThermal ? 36 : 56) * scale,
          height: (isThermal ? 36 : 56) * scale,
        ),
        pw.SizedBox(width: 12 * scale),
        pw.Expanded(
          child: pw.Column(
            mainAxisSize: pw.MainAxisSize.min,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                businessName.isNotEmpty ? businessName : _shopName,
                style: pw.TextStyle(
                  fontSize: (isThermal ? 14 : 18) * scale,
                  fontWeight: pw.FontWeight.bold,
                ),
                textAlign: pw.TextAlign.center,
              ),
              if (!isThermal) ...[
                pw.SizedBox(height: 2 * scale),
                pw.Text(
                  businessAddress ?? _shopAddress,
                  style: pw.TextStyle(fontSize: 10 * scale),
                  textAlign: pw.TextAlign.center,
                ),
                pw.Text(
                  businessPhone ?? _shopPhone,
                  style: pw.TextStyle(fontSize: 10 * scale),
                  textAlign: pw.TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ],
    );

    return pw.SizedBox(
      width: pageFormat.width,
      height: headerHeight,
      child: pw.Container(
        padding: pw.EdgeInsets.all(8 * scale),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.black, width: 1),
        ),
        child: content,
      ),
    );
  }

  /// Top info grid combining order/customer/dates per requested layout
  pw.Widget _buildTopInfoGrid(
    OrderDetail order,
    PdfPageFormat pageFormat, {
    double scale = 1.0,
  }) {
    // Left: order number, customer name (larger), phone
    // Right: order date, delivery date
    final double rightColWidth = _clampDouble(
      pageFormat.width * 0.28,
      120,
      180,
    );
    final double titleSize = 12 * scale;
    final double nameSize = 16 * scale;
    final double smallGap = 4 * scale;
    final double medGap = 6 * scale;
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Order: ${order.orderNumber}',
                style: pw.TextStyle(
                  fontSize: titleSize,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: medGap),
              pw.Text(
                order.customerName,
                style: pw.TextStyle(
                  fontSize: nameSize,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: smallGap),
              if (order.phone.isNotEmpty)
                pw.Text(
                  'Phone: ${order.phone}',
                  style: pw.TextStyle(fontSize: titleSize),
                ),
            ],
          ),
        ),
        pw.SizedBox(width: 12 * scale),
        pw.SizedBox(
          width: rightColWidth,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Order Date: ${_formatDate(order.createdAt)}',
                style: pw.TextStyle(fontSize: titleSize),
              ),
              pw.SizedBox(height: smallGap),
              pw.Text(
                'Delivery Date: ${_formatDate(order.deliveryDate)}',
                style: pw.TextStyle(
                  fontSize: titleSize,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Build garments summary (for customer receipt - no measurements)
  pw.Widget _buildGarmentsSummary(OrderDetail order, {double scale = 1.0}) {
    // Calculate totals
    double total = 0.0;
    for (final garment in order.garments) {
      total += garment.quantity * garment.rate;
    }

    final advanced = order.paid;
    final balance = total - advanced;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Table header
        pw.Container(
          padding: pw.EdgeInsets.all(8 * scale),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey300,
            border: pw.Border.all(color: PdfColors.black),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                flex: 1,
                child: pw.Text(
                  'QT',
                  style: pw.TextStyle(
                    fontSize: 10 * scale,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.center,
                  overflow: pw.TextOverflow.clip,
                ),
              ),
              pw.Expanded(
                flex: 4,
                child: pw.Text(
                  'ITEM',
                  style: pw.TextStyle(
                    fontSize: 10 * scale,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.center,
                  overflow: pw.TextOverflow.clip,
                ),
              ),
              pw.Expanded(
                flex: 2,
                child: pw.Text(
                  'RATE',
                  style: pw.TextStyle(
                    fontSize: 10 * scale,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.right,
                  overflow: pw.TextOverflow.clip,
                ),
              ),
              pw.Expanded(
                flex: 3,
                child: pw.Text(
                  'Sub-Total',
                  style: pw.TextStyle(
                    fontSize: 10 * scale,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.right,
                  overflow: pw.TextOverflow.clip,
                ),
              ),
            ],
          ),
        ),
        // Table rows
        ...order.garments.map((garment) {
          final subTotal = garment.quantity * garment.rate;
          return pw.Container(
            padding: pw.EdgeInsets.all(8 * scale),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.grey300),
              ),
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  flex: 1,
                  child: pw.Text(
                    garment.quantity.toString(),
                    style: pw.TextStyle(fontSize: 10 * scale),
                    textAlign: pw.TextAlign.center,
                    overflow: pw.TextOverflow.clip,
                  ),
                ),
                pw.Expanded(
                  flex: 4,
                  child: pw.Text(
                    garment.displayName,
                    style: pw.TextStyle(fontSize: 10 * scale),
                    textAlign: pw.TextAlign.center,
                    overflow: pw.TextOverflow.clip,
                    maxLines: 2,
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Text(
                    garment.rate.toInt().toString(),
                    style: pw.TextStyle(fontSize: 10 * scale),
                    textAlign: pw.TextAlign.right,
                    overflow: pw.TextOverflow.clip,
                  ),
                ),
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    subTotal.toInt().toString(),
                    style: pw.TextStyle(fontSize: 10 * scale),
                    textAlign: pw.TextAlign.right,
                    overflow: pw.TextOverflow.clip,
                  ),
                ),
              ],
            ),
          );
        }),
        // Summary section
        pw.Container(
          padding: pw.EdgeInsets.all(12 * scale),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey100,
            border: pw.Border.all(color: PdfColors.black),
          ),
          child: pw.Column(
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'TOTAL',
                    style: pw.TextStyle(
                      fontSize: 12 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    total.toInt().toString(),
                    style: pw.TextStyle(
                      fontSize: 12 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 8 * scale),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'ADVANCED',
                    style: pw.TextStyle(
                      fontSize: 12 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    advanced.toInt().toString(),
                    style: pw.TextStyle(
                      fontSize: 12 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 8 * scale),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'BALANCE',
                    style: pw.TextStyle(
                      fontSize: 12 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    balance.toInt().toString(),
                    style: pw.TextStyle(
                      fontSize: 12 * scale,
                      fontWeight: pw.FontWeight.bold,
                      color: balance < 0 ? PdfColors.red : PdfColors.black,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Job-sheet-specific pills moved into JobSheetPrinter

  // Job-sheet-specific pills moved into JobSheetPrinter

  // Job-sheet-specific notes moved into JobSheetPrinter

  /// Build customer footer
  pw.Widget _buildCustomerFooter([double scale = 1.0]) {
    return pw.Container(
      padding: pw.EdgeInsets.all(8 * scale),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 1),
      ),
      child: pw.Text(
        'Please keep this receipt for pickup.\nThank you for your business!',
        style: pw.TextStyle(fontSize: 10 * scale),
        textAlign: pw.TextAlign.center,
      ),
    );
  }

  /// Format date for display
  String _formatDate(DateTime date) {
    final localDate = date.isUtc ? date.toLocal() : date;
    return '${localDate.day}/${localDate.month}/${localDate.year}';
  }

  /// Calculate dynamic scale factor based on paper area
  /// Reference: A4 = 1.0, smaller pages scale down, larger scale up
  static double _calculateScaleFactor(PdfPageFormat pageFormat) {
    final referenceArea = PdfPageFormat.a4.width * PdfPageFormat.a4.height;
    final currentArea = pageFormat.width * pageFormat.height;
    final rawScale = sqrt(currentArea / referenceArea);
    final clampedScale = rawScale.clamp(0.7, 1.0);

    DetailedLogger.perf(
      '📊 Scale factor calculated',
      metadata: {
        'referenceArea': referenceArea.toStringAsFixed(2),
        'currentArea': currentArea.toStringAsFixed(2),
        'rawScale': rawScale.toStringAsFixed(3),
        'clampedScale': clampedScale.toStringAsFixed(3),
      },
    );

    return clampedScale;
  }
}
