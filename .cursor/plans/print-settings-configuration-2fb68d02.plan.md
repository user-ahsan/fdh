<!-- 2fb68d02-6bbd-4e8b-a850-7ddea97de4dd f9e15a1c-53df-453e-b5b2-0dcd727fb58d -->
# Print Settings Configuration Implementation

## Overview

Add production-ready print configuration settings to the Tools screen, including watermark controls and flexible page size options that work gracefully across all printing scenarios.

## Implementation Steps

### 1. Add Settings Service Support

**File: `lib/shared/services/core/settings_service.dart`**

Add new setting keys and getters/setters for:

- Watermark settings (receipt and job sheet):
  - `_receiptWatermarkEnabledKey`, `_jobSheetWatermarkEnabledKey` (bool toggles)
  - `_receiptWatermarkTextKey`, `_jobSheetWatermarkTextKey` (String custom text)
  - `_receiptWatermarkOpacityKey`, `_jobSheetWatermarkOpacityKey` (double 0.0-1.0)

- Page size settings (global):
  - `_printPageSizeTypeKey` (String: 'a4', 'a5', 'letter', 'legal', 'custom')
  - `_printCustomWidthKey`, `_printCustomHeightKey` (double values)
  - `_printCustomUnitKey` (String: 'inches', 'mm', 'cm')

Add static getters with defaults:

```dart
// Watermark - Receipt
static bool get receiptWatermarkEnabled => _prefs?.getBool(_receiptWatermarkEnabledKey) ?? false;
static String get receiptWatermarkText => _prefs?.getString(_receiptWatermarkTextKey) ?? businessName;
static double get receiptWatermarkOpacity => _prefs?.getDouble(_receiptWatermarkOpacityKey) ?? 0.05;

// Watermark - Job Sheet  
static bool get jobSheetWatermarkEnabled => _prefs?.getBool(_jobSheetWatermarkEnabledKey) ?? false;
static String get jobSheetWatermarkText => _prefs?.getString(_jobSheetWatermarkTextKey) ?? businessName;
static double get jobSheetWatermarkOpacity => _prefs?.getDouble(_jobSheetWatermarkOpacityKey) ?? 0.05;

// Page Size
static String get printPageSizeType => _prefs?.getString(_printPageSizeTypeKey) ?? 'a5';
static double get printCustomWidth => _prefs?.getDouble(_printCustomWidthKey) ?? 5.83;
static double get printCustomHeight => _prefs?.getDouble(_printCustomHeightKey) ?? 8.27;
static String get printCustomUnit => _prefs?.getString(_printCustomUnitKey) ?? 'inches';
```

Add corresponding setter methods that do NOT sync to remote (local-only per requirements).

### 2. Add Page Format Helper Method

**File: `lib/features/printing/domain/printers/pdf_printer.dart`**

Add static method to get page format based on settings:

```dart
static PdfPageFormat getConfiguredPageFormat() {
  final type = SettingsService.printPageSizeType;
  
  switch (type) {
    case 'a4':
      return a4Format;
    case 'a5':
      return a5Format;
    case 'letter':
      return letterFormat;
    case 'legal':
      return legalFormat;
    case 'custom':
      final width = SettingsService.printCustomWidth;
      final height = SettingsService.printCustomHeight;
      final unit = SettingsService.printCustomUnit;
      
      // Convert to inches based on unit
      double widthInches, heightInches;
      if (unit == 'mm') {
        widthInches = width / 25.4;
        heightInches = height / 25.4;
      } else if (unit == 'cm') {
        widthInches = width / 2.54;
        heightInches = height / 2.54;
      } else {
        widthInches = width;
        heightInches = height;
      }
      
      return customFormat(widthInches, heightInches);
    default:
      return a5Format; // fallback
  }
}
```

### 3. Update Receipt Watermark Logic

**File: `lib/features/printing/domain/printers/pdf_printer.dart`**

Update `_buildWatermark` method (line 107-140):

```dart
pw.Widget _buildWatermark(OrderDetail order, PdfPageFormat pageFormat) {
  // Check if watermark is enabled for receipts
  if (!SettingsService.receiptWatermarkEnabled) {
    return pw.SizedBox();
  }
  
  final watermarkText = SettingsService.receiptWatermarkText.isEmpty 
      ? (order.shopName ?? SettingsService.businessName)
      : SettingsService.receiptWatermarkText;
      
  if (watermarkText.isEmpty) return pw.SizedBox();

  final opacity = SettingsService.receiptWatermarkOpacity.clamp(0.01, 1.0);

  return pw.Container(
    alignment: pw.Alignment.center,
    height: 0,
    child: pw.Stack(
      children: [
        pw.Positioned(
          left: 0,
          right: 0,
          top: _clampDouble(pageFormat.height * 0.45, 120, 220),
          child: pw.Center(
            child: pw.Opacity(
              opacity: opacity,
              child: pw.Transform.rotate(
                angle: -0.5,
                child: pw.Text(
                  watermarkText,
                  style: pw.TextStyle(
                    fontSize: 72,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
```

### 4. Add Job Sheet Watermark Support

**File: `lib/features/printing/domain/printers/job_sheet_printer.dart`**

