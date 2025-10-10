<!-- f21047a2-0520-4b6a-931a-5c8bf7623fce 06cda84d-6be0-4f3f-9524-9f8756e7849b -->
# Job Sheet Layout Fixes

## Problem Summary

1. **Job Sheet Edit/Preview Screen**: Measurement pills have constant white background instead of dynamic theming
2. **Printed Job Sheet Garments**: Currently displayed as full-width cards, should be compact pills like measurements in preview
3. **Printed Job Sheet Measurements**: Should match the pill style shown in preview/edit screen
4. **PDF Header Scaling**: Should auto-fit to max 20% of page height while maintaining aspect ratio
5. **Notes Section**: Should always reserve 25% space at bottom even when empty

## Implementation Plan

### 1. Fix Measurement Pills Background in Job Sheet Edit Screen

**File**: `lib/features/orders/presentation/screens/orders/job_sheet_edit_screen.dart`

**Change in `_buildMeasurementsSection` method (lines 293-310)**:

- Remove hardcoded `Colors.grey.shade100` background
- Use `Theme.of(context).colorScheme.surfaceVariant` for dynamic theming
- Update border color to use theme as well
```dart
// Current (line 299):
color: Colors.grey.shade100,

// Change to:
color: Theme.of(context).colorScheme.surfaceVariant,

// Current (line 301):
border: Border.all(color: Colors.grey.shade300),

// Change to:
color: Theme.of(context).colorScheme.outline.withOpacity(0.3),
```


### 2. Redesign Garments Display in PDF as Compact Pills

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

**Update `_buildGarmentsWithMeasurements` method (lines 805-816)**:

- Change section title to just "Garments:"
- Replace vertical list of cards with `pw.Wrap` of compact pills
- Display garments similar to measurement pills

**Replace `_buildGarmentCard` method (lines 820-892)** with new compact pill approach:

- Create garment pills showing: "Qty × Garment Name"
- Use `pw.Wrap` with spacing for responsive layout
- Style similar to measurement pills with background and border

### 3. Update Measurements Display in PDF to Match Preview Pills

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

**Modify measurement rendering in `_buildGarmentCard`** (currently lines 865-887):

- Extract measurements to separate section after garments
- Create `_buildMeasurementsPills` method
- Combine all measurements from all garments plus order measurements
- Display as pills with proper styling matching preview

### 4. Implement Header Auto-Scaling with 20% Max Height

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

**Update `_buildPdfHeader` method (lines 226-350)**:

- Add max height constraint: `pageFormat.height * 0.2`
- Calculate header height: `min(pageFormat.width / aspectRatio, maxHeight)`
- Ensure aspect ratio is maintained while respecting max height
- Update both image and SVG rendering logic

### 5. Reserve 25% Space for Notes Section (Always)

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

**Update `_generateTailorPdf` method (lines 152-207)**:

- Calculate available content height: `pageFormat.height * 0.55` (100% - 20% header - 25% notes)
- Always add notes section widget with minimum height
- Use `pw.Container` with fixed height for notes area
- Display placeholder text if no notes entered: "Notes: (space for tailor notes)"

## Layout Breakdown for Printed Job Sheet

```
┌─────────────────────────────┐
│  Header (20% max height)    │
├─────────────────────────────┤
│                             │
│  Order Info                 │
│  Customer Info              │
│  Delivery Date              │
│                             │
│  Garments: [pill] [pill]    │
│                             │
│  Measurements: [pill] [pill]│
│            [pill] [pill]    │
│                             │
│  (Dynamic content - 55%)    │
│                             │
├─────────────────────────────┤
│  Notes: (25% space)         │
│                             │
│                             │
└─────────────────────────────┘
```

## Files to Modify

1. `lib/features/orders/presentation/screens/orders/job_sheet_edit_screen.dart` - Fix measurement pills theming
2. `lib/features/printing/domain/printers/pdf_printer.dart` - Redesign PDF layout with pills, header scaling, and notes space

### To-dos

- [ ] Update measurement pills background color in job sheet edit screen to use dynamic theming
- [ ] Implement PDF header auto-scaling with 20% max page height constraint
- [ ] Redesign garments display in PDF as compact pills using pw.Wrap
- [ ] Update measurements display in PDF to match preview pill style
- [ ] Reserve 25% space at bottom for notes section (always, even when empty)