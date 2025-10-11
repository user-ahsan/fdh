<!-- 78033fb4-aee7-4d34-8f05-bdc5fbf9970c 4140cca9-6e06-43f9-aa69-1bab24c0f59b -->
# Production-Grade Job Sheet Printing System

## Current Analysis

The existing job sheet printing (`lib/features/printing/domain/printers/pdf_printer.dart`) has these issues:

**Problems:**

- Fixed 25% notes area can clash with overflowing content (garments/measurements pills)
- No dynamic space calculation or content shrinking
- Pills can overflow page boundaries
- Header size is hardcoded (10-20%) without user control
- No intelligent layout algorithm for production use

**Current Flow:**

1. `_generateTailorPdf()` creates `pw.MultiPage` with A4 format
2. Builds header (~10-20% of page)
3. Adds order/customer/delivery info
4. Renders garments pills (can overflow)
5. Renders measurements pills (can overflow)  
6. Shows notes box at fixed 25% height

## Solution: Intelligent Space Allocation Algorithm

### Core Principles

1. **Notes Area**: Minimum 25% reserved at bottom, expands if content fits
2. **Content Overflow**: Dynamically shrink fonts/pill sizes to fit single page
3. **Header**: User-configurable max height (10-30%) with aspect ratio preservation

### Implementation Strategy

## Changes to `lib/features/printing/domain/printers/pdf_printer.dart`

### 1. Add Space Calculation Engine

Create helper method to calculate available space and determine scaling:

```dart
/// Calculate layout metrics for intelligent space allocation
_LayoutMetrics _calculateLayoutMetrics(
  OrderDetail order, 
  PdfPageFormat pageFormat,
  double headerHeight,
) {
  final pageHeight = pageFormat.height;
  final contentWidth = pageFormat.width - 48; // 24px margins
  
  // Reserve minimum 25% for notes
  final minNotesHeight = pageHeight * 0.25;
  
  // Calculate estimated content height
  final estimatedContentHeight = _estimateContentHeight(order, contentWidth);
  
  // Available space = total - header - notes - margins
  final availableHeight = pageHeight - headerHeight - minNotesHeight - 40; // 40 for spacing
  
  // Calculate scale factor if content exceeds available space
  final scaleFactor = estimatedContentHeight > availableHeight 
      ? availableHeight / estimatedContentHeight 
      : 1.0;
  
  // Notes can expand if content is small
  final actualNotesHeight = estimatedContentHeight * scaleFactor < availableHeight
      ? pageHeight - headerHeight - (estimatedContentHeight * scaleFactor) - 40
      : minNotesHeight;
      
  return _LayoutMetrics(
    scaleFactor: scaleFactor,
    notesHeight: actualNotesHeight,
    contentWidth: contentWidth,
  );
}
```

### 2. Add Configurable Header Height Setting

Add to `SettingsService` (or create in-code setting):

- Default: 15% of page height
- Range: 10-30%
- Preserves aspect ratio within max constraint

Update `_buildPdfHeader()` to use configurable max height instead of hardcoded 0.2.

### 3. Dynamic Content Shrinking

Update pills rendering methods:

**`_buildGarmentsPills()`**:

- Accept `scaleFactor` parameter
- Scale font size: `fontSize: 11 * scaleFactor`
- Scale padding: `horizontal: 8 * scaleFactor, vertical: 5 * scaleFactor`
- Add width constraint: `Container(width: contentWidth)`

**`_buildMeasurementsPills()`**:

- Apply same scaling logic
- Ensure pills wrap within page boundaries

### 4. Refactor `_generateTailorPdf()`

