import 'dart:io';
import 'dart:typed_data';
import 'dart:math';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path/path.dart' as path;
import 'package:image/image.dart' as img;
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/error_handling_service.dart';

// Internal helper to carry a resolved header widget with its exact height
class _ResolvedHeader {
  final pw.Widget widget;
  final double height;
  const _ResolvedHeader(this.widget, this.height);
}

/// Dedicated generator for Tailor Job Sheet PDF
class JobSheetPrinter {
  static const double _pdfHeaderHeightPercent = 0.20;
  static const double _a5HeaderHeightPercent = 0.12;

  double _clampDouble(double value, double min, double max) {
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }

  /// Calculate dynamic scale factor based on paper area
  /// Reference: A4 = 1.0, smaller pages scale down, larger scale up
  double _calculateScaleFactor(PdfPageFormat pageFormat) {
    final referenceArea = PdfPageFormat.a4.width * PdfPageFormat.a4.height;
    final currentArea = pageFormat.width * pageFormat.height;
    return sqrt(currentArea / referenceArea).clamp(0.5, 1.5);
  }

  double _headerTargetHeightPercent(PdfPageFormat pageFormat) {
    final bool isA5 = pageFormat.width <= PdfPageFormat.a5.width + 1;
    return isA5 ? _a5HeaderHeightPercent : _pdfHeaderHeightPercent;
  }

  double _headerHeight(PdfPageFormat pageFormat) =>
      pageFormat.height * _headerTargetHeightPercent(pageFormat);

  _ResolvedHeader _resolveHeader(
    OrderDetail order,
    PdfPageFormat pageFormat,
    double contentWidth,
  ) {
    final String pdfHeaderPath = SettingsService.pdfHeaderPath;
    final bool hasCustomPdfHeader =
        pdfHeaderPath.isNotEmpty &&
        (pdfHeaderPath.startsWith('http') || File(pdfHeaderPath).existsSync());

    final double defaultHeight = _headerHeight(pageFormat);

    if (!hasCustomPdfHeader) {
      final widget = _buildShopHeader(
        pageFormat,
        order,
        height: defaultHeight,
        width: contentWidth,
      );
      return _ResolvedHeader(widget, defaultHeight);
    }

    try {
      if (pdfHeaderPath.startsWith('http')) {
        // Not cached yet; fall back to default header
        final widget = _buildShopHeader(
          pageFormat,
          order,
          height: defaultHeight,
          width: contentWidth,
        );
        return _ResolvedHeader(widget, defaultHeight);
      }

      final file = File(pdfHeaderPath);
      if (!file.existsSync()) {
        final widget = _buildShopHeader(
          pageFormat,
          order,
          height: defaultHeight,
          width: contentWidth,
        );
        return _ResolvedHeader(widget, defaultHeight);
      }

      final ext = path.extension(pdfHeaderPath).toLowerCase();
      final double maxHeaderHeight = _headerHeight(pageFormat);

      if (ext == '.svg') {
        // Use the max allowed height for SVG (aspect ratio unknown here)
        final widget = _buildPdfHeader(
          pageFormat,
          pdfHeaderPath,
          height: maxHeaderHeight,
          width: contentWidth,
        );
        return _ResolvedHeader(widget, maxHeaderHeight);
      }

      if (ext == '.png' || ext == '.jpg' || ext == '.jpeg') {
        final bytes = file.readAsBytesSync();
        final decoded = img.decodeImage(bytes);
        if (decoded != null && decoded.height != 0) {
          final double aspectRatio = decoded.width / decoded.height;
          final double calculatedHeight = contentWidth / aspectRatio;
          final double resolvedHeight = calculatedHeight > maxHeaderHeight
              ? maxHeaderHeight
              : calculatedHeight;
          final widget = _buildPdfHeader(
            pageFormat,
            pdfHeaderPath,
            height: resolvedHeight,
            width: contentWidth,
          );
          return _ResolvedHeader(widget, resolvedHeight);
        }
        // If decode failed, still use max height to render
        final widget = _buildPdfHeader(
          pageFormat,
          pdfHeaderPath,
          height: maxHeaderHeight,
          width: contentWidth,
        );
        return _ResolvedHeader(widget, maxHeaderHeight);
      }

      // Unsupported type → default header
      final widget = _buildShopHeader(
        pageFormat,
        order,
        height: defaultHeight,
        width: contentWidth,
      );
      return _ResolvedHeader(widget, defaultHeight);
    } catch (e, stackTrace) {
      ErrorHandlingService.handleError(
        'Failed to resolve PDF header: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.file,
        context: 'JobSheetPrinter._resolveHeader',
      );
      final widget = _buildShopHeader(
        pageFormat,
        order,
        height: defaultHeight,
        width: contentWidth,
      );
      return _ResolvedHeader(widget, defaultHeight);
    }
  }

