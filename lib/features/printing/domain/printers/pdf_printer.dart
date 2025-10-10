import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:image/image.dart' as img;
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/error_handling_service.dart';
import 'printer_interface.dart';
import '../../../../shared/assets/fdh_svg.dart' as assets;

/// PDF printer implementation using pdf and printing packages
class PdfPrinter implements PrinterInterface {
  static const String _shopName = 'DulhaHouse';
  static const String _shopAddress = '123 Fashion Street, City Center';
  static const String _shopPhone = '+1 (555) 123-4567';

  /// Convert millimeters to PDF points
  /// 1 mm = 2.8346456693 PDF points (72 DPI)
  static double mmToPdfPoints(double mm) => mm * 2.8346456693;

  /// Thermal roll page format (80mm width)
  static final PdfPageFormat thermal80mm = PdfPageFormat(
    mmToPdfPoints(80),
    PdfPageFormat.a4.height,
    marginAll: mmToPdfPoints(5),
  );

  /// A4 page format for desktop printing
  static const PdfPageFormat a4Format = PdfPageFormat.a4;

  // A5 page format for customer receipt
  static final PdfPageFormat a5Format = PdfPageFormat(
    PdfPageFormat.a5.width,
    PdfPageFormat.a5.height,
    marginAll: 20,
  );

  @override
  Future<Uint8List> generateCustomerPdf(OrderDetail order) async {
    return _generateCustomerPdf(order, a5Format);
  }

