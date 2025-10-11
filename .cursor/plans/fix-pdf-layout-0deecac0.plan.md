<!-- 0deecac0-28bb-4bb4-b386-1255a2ee443b f9d15b51-3ac5-4702-aa44-4210e5ccf417 -->
# Fix PDF Layout Overflow Issues

## Problem Summary

Content leaks from bottom, right, and edges due to: zero A4 margins, edge-to-edge headers, inconsistent padding, incorrect notes height calculation, and no overflow protection.

## Implementation Plan

### 1. Fix Page Format Margins

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

Replace zero-margin A4 format:

```dart
// Line 37 - Current (WRONG)
static const PdfPageFormat a4Format = PdfPageFormat.a4;

// Fix - Add proper margins
static final PdfPageFormat a4Format = PdfPageFormat(
  PdfPageFormat.a4.width,
  PdfPageFormat.a4.height,
  marginAll: 20,  // 20pt margin on all sides
);
```

### 2. Fix Header Width to Respect Margins

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

Update `_buildShopHeader()` (line 418-423):

```dart
// Remove explicit width, let it respect page margins
return pw.Container(
  // width: pageFormat.width,  ❌ REMOVE THIS
  padding: const pw.EdgeInsets.all(8),
  decoration: pw.BoxDecoration(
    border: pw.Border.all(color: PdfColors.black, width: 1),
  ),
  // ... rest
```

Update `_buildPdfHeader()` custom header containers (lines 271, 300, 335):

- Remove `width: pageFormat.width` 
- Let container auto-size to available width (respects page margins)

### 3. Implement Unified Padding System

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

**Tailor PDF** (lines 168-208):

- Remove `pw.Padding` wrapper (line 180-196)
- Page margins now handle edge spacing
- Keep only logical spacing between sections
```dart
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
          
          _buildWatermark(order),
          pw.SizedBox(height: 16),
          
          _buildTopInfoGrid(order),
          pw.SizedBox(height: 16),
          
          _buildGarmentsPills(order, pageFormat),
          pw.SizedBox(height: 16),
          
          _buildMeasurementsPills(order, pageFormat),
          
          pw.Spacer(),
          
          _buildNotesSection(order, notesHeight),
        ],
      );
    },
  ),
);
```


**Customer PDF** (lines 107-137):

- Same structure, no extra padding needed

### 4. Fix Notes Section Height Calculation

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

Update notes height calculation (line 166):

```dart
// Current (WRONG) - uses total page height
final notesHeight = pageFormat.height * 0.25;

// Fix - use available height (subtract margins)
final availableHeight = pageFormat.height - pageFormat.marginTop - pageFormat.marginBottom;
final notesHeight = availableHeight * 0.20;  // 20% of available space
```

### 5. Fix Notes Section Padding

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

Update `_buildNotesSection()` (lines 914-940):

```dart
// Remove horizontal padding (page margins handle it)
pw.Widget _buildNotesSection(OrderDetail order, double notesHeight) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Text(
        'Notes:',
        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
      ),
      pw.SizedBox(height: 4),
      pw.Container(
        width: double.infinity,
        height: notesHeight - 24,
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey400),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Text(
          order.notes ?? '',
          style: pw.TextStyle(fontSize: 11),
        ),
      ),
    ],
  );
}
```

### 6. Add Bottom Margin Safety

Already addressed by adding `marginAll: 20` to page format in step 1. Notes section will respect this margin automatically.

### 7. Fix Wrap Widget Overflow Protection

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

Update `_buildMeasurementsPills()` and `_buildGarmentsPills()`:

```dart
// Wrap already handles line breaks, but ensure it doesn't overflow
// No changes needed - Wrap respects parent constraints
// Page margins now provide proper constraints
```

### 8. Fix Customer PDF Footer Width

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

Update `_buildCustomerFooter()` (line 945):

```dart
pw.Widget _buildCustomerFooter() {
  return pw.Container(
    // width: double.infinity,  ❌ REMOVE to respect margins
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.black, width: 1),
    ),
    // ... rest
```

## Files Changed

- `lib/features/printing/domain/printers/pdf_printer.dart` (single file, multiple sections)

## Testing Validation

After implementation:

1. Generate tailor PDF with many measurements - verify no right overflow
2. Generate tailor PDF with long notes - verify no bottom overflow  
3. Generate customer receipt - verify margins on all sides
4. Test with custom header image - verify no edge bleeding
5. Test thermal format - ensure still works (already has margins)

### To-dos

- [ ] Add 20pt margins to A4 page format definition
- [ ] Remove explicit width from _buildShopHeader and _buildPdfHeader containers
- [ ] Remove pw.Padding wrapper from tailor PDF content (rely on page margins)
- [ ] Recalculate notes section height using available height (subtract margins)
- [ ] Remove horizontal padding from _buildNotesSection (page margins handle it)
- [ ] Remove width constraint from _buildCustomerFooter to respect margins