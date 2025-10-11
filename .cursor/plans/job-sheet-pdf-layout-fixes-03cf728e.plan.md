<!-- 03cf728e-efc7-4499-aa3d-a7f106d56b7b e6388919-5b10-4dc7-b9a0-40962377770e -->
# Job Sheet PDF Layout Fixes

## Problems Identified

1. **Header too small**: Currently limited to 10% of page height, needs to be 15-20%
2. **Notes section not visible**: Only shows when notes exist; needs to always show "Notes:" label with bordered area for writing
3. **Measurement pills overflowing**: Pills may leak outside page bounds due to fixed spacing without page-aware constraints

## Solution Approach

### 1. Increase Header Size (10% → 20%)

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

Update header height constraint in three locations:

- **Line 290**: PDF header (currently `pageFormat.height * 0.1`)
- **Line 319**: SVG header (currently `pageFormat.height * 0.1`) 
- **Line 343**: Image header (currently `pageFormat.height * 0.1`)

Change all three to: `pageFormat.height * 0.2`

### 2. Add Always-Visible Notes Section

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

In `_generateTailorPdf` method around lines 205-220:

- Replace conditional notes display with always-visible notes section
- Show "Notes:" label with bordered container
- Reserve appropriate space (approx 25% of page height)
- If notes exist, display them; otherwise show empty bordered area for handwriting
```dart
// Replace lines 205-220 with:
pw.Text(
  'Notes:',
  style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
),
pw.SizedBox(height: 4),
pw.Container(
  width: double.infinity,
  height: pageFormat.height * 0.25,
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
```


### 3. Fix Measurement Pills Overflow

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

The issue is that `pw.Wrap` doesn't have width constraints. Need to wrap it in a `pw.Container` with explicit width:

In `_buildMeasurementsPills` method (lines 906-933):

- Wrap the `pw.Wrap` widget with `pw.Container`
- Set width to `pageFormat.width - 48` (accounting for left/right padding of 24 each)
- Ensure pills respect page boundaries

Note: Will need to pass `pageFormat` parameter to `_buildMeasurementsPills` method.

### 4. Apply Same Fix to Garments Pills

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

Apply identical fix to `_buildGarmentsPills` (lines 841-868) to prevent garment pills from overflowing.

## Implementation Steps

1. Update header height from 10% to 20% in all three rendering locations
2. Modify `_buildMeasurementsPills` to accept `PdfPageFormat` parameter
3. Add width constraint to measurement pills wrap container
4. Modify `_buildGarmentsPills` to accept `PdfPageFormat` parameter  
5. Add width constraint to garment pills wrap container
6. Update calls to both methods to pass `pageFormat`
7. Replace conditional notes with always-visible bordered notes section

### To-dos

- [ ] Update PDF header height from 10% to 20% in three locations (lines 290, 319, 343)
- [ ] Add PdfPageFormat parameter to _buildMeasurementsPills and _buildGarmentsPills methods
- [ ] Add width constraints to Wrap widgets in both pills methods to prevent overflow
- [ ] Update calls to _buildMeasurementsPills and _buildGarmentsPills to pass pageFormat
- [ ] Replace conditional notes with always-visible bordered notes section (lines 205-220)