<!-- 877c107e-b6aa-4559-857e-19a24b759658 b2cf288f-d637-477a-a594-2c9ade9a0c93 -->
# Fix Job Sheet PDF Layout Issues

## Problems to Resolve

1. **Right-side text cutoff** - Order Date/Delivery Date labels truncated as "Orde"/"Deli"
2. **Measurement pills overflow** - Last pills in rows cut off (Kurta, Hip, Knee measurements)
3. **No visible notes section** - Missing 25% bottom area for handwritten notes
4. **Insufficient right padding** - Content too close to page edge

## Implementation Changes

### File: `lib/features/printing/domain/printers/pdf_printer.dart`

#### 1. Fix Right Padding (Lines 159-207)

**Current issue:** Content padding is insufficient, causing right-side overflow.

**Solution:** Increase right padding in the content Padding wrapper:

- Change from `right: 16` to `right: 24` (or higher if needed)
- Ensure all content respects this boundary
```dart
// Around line 177-178 in _generateTailorPdf
pw.Padding(
  padding: const pw.EdgeInsets.only(left: 24, right: 24, top: 8), // Increase right: 24
  child: pw.Column(...)
)
```


#### 2. Fix Date Display Width (Lines 519-575)

**Current issue:** The delivery date section on the right is too wide, causing "Order Date" and "Delivery Date" to truncate.

**Solution:** Reduce the fixed width from 180 to 150-160:

```dart
// Around line 554-555 in _buildTopInfoGrid
pw.SizedBox(
  width: 150, // Change from 180 to 150
  child: pw.Column(...)
)
```

#### 3. Fix Measurement Pills Overflow (Lines 844-903)

**Current issue:** `pw.Wrap` doesn't respect right padding, causing pills to overflow.

**Solution:** Add explicit width constraint to the Wrap widget:

```dart
// Around line 873 in _buildMeasurementsPills
pw.Container(
  width: pageFormat.width - 48, // Match the padding (24 left + 24 right)
  child: pw.Wrap(
    spacing: 8,
    runSpacing: 6,
    children: allMeasurements.entries.map(...)
  ),
)
```

#### 4. Fix Garment Pills Overflow (Lines 798-842)

**Current issue:** Same as measurements - no width constraint.

**Solution:** Add width constraint:

```dart
// Around line 812 in _buildGarmentsPills
pw.Container(
  width: pageFormat.width - 48, // Match the padding
  child: pw.Wrap(
    spacing: 8,
    runSpacing: 6,
    children: order.garments.map(...)
  ),
)
```

#### 5. Ensure Notes Section Visibility (Lines 905-928)

**Current issue:** Notes section exists but may not be properly positioned with Spacer.

**Solution:** Verify the notes section is properly displayed with adequate height:

```dart
// In _generateTailorPdf around line 199
pw.Spacer(), // Pushes notes to bottom

_buildNotesSection(order, notesHeight), // Should be visible
```

**Additional check:** Ensure `notesHeight` calculation (line 172) allocates at least 20% of page:

```dart
final notesHeight = availableHeight * 0.20; // Should be at least 0.20-0.25
```

#### 6. Review Top Info Grid Layout (Lines 519-575)

**Current issue:** Date column too wide causing text truncation.

**Solution:**

- Left column: Order number, customer name, phone (Expanded)
- Right column: Dates with reduced fixed width (150px instead of 180px)
- This prevents "Order Date:" → "Orde" truncation

## Expected Results

✅ Order Date and Delivery Date labels fully visible (no truncation)

✅ All measurement pills visible within page bounds

✅ All garment pills visible within page bounds

✅ Adequate right padding preventing edge overflow

✅ Notes section visible at bottom (20-25% of page height)

✅ Clean, professional layout with proper spacing

## Files Modified

- `lib/features/printing/domain/printers/pdf_printer.dart` - All layout fixes

### To-dos

- [ ] Increase right padding from 16 to 24 in content wrapper
- [ ] Reduce date column width from 180 to 150 to prevent truncation
- [ ] Add width constraint to measurements Wrap widget
- [ ] Add width constraint to garments Wrap widget
- [ ] Ensure notes section is visible with adequate height