  double _estimatePillsHeight({
    required int itemCount,
    required double availableWidth,
    double pillMinWidth = 120,
    double pillHeight = 24,
    double runSpacing = 6,
    double extraTop = 24,
  }) {
    if (itemCount <= 0) return 0;
    final perRow = availableWidth > 0
        ? (availableWidth / pillMinWidth).floor().clamp(1, 99)
        : 1;
    final rows = ((itemCount + perRow - 1) / perRow).ceil();
    return extraTop + rows * (pillHeight + runSpacing);
  }

  Future<Uint8List> generate(
    OrderDetail order,
    PdfPageFormat pageFormat,
  ) async {
    final doc = pw.Document();

    // Calculate dynamic scale factor based on paper size
    final double paperScale = _calculateScaleFactor(pageFormat);

    // Use minimal padding to maximize page space
    final double horizontalPadding = 4.0 * paperScale;
    final double contentWidth =
        pageFormat.width -
        pageFormat.marginLeft -
        pageFormat.marginRight -
        (horizontalPadding * 2);

    // Resolve header widget and exact height first to use consistent metrics
    final _ResolvedHeader header = _resolveHeader(
      order,
      pageFormat,
      contentWidth,
    );

    final double availableHeight =
        pageFormat.height - pageFormat.marginTop - pageFormat.marginBottom;
    final double bodyHeight = availableHeight - header.height;

    final double availableWrapWidth = contentWidth;

    // Collect measurements for estimation
    final allMeasurements = <String, String>{};
    if (order.orderMeasurements.isNotEmpty) {
      allMeasurements.addAll(order.orderMeasurements);
    }
    for (final g in order.garments) {
      if (g.measurements.isNotEmpty) {
        allMeasurements.addAll(g.measurements);
      }
    }

    double _estimateTopInfo(double sc) {
      // Approximate three lines on left, two on right, with gaps and padding
      final double leftCol =
          (12 * sc) + (16 * sc) + (12 * sc) + (6 * sc) + (4 * sc);
      final double rightCol = (12 * sc) + (12 * sc) + (4 * sc);
      final double core = leftCol > rightCol ? leftCol : rightCol;
      return core + (12 * sc);
    }

    double pass1Scale = 1.0;
    final double pass1Gaps = 16 * pass1Scale + 16 * pass1Scale;
    final double pass1Garments = _estimatePillsHeight(
      itemCount: order.garments.length,
      availableWidth: availableWrapWidth,
      pillMinWidth: 120 * pass1Scale,
      pillHeight: 24 * pass1Scale,
      runSpacing: 6 * pass1Scale,
      extraTop: 24 * pass1Scale,
    );
    final double pass1Measurements = _estimatePillsHeight(
      itemCount: allMeasurements.length,
      availableWidth: availableWrapWidth,
      pillMinWidth: 120 * pass1Scale,
      pillHeight: 24 * pass1Scale,
      runSpacing: 6 * pass1Scale,
      extraTop: 24 * pass1Scale,
    );
    final double pass1Top = _estimateTopInfo(pass1Scale);
    final double estimatedContent =
        pass1Top + pass1Gaps + pass1Garments + pass1Measurements;

    // On small pages (e.g., A5), allow slightly smaller notes area and lower minScale
    final bool isSmallPage = pageFormat.width <= PdfPageFormat.a5.width + 1;
    final double minNotesHeight = _clampDouble(
      bodyHeight * (isSmallPage ? 0.16 : 0.20),
      isSmallPage ? 72 : 96,
      bodyHeight,
    );
    final double maxContentHeight = (bodyHeight - minNotesHeight).clamp(
      0,
      bodyHeight,
    );
    final double desiredScaleRaw = maxContentHeight > 0
        ? (maxContentHeight / (estimatedContent > 1 ? estimatedContent : 1))
        : 1.0;
    final double minScale = isSmallPage ? 0.55 : 0.60;
    final double scalePass1 = _clampDouble(desiredScaleRaw, minScale, 1.0);

    // Pass 2: recompute with the first scale to better match actual layout
    final double pass2Gaps = 16 * scalePass1 + 16 * scalePass1;
    final double pass2Garments = _estimatePillsHeight(
      itemCount: order.garments.length,
      availableWidth: availableWrapWidth,
      pillMinWidth: 120 * scalePass1,
      pillHeight: 24 * scalePass1,
      runSpacing: 6 * scalePass1,
      extraTop: 24 * scalePass1,
    );
    final double pass2Measurements = _estimatePillsHeight(
      itemCount: allMeasurements.length,
      availableWidth: availableWrapWidth,
      pillMinWidth: 120 * scalePass1,
      pillHeight: 24 * scalePass1,
      runSpacing: 6 * scalePass1,
      extraTop: 24 * scalePass1,
    );
    final double pass2Top = _estimateTopInfo(scalePass1);
    final double estimatedContent2 =
        pass2Top + pass2Gaps + pass2Garments + pass2Measurements;

    final double desiredScale2Raw = maxContentHeight > 0
        ? (maxContentHeight / (estimatedContent2 > 1 ? estimatedContent2 : 1))
        : 1.0;
    final double safety = isSmallPage ? 0.96 : 0.98;
    final double contentFitScale = _clampDouble(
      desiredScale2Raw * safety,
      minScale,
      1.0,
    );

    // Combine paper size scale with content fitting scale
    final double finalScale = paperScale * contentFitScale;

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Align header with the same content width and padding
              pw.Padding(
                padding: pw.EdgeInsets.only(
                  left: horizontalPadding,
                  right: horizontalPadding,
                ),
                child: header.widget,
              ),

              pw.Expanded(
                child: pw.Padding(
                  padding: pw.EdgeInsets.only(
                    left: horizontalPadding,
                    right: horizontalPadding,
                    top: 4 * finalScale,
                    bottom: 4 * finalScale,
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(height: 8 * finalScale),
                      _buildTopInfoGrid(order, contentWidth, scale: finalScale),
                      pw.SizedBox(height: 12 * finalScale),
                      _buildGarmentsPills(
                        order,
                        contentWidth,
                        scale: finalScale,
                      ),
                      pw.SizedBox(height: 12 * finalScale),
                      _buildMeasurementsPills(
                        order,
                        contentWidth,
                        scale: finalScale,
                      ),
                      pw.SizedBox(height: 12 * finalScale),
                      pw.Expanded(child: _buildNotesHeading(finalScale)),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  // Watermark removed from layout to avoid zero-height confusion; consider
  // implementing as a background layer in a future iteration if needed.

  pw.Widget _buildPdfHeader(
    PdfPageFormat pageFormat,
    String filePath, {
    double? height,
    double? width,
  }) {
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
        throw Exception(
          'PDF headers require conversion - using default header',
        );
      } else if (ext == '.svg') {
        final svgString = file.readAsStringSync();
        final maxHeaderHeight =
            height ??
            pageFormat.height * _headerTargetHeightPercent(pageFormat);
        final targetWidth = width ?? pageFormat.width;
        return pw.SizedBox(
          width: targetWidth,
          height: maxHeaderHeight,
          child: pw.Center(
            child: pw.SvgImage(
              svg: svgString,
              fit: pw.BoxFit.contain,
              width: targetWidth,
              height: maxHeaderHeight,
            ),
          ),
        );
      } else if (['.png', '.jpg', '.jpeg'].contains(ext)) {
        final bytes = file.readAsBytesSync();
        final image = img.decodeImage(bytes);
        if (image != null) {
          final aspectRatio = image.width / image.height;
          final maxHeaderHeight =
              height ??
              pageFormat.height * _headerTargetHeightPercent(pageFormat);
          final targetWidth = width ?? pageFormat.width;
          final calculatedHeight = targetWidth / aspectRatio;
          final headerHeight =
              height ??
              (calculatedHeight > maxHeaderHeight
                  ? maxHeaderHeight
                  : calculatedHeight);
          return pw.SizedBox(
            width: targetWidth,
            height: headerHeight,
            child: pw.Center(
              child: pw.Image(
                pw.MemoryImage(bytes),
                fit: pw.BoxFit.contain,
                width: targetWidth,
                height: headerHeight,
              ),
            ),
          );
        } else {
          final maxHeaderHeight =
              height ??
              pageFormat.height * _headerTargetHeightPercent(pageFormat);
          final targetWidth = width ?? pageFormat.width;
          return pw.SizedBox(
            width: targetWidth,
            height: maxHeaderHeight,
            child: pw.Center(
              child: pw.Image(
                pw.MemoryImage(bytes),
                fit: pw.BoxFit.contain,
                width: targetWidth,
                height: maxHeaderHeight,
              ),
            ),
          );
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
        context: 'JobSheetPrinter._buildPdfHeader',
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
        height: height,
        width: width,
      );
    }
  }

  pw.Widget _buildShopHeader(
    PdfPageFormat pageFormat,
    OrderDetail order, {
    double? height,
    double? width,
  }) {
    final isThermal = pageFormat.width < 300;
    final scale = _calculateScaleFactor(pageFormat);
    final includeLogo = SettingsService.jobSheetLogo;
    final logoPath = SettingsService.businessLogo;
    final hasLogo = includeLogo && logoPath.isNotEmpty;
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

    final headerHeight = height ?? _headerHeight(pageFormat);

    return pw.SizedBox(
      width: width ?? pageFormat.width,
      height: headerHeight,
      child: pw.Container(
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
                child: _buildLogoWidget(logoPath, isThermal),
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
                    businessName,
                    style: pw.TextStyle(
                      fontSize: isThermal ? 14 * scale : 18 * scale,
                      fontWeight: pw.FontWeight.bold,
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                  if (!isThermal &&
                      (businessAddress != null || businessPhone != null)) ...[
                    pw.SizedBox(height: 2 * scale),
                    if (businessAddress != null && businessAddress.isNotEmpty)
                      pw.Text(
                        businessAddress,
                        style: pw.TextStyle(fontSize: 10 * scale),
                        textAlign: pw.TextAlign.center,
                      ),
                    if (businessPhone != null && businessPhone.isNotEmpty)
                      pw.Text(
                        businessPhone,
                        style: pw.TextStyle(fontSize: 10 * scale),
                        textAlign: pw.TextAlign.center,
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

  /// Build logo widget for PDF (handles both local files and cloud URLs)
  pw.Widget _buildLogoWidget(String logoPath, bool isThermal) {
    try {
      // For PDF printing, we need the logo to be available locally
      // If it's a cloud URL, skip it for now (can be enhanced later)
      if (logoPath.startsWith('http')) {
        return pw.Container();
      }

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
      // Fallback to empty box if image type cannot be determined or file doesn't exist
      return pw.SizedBox();
    }
  }

  pw.Widget _buildTopInfoGrid(
    OrderDetail order,
    double contentWidth, {
    double scale = 1.0,
  }) {
    final double textSize = 14 * scale;
    final double smallGap = 4 * scale;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Order: ${order.orderNumber}',
          style: pw.TextStyle(fontSize: textSize),
        ),
        pw.SizedBox(height: smallGap),
        pw.Text(order.customerName, style: pw.TextStyle(fontSize: textSize)),
      ],
    );
  }

  pw.Widget _buildGarmentsPills(
    OrderDetail order,
    double availableWidth, {
    double scale = 1.0,
  }) {
    if (order.garments.isEmpty) {
      return pw.SizedBox();
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Garments:',
          style: pw.TextStyle(
            fontSize: 14 * scale,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 6 * scale),
        pw.Container(
          width: availableWidth,
          child: pw.Wrap(
            spacing: 8 * scale,
            runSpacing: 6 * scale,
            children: order.garments.map((garment) {
              final display = garment.displayName.isNotEmpty
                  ? garment.displayName
                  : GarmentType.fromString(garment.type).displayName;
              return pw.Container(
                padding: pw.EdgeInsets.symmetric(
                  horizontal: 8 * scale,
                  vertical: 5 * scale,
                ),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(4 * scale),
                  border: pw.Border.all(color: PdfColors.grey300),
                ),
                child: pw.Text(
                  '${garment.quantity} × $display',
                  style: pw.TextStyle(fontSize: 14 * scale),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  pw.Widget _buildMeasurementsPills(
    OrderDetail order,
    double availableWidth, {
    double scale = 1.0,
  }) {
    final allMeasurements = <String, String>{};
    if (order.orderMeasurements.isNotEmpty) {
      allMeasurements.addAll(order.orderMeasurements);
    }
    for (final garment in order.garments) {
      if (garment.measurements.isNotEmpty) {
        allMeasurements.addAll(garment.measurements);
      }
    }

    // Filter out measurements with zero or empty values
    final validMeasurements = allMeasurements.entries.where((entry) {
      final value = entry.value.trim();
      if (value.isEmpty) return false;
      final numericValue = double.tryParse(value);
      if (numericValue != null && numericValue == 0) return false;
      return true;
    }).toList();

    if (validMeasurements.isEmpty) {
      return pw.SizedBox();
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'Measurements:',
          style: pw.TextStyle(
            fontSize: 14 * scale,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 6 * scale),
        pw.Container(
          width: availableWidth,
          child: pw.Wrap(
            spacing: 8 * scale,
            runSpacing: 6 * scale,
            children: validMeasurements.map((entry) {
              final value = entry.value;
              final isNumeric = double.tryParse(value) != null;
              final displayValue = isNumeric ? '$value"' : value;
              return pw.Container(
                padding: pw.EdgeInsets.symmetric(
                  horizontal: 8 * scale,
                  vertical: 5 * scale,
                ),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(4 * scale),
                  border: pw.Border.all(color: PdfColors.grey300),
                ),
                child: pw.Text(
                  '${entry.key}: $displayValue',
                  style: pw.TextStyle(fontSize: 14 * scale),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  pw.Widget _buildNotesHeading(double scale) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Text(
          'Notes:',
          style: pw.TextStyle(
            fontSize: 14 * scale,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
