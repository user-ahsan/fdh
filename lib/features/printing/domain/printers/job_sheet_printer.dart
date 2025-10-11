import 'dart:io';
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/error_handling_service.dart';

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

    // Calculate content height without notes to determine if notes will fit
    final double contentWithoutNotesHeight = _calculateContentHeight(
      order,
      contentWidth,
      finalScale,
      includeNotes: false,
    );

    final double availableContentHeight = availableHeight - (8 * finalScale);
    final bool hasSpaceForNotes =
        contentWithoutNotesHeight < availableContentHeight;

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
                      _buildTopInfoGrid(
                        order,
                        contentWidth,
                        scale: finalScale,
                        logoPath: logoPath,
                      ),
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
                      if (hasSpaceForNotes) ...[
                        pw.SizedBox(height: 12 * finalScale),
                        pw.Expanded(
                          child: _buildNotesSection(notes, finalScale),
                        ),
                      ],
                    ],
                  ),
                ),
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
  }

  // Watermark removed from layout to avoid zero-height confusion; consider
  // implementing as a background layer in a future iteration if needed.

  pw.Widget _buildTopInfoGrid(
    OrderDetail order,
    double contentWidth, {
    double scale = 1.0,
    String? logoPath,
  }) {
    final double textSize = 14 * scale;
    final double smallGap = 4 * scale;
    final double logoSize = 60 * scale;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        // Logo in center - only show if jobSheetLogo setting is enabled and logoPath is provided
        if (SettingsService.jobSheetLogo &&
            logoPath != null &&
            logoPath.isNotEmpty)
          pw.Container(
            width: logoSize,
            height: logoSize,
            child: pw.Center(child: _buildLogoImage(logoPath, logoSize, scale)),
          )
        else if (SettingsService.jobSheetLogo)
          pw.Container(
            width: logoSize,
            height: logoSize,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300, width: 1),
              borderRadius: pw.BorderRadius.circular(8 * scale),
            ),
            child: pw.Center(
              child: pw.Text(
                'No Logo',
                style: pw.TextStyle(
                  fontSize: 10 * scale,
                  color: PdfColors.grey500,
                ),
              ),
            ),
          ),
        pw.SizedBox(height: 12 * scale),

        // Order info row
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Order: ${order.orderNumber}',
                  style: pw.TextStyle(
                    fontSize: textSize,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: smallGap),
                pw.Text(
                  'Customer: ${order.customerName}',
                  style: pw.TextStyle(fontSize: textSize),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'Delivery Date',
                  style: pw.TextStyle(
                    fontSize: textSize,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: smallGap),
                pw.Text(
                  _formatDate(order.deliveryDate),
                  style: pw.TextStyle(fontSize: textSize),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  /// Build logo image widget for PDF
  pw.Widget _buildLogoImage(String logoPath, double logoSize, double scale) {
    try {
      // Handle both local file paths and URLs
      if (logoPath.startsWith('http')) {
        // For URLs, we would need to download the image first
        // For now, show a placeholder
        return pw.Container(
          width: logoSize,
          height: logoSize,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey300, width: 1),
            borderRadius: pw.BorderRadius.circular(8 * scale),
          ),
          child: pw.Center(
            child: pw.Text(
              'Logo',
              style: pw.TextStyle(
                fontSize: 12 * scale,
                color: PdfColors.grey600,
              ),
            ),
          ),
        );
      } else {
        // Handle local file path
        final file = File(logoPath);
        if (file.existsSync()) {
          final bytes = file.readAsBytesSync();
          final ext = logoPath.toLowerCase().split('.').last;

          if (ext == 'png' || ext == 'jpg' || ext == 'jpeg') {
            return pw.Image(
              pw.MemoryImage(bytes),
              width: logoSize,
              height: logoSize,
              fit: pw.BoxFit.contain,
            );
          } else {
            // Unsupported format
            return pw.Container(
              width: logoSize,
              height: logoSize,
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300, width: 1),
                borderRadius: pw.BorderRadius.circular(8 * scale),
              ),
              child: pw.Center(
                child: pw.Text(
                  'Unsupported\nFormat',
                  style: pw.TextStyle(
                    fontSize: 8 * scale,
                    color: PdfColors.grey600,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
            );
          }
        } else {
          // File doesn't exist
          return pw.Container(
            width: logoSize,
            height: logoSize,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300, width: 1),
              borderRadius: pw.BorderRadius.circular(8 * scale),
            ),
            child: pw.Center(
              child: pw.Text(
                'File Not\nFound',
                style: pw.TextStyle(
                  fontSize: 8 * scale,
                  color: PdfColors.grey600,
                ),
                textAlign: pw.TextAlign.center,
              ),
            ),
          );
        }
      }
    } catch (e) {
      // Error loading image
      return pw.Container(
        width: logoSize,
        height: logoSize,
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300, width: 1),
          borderRadius: pw.BorderRadius.circular(8 * scale),
        ),
        child: pw.Center(
          child: pw.Text(
            'Error\nLoading',
            style: pw.TextStyle(fontSize: 8 * scale, color: PdfColors.grey600),
            textAlign: pw.TextAlign.center,
          ),
        ),
      );
    }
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

    // Separate measurements into shirt and trouser categories
    final shirtMeasurements = <String, String>{};
    final trouserMeasurements = <String, String>{};

    // Filter out measurements with zero or empty values and categorize
    for (final entry in allMeasurements.entries) {
      final key = entry.key;
      final value = entry.value.trim();

      if (value.isEmpty) continue;
      final numericValue = double.tryParse(value);
      if (numericValue != null && numericValue == 0) continue;

      // Exclude turban and shoe measurements
      if (key.toLowerCase() == 'turban' || key.toLowerCase() == 'shoe')
        continue;

      // Categorize measurements
      if (_isShirtMeasurement(key)) {
        shirtMeasurements[key] = value;
      } else if (_isTrouserMeasurement(key)) {
        trouserMeasurements[key] = value;
      }
    }

    if (shirtMeasurements.isEmpty && trouserMeasurements.isEmpty) {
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
        pw.SizedBox(height: 8 * scale),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // Shirt measurements (left column)
            pw.Expanded(
              child: _buildMeasurementColumn('Shirt', shirtMeasurements, scale),
            ),
            pw.SizedBox(width: 16 * scale),
            // Trouser measurements (right column)
            pw.Expanded(
              child: _buildMeasurementColumn(
                'Trouser',
                trouserMeasurements,
                scale,
              ),
            ),
          ],
        ),
      ],
    );
  }

  bool _isShirtMeasurement(String key) {
    final shirtKeys = {
      'Sherwani Length',
      'Coat Length',
      'Waistcoat Length',
      'Kurta Length',
      'Shoulder',
      'Arm',
      'Chest',
      'Belly',
      'Hip',
      'Crossback',
      'Neck',
    };
    return shirtKeys.contains(key);
  }

  bool _isTrouserMeasurement(String key) {
    final trouserKeys = {
      'Length',
      'Waist',
      'Thigh',
      'Knee',
      'Lower leg',
      'Bottom',
    };
    return trouserKeys.contains(key);
  }

  pw.Widget _buildMeasurementColumn(
    String title,
    Map<String, String> measurements,
    double scale,
  ) {
    if (measurements.isEmpty) {
      return pw.SizedBox();
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title,
          style: pw.TextStyle(
            fontSize: 12 * scale,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.grey600,
          ),
        ),
        pw.SizedBox(height: 4 * scale),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: measurements.entries.map((entry) {
            final value = entry.value;
            final isNumeric = double.tryParse(value) != null;
            final displayValue = isNumeric ? '$value"' : value;
            return pw.Container(
              margin: pw.EdgeInsets.only(bottom: 3 * scale),
              child: pw.Text(
                '${entry.key}: $displayValue',
                style: pw.TextStyle(fontSize: 14 * scale),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  double _calculateContentHeight(
    OrderDetail order,
    double contentWidth,
    double scale, {
    bool includeNotes = true,
  }) {
    double totalHeight = 0;

    // Header height
    totalHeight += 60 * scale; // Logo height
    totalHeight += 12 * scale; // Space after logo
    totalHeight += 40 * scale; // Order info rows
    totalHeight += 8 * scale; // Initial spacing

    // Garments section
    if (order.garments.isNotEmpty) {
      totalHeight += 20 * scale; // "Garments:" text
      totalHeight += 6 * scale; // Space after text
      totalHeight += _estimateGarmentsHeight(order, contentWidth, scale);
      totalHeight += 12 * scale; // Space after garments
    }

    // Measurements section
    final allMeasurements = <String, String>{};
    if (order.orderMeasurements.isNotEmpty) {
      allMeasurements.addAll(order.orderMeasurements);
    }
    for (final garment in order.garments) {
      if (garment.measurements.isNotEmpty) {
        allMeasurements.addAll(garment.measurements);
      }
    }

    // Filter measurements
    final shirtMeasurements = <String, String>{};
    final trouserMeasurements = <String, String>{};

    for (final entry in allMeasurements.entries) {
      final key = entry.key;
      final value = entry.value.trim();

      if (value.isEmpty) continue;
      final numericValue = double.tryParse(value);
      if (numericValue != null && numericValue == 0) continue;

      if (key.toLowerCase() == 'turban' || key.toLowerCase() == 'shoe')
        continue;

      if (_isShirtMeasurement(key)) {
        shirtMeasurements[key] = value;
      } else if (_isTrouserMeasurement(key)) {
        trouserMeasurements[key] = value;
      }
    }

    if (shirtMeasurements.isNotEmpty || trouserMeasurements.isNotEmpty) {
      totalHeight += 20 * scale; // "Measurements:" text
      totalHeight += 8 * scale; // Space after text
      totalHeight += _estimateMeasurementsHeight(
        shirtMeasurements,
        trouserMeasurements,
        scale,
      );
      totalHeight += 12 * scale; // Space after measurements
    }

    // Notes section (if included and has content)
    if (includeNotes && order.notes != null && order.notes!.isNotEmpty) {
      totalHeight += 20 * scale; // "Notes:" text
      totalHeight += 6 * scale; // Space after text
      totalHeight += _estimateNotesHeight(order.notes!, contentWidth, scale);
    }

    return totalHeight;
  }

  double _estimateGarmentsHeight(
    OrderDetail order,
    double width,
    double scale,
  ) {
    if (order.garments.isEmpty) return 0;

    final double pillWidth = 120 * scale;
    final double pillHeight = 24 * scale;
    final double spacing = 8 * scale;
    final double runSpacing = 6 * scale;

    final int itemsPerRow = ((width - 20 * scale) / (pillWidth + spacing))
        .floor();
    if (itemsPerRow <= 0) return pillHeight; // At least one row

    final int rows = ((order.garments.length + itemsPerRow - 1) ~/ itemsPerRow);
    return rows * (pillHeight + runSpacing) - runSpacing;
  }

  double _estimateMeasurementsHeight(
    Map<String, String> shirtMeasurements,
    Map<String, String> trouserMeasurements,
    double scale,
  ) {
    final double lineHeight = 14 * scale;
    final double sectionSpacing =
        20 * scale; // Space between shirt and trouser sections

    final int shirtLines = shirtMeasurements.isNotEmpty
        ? shirtMeasurements.length + 2
        : 0; // +2 for title and spacing
    final int trouserLines = trouserMeasurements.isNotEmpty
        ? trouserMeasurements.length + 2
        : 0;

    return (shirtLines + trouserLines) * lineHeight + sectionSpacing;
  }

  double _estimateNotesHeight(String notes, double width, double scale) {
    final double fontSize = 12 * scale;
    final double lineHeight = fontSize * 1.2;
    final int charsPerLine = (width / (fontSize * 0.6)).floor();

    final int lines = (notes.length / charsPerLine).ceil();
    return lines * lineHeight;
  }

  pw.Widget _buildNotesSection(String? notes, double scale) {
    if (notes == null || notes.isEmpty) {
      return pw.SizedBox();
    }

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
        pw.SizedBox(height: 6 * scale),
        pw.Container(
          width: double.infinity,
          child: pw.Text(notes, style: pw.TextStyle(fontSize: 12 * scale)),
        ),
      ],
    );
  }
}
