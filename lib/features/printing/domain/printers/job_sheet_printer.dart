import 'dart:math';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/models/garment_type.dart';

/// Dedicated generator for Tailor Job Sheet PDF
class JobSheetPrinter {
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

    final double availableHeight =
        pageFormat.height - pageFormat.marginTop - pageFormat.marginBottom;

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
      availableHeight * (isSmallPage ? 0.16 : 0.20),
      isSmallPage ? 72 : 96,
      availableHeight,
    );
    final double maxContentHeight = (availableHeight - minNotesHeight).clamp(
      0,
      availableHeight,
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
