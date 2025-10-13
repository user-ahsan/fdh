<!-- 85eea250-47cd-4207-8c5e-a6d8eca57ee1 c3eb3d4a-afa7-4b2e-9bff-161767725885 -->
# Fix Job Sheet Measurements and Printing Flow

## Issues Identified

1. **Measurements not appearing**: The `_showPrintOptions` method in `order_detail_screen.dart` (line 1643-1644) hardcodes empty measurements instead of decoding them from the order
2. **Delivery date showing**: Job sheet displays delivery date which should be removed
3. **Logo too small**: Logo size is currently 60 * scale, needs to be increased
4. **Extra preview screen**: Job sheet goes through `JobSheetEditScreen` instead of directly to print setup

## Implementation Plan

### 1. Fix Missing Measurements in Direct Print Flow

**File**: `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`

At lines 1643-1644, replace:

```dart
final orderMeasurements = <String, String>{}; // Default empty measurements for now
```

With:

```dart
final orderMeasurements = ref.read(ordersDaoProvider).decodeOrderMeasurements(orderWithGarments);
```

This ensures measurements are properly decoded when printing job sheets directly.

### 2. Fix Missing Measurements in Order Card Widget

**File**: `lib/features/orders/presentation/widgets/order_card_widget.dart`

At lines 694-704, add `orderMeasurements` parameter:

```dart
final orderMeasurements = ref.read(ordersDaoProvider).decodeOrderMeasurements(orderWithGarments);

final orderDetail = OrderDetail.fromDatabaseOrder(
  orderWithGarments,
  garments: garmentDetails,
  shopName: SettingsService.businessName,
  shopAddress: SettingsService.businessAddress.isNotEmpty ? SettingsService.businessAddress : null,
  shopPhone: SettingsService.businessPhone.isNotEmpty ? SettingsService.businessPhone : null,
  orderMeasurements: orderMeasurements,
);
```

### 3. Remove Delivery Date from Job Sheet

**File**: `lib/features/printing/domain/printers/job_sheet_printer.dart`

Remove the delivery date section at lines 330-345 in the `_buildTopInfoGrid` method. Keep only Order Number and Customer Name in the order info row.

### 4. Increase Logo Size

**File**: `lib/features/printing/domain/printers/job_sheet_printer.dart`

At line 275, change:

```dart
final double logoSize = 60 * scale;
```

To:

```dart
final double logoSize = 100 * scale;
```

Also update the logo height estimation in `_estimateTopInfo` method to match.

### 5. Bypass Job Sheet Edit Screen - Direct to Print

**File**: `lib/features/orders/presentation/widgets/order_card_widget.dart`

Replace the job sheet navigation (lines 709-715) with direct print call:

```dart
if (printType == 'tailor_sheet') {
  // Print job sheet directly
  try {
    final printer = PdfPrinter();
    final pdfBytes = await JobSheetPrinter().generate(
      orderDetail,
      PdfPrinter.a5Format,
      logoPath: SettingsService.businessLogo,
    );
    await printer.printPdf(pdfBytes);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Job sheet sent to printer'),
          backgroundColor: Colors.green,
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error printing: $e')),
      );
    }
  }
}
```

### 6. Update Order Detail Screen Print Flow

**File**: `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`

The `_showJobSheet` method (lines 1403-1445) currently navigates to `JobSheetEditScreen`. Update it to print directly similar to `_showPrintOptions` method at lines 1660-1697.

### 7. Remove Job Sheet Edit Screen (Optional)

**File**: `lib/features/orders/presentation/screens/orders/job_sheet_edit_screen.dart`

This file can be deleted if no other features depend on it. Verify no other code references `JobSheetEditScreen` before removal.

### To-dos

- [ ] Fix missing measurements in _showPrintOptions method in order_detail_screen.dart
- [ ] Fix missing measurements in order_card_widget.dart
- [ ] Remove delivery date from job sheet printer
- [ ] Increase logo size from 60 to 100 in job sheet printer
- [ ] Update order_card_widget to print job sheets directly without edit screen
- [ ] Update _showJobSheet method in order_detail_screen to print directly
- [ ] Verify and optionally remove job_sheet_edit_screen.dart if unused