```dart
Future<Uint8List> _generateTailorPdf(
  OrderDetail order,
  PdfPageFormat pageFormat,
) async {
  final doc = pw.Document();
  
  // Determine header height (configurable 10-30%, default 15%)
  final headerHeightPercent = SettingsService.pdfHeaderHeightPercent ?? 0.15;
  final estimatedHeaderHeight = pageFormat.height * headerHeightPercent;
  
  // Calculate intelligent layout
  final metrics = _calculateLayoutMetrics(order, pageFormat, estimatedHeaderHeight);
  
  doc.addPage(
    pw.Page( // Changed from MultiPage to Page for precise control
      pageFormat: pageFormat,
      margin: pw.EdgeInsets.zero,
      build: (context) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // Header with dynamic height
            _buildHeader(order, pageFormat, estimatedHeaderHeight),
            
            // Content with scaling
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 24),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _buildOrderInfo(order, metrics.scaleFactor),
                  pw.SizedBox(height: 6 * metrics.scaleFactor),
                  _buildCustomerInfo(order, metrics.scaleFactor),
                  pw.SizedBox(height: 6 * metrics.scaleFactor),
                  _buildDeliveryInfo(order, metrics.scaleFactor),
                  pw.SizedBox(height: 8 * metrics.scaleFactor),
                  _buildGarmentsPills(order, metrics),
                  pw.SizedBox(height: 8 * metrics.scaleFactor),
                  _buildMeasurementsPills(order, metrics),
                ],
              ),
            ),
            
            pw.Spacer(),
            
            // Notes area (minimum 25%, can expand)
            _buildNotesSection(order, metrics.notesHeight),
          ],
        );
      },
    ),
  );
  
  return doc.save();
}
```

### 5. Create Layout Metrics Class

```dart
class _LayoutMetrics {
  final double scaleFactor;
  final double notesHeight;
  final double contentWidth;
  
  _LayoutMetrics({
    required this.scaleFactor,
    required this.notesHeight,
    required this.contentWidth,
  });
}
```

### 6. Content Height Estimation

```dart
double _estimateContentHeight(OrderDetail order, double width) {
  double height = 0;
  
  // Order/customer/delivery info: ~80px
  height += 80;
  
  // Garments pills: estimate rows
  final garmentPillWidth = 120; // average pill width
  final pillsPerRow = (width / (garmentPillWidth + 8)).floor();
  final garmentRows = (order.garments.length / pillsPerRow).ceil();
  height += garmentRows * 35; // pill height + spacing
  
  // Measurements pills
  final totalMeasurements = order.orderMeasurements.length + 
      order.garments.fold(0, (sum, g) => sum + g.measurements.length);
  final measurementRows = (totalMeasurements / pillsPerRow).ceil();
  height += measurementRows * 35;
  
  // Spacing
  height += 40;
  
  return height;
}
```

## Configuration Options

### Add to SettingsService (if needed)

```dart
// PDF header height percentage (0.1 to 0.3)
static double? pdfHeaderHeightPercent;
```

Or use constant:

```dart
static const double _pdfHeaderHeightPercent = 0.15; // 15% default
```

## Testing Considerations

**Test Cases:**

1. Small order (2 garments, few measurements) → Notes expands beyond 25%
2. Large order (15+ garments, many measurements) → Content shrinks, notes stays at 25%
3. Custom header at 10%, 15%, 20%, 30% → Aspect ratio preserved
4. Empty notes → Border shows for handwriting
5. Long notes text → Fits within allocated space

## File Changes Summary

- `lib/features/printing/domain/printers/pdf_printer.dart` (main changes)
- `lib/shared/services/core/settings_service.dart` (optional: add header height config)

### To-dos

- [ ] Create _LayoutMetrics class to hold scaleFactor, notesHeight, and contentWidth
- [ ] Implement _estimateContentHeight() method to calculate pills layout height
- [ ] Implement _calculateLayoutMetrics() for intelligent space allocation with min 25% notes
- [ ] Add configurable header height (10-30% range, default 15%) to SettingsService or as constant
- [ ] Update _buildPdfHeader() to use configurable max height with aspect ratio preservation
- [ ] Update _buildGarmentsPills() to accept LayoutMetrics and apply scaling to fonts/padding
- [ ] Update _buildMeasurementsPills() to accept LayoutMetrics and apply scaling to fonts/padding
- [ ] Update _buildOrderInfo, _buildCustomerInfo, _buildDeliveryInfo to accept scaleFactor
- [ ] Refactor _generateTailorPdf() to use calculated metrics, change from MultiPage to Page
- [ ] Update notes section to use dynamic height from metrics (min 25%, can expand)
- [ ] Test with small orders (notes expands) and large orders (content shrinks)