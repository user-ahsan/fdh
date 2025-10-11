<!-- fc557874-dc30-4b36-b5ab-a950dd01409d a0ea55b9-781e-44ef-b78c-cefd4918fa8f -->
# Dynamic Job Sheet Sizing Implementation

## Overview

Add comprehensive dynamic sizing to job sheet printing that automatically adjusts all elements based on paper format, supporting A4, A5, and custom sizes in inches.

## Changes Required

### 1. Update `JobSheetPrinter` class (`lib/features/printing/domain/printers/job_sheet_printer.dart`)

**Add custom paper size support:**

- Add helper method `inchesToPdfPoints(double inches)` to convert inches to PDF points
- Add predefined constants for common sizes (Letter, Legal) in addition to A4/A5
- Add static method to create custom PdfPageFormat from inches

**Implement percentage-based margins:**

- Replace fixed margin logic with percentage-based calculations
- Add minimum margin constraints that can shrink when needed
- Scale margins proportionally: larger for big pages (A4), tighter for small pages (A5)

**Dynamic font scaling system:**

- Create a scale factor calculation based on paper size (reference: A4 = 1.0, A5 = 0.75, scale proportionally for custom)
- Apply scale to ALL font sizes: header (18 → 14 on A5), body (12 → 9 on A5), pills (11 → 8 on A5)
- Scale padding/spacing values: all EdgeInsets, SizedBox heights, gaps

**Update header scaling:**

- Scale header height percentage based on paper size
- Ensure custom PDF headers scale their fonts if using text-based headers
- Adjust logo/image sizes in default shop header proportionally

**Update body content scaling:**

- Scale top info grid fonts (order number, customer name, phone, dates)
- Scale garment pills: font size, padding, border radius, spacing
- Scale measurements pills: font size, padding, border radius, spacing
- Scale notes section: title font, content font, min height constraints

**Modify `generate()` method:**

- Change default from `a4Format` to `a5Format` (reference line 174 in pdf_printer.dart)
- Ensure all calculations use the dynamic scale factor
- Update two-pass estimation to account for scaled elements

### 2. Update `PdfPrinter` class (`lib/features/printing/domain/printers/pdf_printer.dart`)

**Add custom paper size utilities:**

- Add static method `customFormat(double widthInches, double heightInches)` 
- Add predefined Letter (8.5×11) and Legal (8.5×14) format constants
- Keep existing A4 and A5 formats

**Update default formats:**

- Change `generateTailorPdf()` to use `a5Format` instead of `a4Format` (line 174)
- Ensure `generateTailorPdfWithFormat()` properly passes format to JobSheetPrinter

### 3. Update Preview Screens

**Update `print_preview_screen.dart` (line 184):**

- Change default from `PdfPrinter.a4Format` to `PdfPrinter.a5Format`

**Update `editable_print_preview_screen.dart` (line 884):**

- Change default from `PdfPrinter.a4Format` to `PdfPrinter.a5Format`

## Technical Details

### Scale Factor Formula

```dart
double _calculateScaleFactor(PdfPageFormat format) {
  final referenceArea = PdfPageFormat.a4.width * PdfPageFormat.a4.height;
  final currentArea = format.width * format.height;
  return sqrt(currentArea / referenceArea).clamp(0.5, 1.5);
}
```

### Margin Calculation

```dart
// Percentage-based: 5% of page dimension, minimum 0.5cm
final horizontalMargin = max(format.width * 0.05, mmToPdfPoints(5));
final verticalMargin = max(format.height * 0.05, mmToPdfPoints(5));
```

### Font Scaling

All font sizes multiply by scale factor:

- Header business name: `18 * scale`
- Section titles: `12 * scale`  
- Body text: `11 * scale`
- Small text: `10 * scale`

## Files to Modify

1. `lib/features/printing/domain/printers/job_sheet_printer.dart` (main implementation)
2. `lib/features/printing/domain/printers/pdf_printer.dart` (utilities + default change)
3. `lib/features/printing/presentation/print_preview_screen.dart` (default change)
4. `lib/features/printing/presentation/editable_print_preview_screen.dart` (default change)

### To-dos

- [ ] Add custom paper size support methods (inches conversion, Letter/Legal constants, custom format creator) to PdfPrinter
- [ ] Implement dynamic scale factor calculation in JobSheetPrinter based on paper area
- [ ] Replace fixed margins with percentage-based calculations with minimum constraints
- [ ] Apply scale factor to all font sizes throughout job sheet (header, body, pills, notes)
- [ ] Apply scale factor to all padding, spacing, gaps, and SizedBox heights
- [ ] Update header rendering to scale proportionally (height, logos, text)
- [ ] Change default paper format from A4 to A5 in all print preview screens
- [ ] Verify scaling works correctly across A4, A5, and custom paper sizes