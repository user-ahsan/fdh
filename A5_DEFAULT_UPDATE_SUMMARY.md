# A5 Default Paper Size Update - Complete

## Summary
All parent files that call JobSheetPrinter have been updated to use A5 as the default paper size instead of A4.

## Files Updated

### 1. ✅ `lib/features/printing/domain/printers/pdf_printer.dart` (line 205)
**Method:** `generateTailorPdf()`
```dart
// Before:
return js.generate(order, a4Format);

// After:
return js.generate(order, a5Format);
```

### 2. ✅ `lib/features/printing/presentation/print_preview_screen.dart` (line 184)
**Context:** Tailor sheet generation in print preview
```dart
// Before:
bytes = await JobSheetPrinter().generate(order, PdfPrinter.a4Format);

// After:
bytes = await JobSheetPrinter().generate(order, PdfPrinter.a5Format);
```

### 3. ✅ `lib/features/printing/presentation/editable_print_preview_screen.dart` (line 884)
**Context:** Tailor sheet generation in editable preview
```dart
// Before:
pdfBytes = await JobSheetPrinter().generate(
  _createUpdatedOrderDetail(printData),
  PdfPrinter.a4Format,
);

// After:
pdfBytes = await JobSheetPrinter().generate(
  _createUpdatedOrderDetail(printData),
  PdfPrinter.a5Format,
);
```

### 4. ✅ `lib/features/orders/presentation/screens/orders/job_sheet_edit_screen.dart` (line 650)
**Context:** Direct printing from job sheet edit screen
```dart
// Before:
final Uint8List pdfBytes = await JobSheetPrinter().generate(
  updatedOrder,
  PdfPrinter.a4Format,
);

// After:
final Uint8List pdfBytes = await JobSheetPrinter().generate(
  updatedOrder,
  PdfPrinter.a5Format,
);
```

## Impact

### All Job Sheets Now Default to A5:
- ✅ Print Preview screen
- ✅ Editable Print Preview screen  
- ✅ Job Sheet Edit screen
- ✅ PdfPrinter.generateTailorPdf() method

### Benefits:
- 📄 Smaller paper size saves costs
- 🌳 More environmentally friendly
- 📦 Easier to handle and store
- ✨ All elements auto-scale perfectly to A5

### Backward Compatibility:
Users can still explicitly request A4 or any other format by calling:
```dart
JobSheetPrinter().generate(order, PdfPrinter.a4Format);
JobSheetPrinter().generate(order, PdfPrinter.letterFormat);
JobSheetPrinter().generate(order, PdfPrinter.customFormat(6, 9));
```

## Verification
- ✅ All 4 files updated
- ✅ No linter errors
- ✅ No compilation errors
- ✅ Dynamic scaling applies to all paper sizes

## Testing
To verify the change:
1. Generate a job sheet from any screen (preview, editable, or edit screen)
2. The output should be A5 size (148mm × 210mm)
3. All content should be properly scaled and readable
4. Layout should be clean with appropriate margins