  /// Very light business name watermark
  pw.Widget _buildWatermark(OrderDetail order) {
    final businessName = order.shopName ?? SettingsService.businessName;
    if (businessName.isEmpty) return pw.SizedBox();

    return pw.Container(
      alignment: pw.Alignment.center,
      height: 0, // occupy no height in layout stack
      child: pw.Stack(
        children: [
          pw.Positioned(
            left: 0,
            right: 0,
            top: 200,
            child: pw.Center(
              child: pw.Opacity(
                opacity: 0.05,
                child: pw.Transform.rotate(
                  angle: -0.5,
                  child: pw.Text(
                    businessName,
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
    final doc = pw.Document();

    // Check if there's a custom PDF header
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
              // Custom PDF header or default shop header
              if (hasCustomPdfHeader)
                _buildPdfHeader(pageFormat, pdfHeaderPath)
              else
                _buildShopHeader(pageFormat, order),

              _buildWatermark(order),
              pw.SizedBox(height: 16),

              // Top info layout (two columns): left (order, customer, phone), right (dates)
              _buildTopInfoGrid(order),
              pw.SizedBox(height: 16),

              // Garments summary (no measurements)
              _buildGarmentsSummary(order),

              // Footer
              pw.Spacer(),
              _buildCustomerFooter(),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  @override
  Future<Uint8List> generateTailorPdf(OrderDetail order) async {
    return _generateTailorPdf(order, a4Format);
  }

  /// Generate tailor PDF with specific page format
  Future<Uint8List> generateTailorPdfWithFormat(
    OrderDetail order,
    PdfPageFormat pageFormat,
  ) async {
    return _generateTailorPdf(order, pageFormat);
  }

  Future<Uint8List> _generateTailorPdf(
    OrderDetail order,
    PdfPageFormat pageFormat,
  ) async {
    final doc = pw.Document();

    // Check if there's a custom PDF header
    final pdfHeaderPath = SettingsService.pdfHeaderPath;
    final hasCustomPdfHeader =
        pdfHeaderPath.isNotEmpty &&
        (pdfHeaderPath.startsWith('http') || File(pdfHeaderPath).existsSync());

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        margin: pw.EdgeInsets.zero,
        build: (pw.Context context) {
          return [
            // Custom PDF header or default shop header (max 10% height, full width)
            if (hasCustomPdfHeader)
              _buildPdfHeader(pageFormat, pdfHeaderPath)
            else
              _buildShopHeader(pageFormat, order),

            // Content with margins
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 16, right: 16, top: 8),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _buildWatermark(order),
                  pw.SizedBox(height: 8),

                  // Order information
                  _buildOrderInfo(order),
                  pw.SizedBox(height: 6),

                  // Customer information
                  _buildCustomerInfo(order),
                  pw.SizedBox(height: 6),

                  // Delivery information
                  _buildDeliveryInfo(order),
                  pw.SizedBox(height: 8),

                  // Garments as pills
                  _buildGarmentsPills(order),
                  pw.SizedBox(height: 8),

                  // Measurements as pills
                  _buildMeasurementsPills(order),
                  pw.SizedBox(height: 12),

                  // Notes section with flexible height
                  pw.Container(
                    constraints: pw.BoxConstraints(minHeight: 100),
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey300),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        pw.Text(
                          'Notes:',
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        if (order.notes != null && order.notes!.isNotEmpty)
                          pw.Text(
                            order.notes!,
                            style: pw.TextStyle(fontSize: 10),
                          ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 16),
                ],
              ),
            ),
          ];
        },
      ),
    );

    return doc.save();
  }

  @override
  Future<void> printPdf(Uint8List pdfBytes) async {
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
    );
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
    print('[PdfPrinter] Building PDF header from: $filePath');

    try {
      // Cloud URLs should have been downloaded and cached already via pullFromRemote
      // If filePath is still a cloud URL, throw to trigger fallback to default header
      if (filePath.startsWith('http')) {
        print('[PdfPrinter] WARNING: Cloud URL not yet cached locally');
        throw Exception('PDF header not cached locally yet');
      }

      final file = File(filePath);
      if (!file.existsSync()) {
        print('[PdfPrinter] ERROR: Header file not found');
        throw Exception('Header file not found');
      }

      final ext = path.extension(filePath).toLowerCase();
      print('[PdfPrinter] Header file extension: $ext');

      if (ext == '.pdf') {
        print('[PdfPrinter] PDF detected, looking for converted image');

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
              print(
                '[PdfPrinter] Using cached converted image: ${cachedFile.path}',
              );

              try {
                final bytes = cachedFile.readAsBytesSync();
                final maxHeaderHeight = pageFormat.height * 0.1;
                return pw.Container(
                  width: pageFormat.width,
                  height: maxHeaderHeight,
                  child: pw.Image(
                    pw.MemoryImage(bytes),
                    fit: pw.BoxFit.contain,
                    alignment: pw.Alignment.center,
                  ),
                );
              } catch (e) {
                print('[PdfPrinter] Error loading converted image: $e');
              }
            }
          }
        }

        print(
          '[PdfPrinter] PDF conversion not available, using default header',
        );

        throw Exception(
          'PDF headers require conversion - using default header',
        );
      } else if (ext == '.svg') {
        print('[PdfPrinter] Rendering SVG header');

        try {
          final svgString = file.readAsStringSync();
          final maxHeaderHeight = pageFormat.height * 0.1;
          return pw.Container(
            width: pageFormat.width,
            height: maxHeaderHeight,
            child: pw.SvgImage(svg: svgString, fit: pw.BoxFit.contain),
          );
        } catch (e) {
          print('[PdfPrinter] SVG load error: $e');
          throw Exception('Failed to load SVG: $e');
        }
      } else if (['.png', '.jpg', '.jpeg'].contains(ext)) {
        print('[PdfPrinter] Rendering image header');

        try {
          final bytes = file.readAsBytesSync();

          // Decode image to get dimensions
          final image = img.decodeImage(bytes);
          if (image != null) {
            final imageWidth = image.width;
            final imageHeight = image.height;
            final aspectRatio = imageWidth / imageHeight;

            // Calculate optimal height based on aspect ratio with 10% max constraint
            final maxHeaderHeight = pageFormat.height * 0.1;
            final calculatedHeight = pageFormat.width / aspectRatio;
            final headerHeight = calculatedHeight > maxHeaderHeight
                ? maxHeaderHeight
                : calculatedHeight;

            print(
              '[PdfPrinter] Image: ${imageWidth}x${imageHeight}px, aspect: ${aspectRatio.toStringAsFixed(2)}',
            );
            print(
              '[PdfPrinter] Header will render at: ${pageFormat.width.toStringAsFixed(2)}x${headerHeight.toStringAsFixed(2)}pt (max: ${maxHeaderHeight.toStringAsFixed(2)}pt)',
            );

            return pw.Container(
              width: pageFormat.width,
              height: headerHeight,
              child: pw.Image(
                pw.MemoryImage(bytes),
                fit: pw.BoxFit.contain,
                alignment: pw.Alignment.center,
              ),
            );
          } else {
            // Fallback if image decode fails with 10% max constraint
            final maxHeaderHeight = pageFormat.height * 0.1;
            print(
              '[PdfPrinter] Could not decode image, using default sizing with max height',
            );
            return pw.Container(
              width: pageFormat.width,
              height: maxHeaderHeight,
              child: pw.Image(
                pw.MemoryImage(bytes),
                fit: pw.BoxFit.contain,
                alignment: pw.Alignment.center,
              ),
            );
          }
        } catch (e) {
          print('[PdfPrinter] Image load error: $e');
          throw Exception('Failed to load image: $e');
        }
      } else {
        print('[PdfPrinter] Unsupported format: $ext');
        throw Exception('Unsupported file format: $ext');
      }
    } catch (e, stackTrace) {
      print('[PdfPrinter] Header build error: $e');

      ErrorHandlingService.handleError(
        'Failed to build PDF header: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.file,
        context: 'PdfPrinter._buildPdfHeader',
      );

      // Fallback to default header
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

  /// Build shop header section (logo on left inside box, title on right)
  pw.Widget _buildShopHeader(PdfPageFormat pageFormat, OrderDetail order) {
    final isThermal = pageFormat.width < 300; // Thermal format check
    final includeLogo = SettingsService.printLogo;
    final logoPath = SettingsService.businessLogo;
    final hasLogo =
        includeLogo && logoPath.isNotEmpty && File(logoPath).existsSync();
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

    return pw.Container(
      width: pageFormat.width,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 1),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (hasLogo)
            pw.Container(
              width: isThermal ? 36 : 56,
              height: isThermal ? 36 : 56,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey),
              ),
              child: () {
                try {
                  final ext = path.extension(logoPath).toLowerCase();
                  if (ext == '.svg') {
                    final svgString = File(logoPath).readAsStringSync();
                    return pw.SvgImage(
                      svg: svgString,
                      height: isThermal ? 32 : 48,
                      fit: pw.BoxFit.contain,
                    );
                  }
                  final bytes = File(logoPath).readAsBytesSync();
                  return pw.Image(
                    pw.MemoryImage(bytes),
                    height: isThermal ? 32 : 48,
                    fit: pw.BoxFit.contain,
                  );
                } catch (_) {
                  // Fallback to empty box if image type cannot be determined
                  return pw.SizedBox();
                }
              }(),
            )
          else if (includeLogo && assets.kDefaultAppLogoSvg.isNotEmpty)
            pw.Container(
              width: isThermal ? 36 : 56,
              height: isThermal ? 36 : 56,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey),
              ),
              child: pw.SvgImage(
                svg: assets.kDefaultAppLogoSvg,
                height: isThermal ? 32 : 48,
                fit: pw.BoxFit.contain,
              ),
            )
          else
            pw.SizedBox(
              width: isThermal ? 36 : 56,
              height: isThermal ? 36 : 56,
            ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  businessName.isNotEmpty ? businessName : _shopName,
                  style: pw.TextStyle(
                    fontSize: isThermal ? 14 : 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
                if (!isThermal) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    businessAddress ?? _shopAddress,
                    style: pw.TextStyle(fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                  pw.Text(
                    businessPhone ?? _shopPhone,
                    style: pw.TextStyle(fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Build order information section
  pw.Widget _buildOrderInfo(OrderDetail order) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Order: ${order.orderNumber}',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
        // Do not show status on print
        pw.Text(
          'Created: ${_formatDateTime(order.createdAt)}',
          style: pw.TextStyle(fontSize: 10),
        ),
      ],
    );
  }

  /// Top info grid combining order/customer/dates per requested layout
  pw.Widget _buildTopInfoGrid(OrderDetail order) {
    // Left: order number, customer name (larger), phone
    // Right: order date, delivery date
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
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                order.customerName,
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              if (order.phone.isNotEmpty)
                pw.Text(
                  'Phone: ${order.phone}',
                  style: pw.TextStyle(fontSize: 12),
                ),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        pw.SizedBox(
          width: 180,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Order Date: ${_formatDate(order.createdAt)}',
                style: pw.TextStyle(fontSize: 12),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Delivery Date: ${_formatDate(order.deliveryDate)}',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Build customer information section
  pw.Widget _buildCustomerInfo(OrderDetail order) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Customer Information',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Name: ${order.customerName}',
          style: pw.TextStyle(fontSize: 10),
        ),
        // Address intentionally omitted
      ],
    );
  }

  /// Build delivery information section
  pw.Widget _buildDeliveryInfo(OrderDetail order) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Delivery Information',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Delivery Date: ${_formatDate(order.deliveryDate)}',
          style: pw.TextStyle(fontSize: 10),
        ),
      ],
    );
  }

  /// Build garments summary (for customer receipt - no measurements)
  pw.Widget _buildGarmentsSummary(OrderDetail order) {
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
          padding: const pw.EdgeInsets.all(8),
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
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.Expanded(
                flex: 3,
                child: pw.Text(
                  'ITEM',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.Expanded(
                flex: 2,
                child: pw.Text(
                  'RATE',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.Expanded(
                flex: 2,
                child: pw.Text(
                  'Sub-Total',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
            ],
          ),
        ),
        // Table rows
        ...order.garments.map((garment) {
          final subTotal = garment.quantity * garment.rate;
          return pw.Container(
            padding: const pw.EdgeInsets.all(8),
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
                    style: pw.TextStyle(fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    garment.displayName,
                    style: pw.TextStyle(fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Text(
                    garment.rate.toStringAsFixed(2),
                    style: pw.TextStyle(fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Text(
                    subTotal.toStringAsFixed(2),
                    style: pw.TextStyle(fontSize: 10),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              ],
            ),
          );
        }),
        // Summary section
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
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
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    total.toStringAsFixed(2),
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'ADVANCED',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    advanced.toStringAsFixed(2),
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'BALANCE',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    balance.toStringAsFixed(2),
                    style: pw.TextStyle(
                      fontSize: 12,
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

  /// Build garments as compact pills
  pw.Widget _buildGarmentsPills(OrderDetail order) {
    if (order.garments.isEmpty) {
      return pw.SizedBox();
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Garments:',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 6),
        pw.Wrap(
          spacing: 8,
          runSpacing: 6,
          children: order.garments.map((garment) {
            final display = garment.displayName.isNotEmpty
                ? garment.displayName
                : GarmentType.fromString(garment.type).displayName;

            return pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(4),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Text(
                '${garment.quantity} × $display',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.normal,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  /// Build measurements as compact pills
  pw.Widget _buildMeasurementsPills(OrderDetail order) {
    // Collect all measurements: order-level first, then garment-level
    final allMeasurements = <String, String>{};

    // Add order-level measurements first
    if (order.orderMeasurements.isNotEmpty) {
      allMeasurements.addAll(order.orderMeasurements);
    }

    // Then add garment-level measurements
    for (final garment in order.garments) {
      if (garment.measurements.isNotEmpty) {
        allMeasurements.addAll(garment.measurements);
      }
    }

    print(
      '[PdfPrinter] Order measurements: ${order.orderMeasurements.length}, Garment measurements: ${allMeasurements.length - order.orderMeasurements.length}, Total: ${allMeasurements.length}',
    );

    if (allMeasurements.isEmpty) {
      return pw.SizedBox();
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Measurements:',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 6),
        pw.Wrap(
          spacing: 8,
          runSpacing: 6,
          children: allMeasurements.entries.map((entry) {
            final value = entry.value;
            final isNumeric = double.tryParse(value) != null;
            final displayValue = isNumeric ? '$value"' : value;

            return pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(4),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Text(
                '${entry.key}: $displayValue',
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.normal,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // Tailor signature section intentionally removed

  /// Build customer footer
  pw.Widget _buildCustomerFooter() {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 1),
      ),
      child: pw.Text(
        'Please keep this receipt for pickup.\nThank you for your business!',
        style: pw.TextStyle(fontSize: 10),
        textAlign: pw.TextAlign.center,
      ),
    );
  }

  /// Format date for display
  String _formatDate(DateTime date) {
    final localDate = date.isUtc ? date.toLocal() : date;
    return '${localDate.day}/${localDate.month}/${localDate.year}';
  }

  /// Format date and time for display
  String _formatDateTime(DateTime dateTime) {
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${localTime.day}/${localTime.month}/${localTime.year} ${localTime.hour}:${localTime.minute.toString().padLeft(2, '0')}';
  }
}