Add watermark method similar to receipt (after line 262):

```dart
pw.Widget _buildWatermark(OrderDetail order, PdfPageFormat pageFormat, double scale) {
  if (!SettingsService.jobSheetWatermarkEnabled) {
    return pw.SizedBox();
  }
  
  final watermarkText = SettingsService.jobSheetWatermarkText.isEmpty 
      ? (order.shopName ?? SettingsService.businessName)
      : SettingsService.jobSheetWatermarkText;
      
  if (watermarkText.isEmpty) return pw.SizedBox();

  final opacity = SettingsService.jobSheetWatermarkOpacity.clamp(0.01, 1.0);

  return pw.Container(
    alignment: pw.Alignment.center,
    height: 0,
    child: pw.Stack(
      children: [
        pw.Positioned(
          left: 0,
          right: 0,
          top: _clampDouble(pageFormat.height * 0.45, 120, 220),
          child: pw.Center(
            child: pw.Opacity(
              opacity: opacity,
              child: pw.Transform.rotate(
                angle: -0.5,
                child: pw.Text(
                  watermarkText,
                  style: pw.TextStyle(
                    fontSize: 72 * scale,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.grey,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
```

Add watermark to the page build (around line 220):

```dart
children: [
  pw.SizedBox(height: 8 * finalScale),
  _buildWatermark(order, pageFormat, finalScale), // Add this
  _buildTopInfoGrid(...),
  // ... rest of content
],
```

### 5. Update All Print Calls to Use Configured Format

Replace hardcoded `PdfPrinter.a5Format` with `PdfPrinter.getConfiguredPageFormat()` in:

- `lib/features/orders/presentation/widgets/order_card_widget.dart` (line 719)
- `lib/features/orders/presentation/screens/orders/order_detail_screen.dart` (lines 1433, 1680)
- `lib/features/printing/presentation/editable_print_preview_screen.dart` (lines 1038, 1116)
- `lib/features/printing/presentation/print_preview_screen.dart` (line 187)

### 6. Create Print Settings UI Screen

**New File: `lib/features/orders/presentation/screens/settings/print_settings_screen.dart`**

Create a comprehensive settings screen with:

- **Watermark Section (Receipt)**:
  - Toggle switch for enable/disable
  - Text field for custom watermark text (with business name as placeholder)
  - Slider for opacity (0.01 to 0.3, with percentage display)

- **Watermark Section (Job Sheet)**:
  - Same controls as receipt watermark

- **Page Size Section**:
  - Dropdown for preset sizes (A4, A5, Letter, Legal, Custom)
  - When "Custom" selected, show:
    - Unit selector (Inches, mm, cm)
    - Width input field (with unit label)
    - Height input field (with unit label)
    - Preview dimensions in all units for verification

- **Preview Card**:
  - Show current configuration summary
  - Display actual page dimensions in points/inches

- **Save Button**:
  - Validates inputs (custom dimensions > 0)
  - Saves all settings locally
  - Shows success/error feedback

### 7. Add Navigation to Print Settings

**File: `lib/features/orders/presentation/screens/tools/tools_screen.dart`**

Add new section before "Business Profile" (around line 146):

```dart
_section('Print Settings'),
_nav(
  context,
  'Print Configuration',
  'Configure watermarks and page size for receipts and job sheets',
  Icons.print_outlined,
  () {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const PrintSettingsScreen(),
      ),
    );
  },
),
const Divider(),
```

### 8. Add Input Validation

Ensure the settings screen validates:

- Custom width/height > 0 and < 100 (reasonable limits)
- Opacity between 0.01 and 1.0
- Converts units correctly (mm to inches, cm to inches)
- Shows helpful error messages for invalid inputs

### 9. Update Customer Receipt Generator

**File: `lib/features/printing/domain/printers/pdf_printer.dart`**

Update `generateCustomerPdf` (line 95) to use configured format:

```dart
@override
Future<Uint8List> generateCustomerPdf(OrderDetail order) async {
  return _generateCustomerPdf(order, getConfiguredPageFormat()).timeout(
    const Duration(seconds: 10),
    onTimeout: () {
      throw TimeoutException(
        'PDF generation timed out. This may be due to large images or slow file access.',
      );
    },
  );
}
```

## Testing Considerations

- Test all preset page sizes (A4, A5, Letter, Legal)
- Test custom page sizes in all units (inches, mm, cm)
- Test watermark with various opacity levels (very light to more visible)
- Test with empty/custom watermark text
- Test edge cases (very small/large pages, zero opacity, empty text)
- Verify graceful handling when settings are not initialized
- Ensure backwards compatibility (existing users see defaults)

### To-dos

- [ ] Add watermark and page size settings to SettingsService with getters/setters
- [ ] Add getConfiguredPageFormat() method to PdfPrinter
- [ ] Update receipt watermark logic to use configurable settings
- [ ] Add watermark support to JobSheetPrinter with settings integration
- [ ] Replace hardcoded page formats with getConfiguredPageFormat() in all print locations
- [ ] Create PrintSettingsScreen with watermark and page size configuration UI
- [ ] Add navigation to Print Settings from Tools screen
- [ ] Add input validation and test all configurations