# PDF Printing System

This document describes the PDF-first universal printing subsystem implemented in the FDH (Fashion Design House) order management application.

## Overview

The printing system provides cross-platform PDF generation and printing capabilities for two main document types:
- **Customer Receipt**: Compact receipt for customers (excludes measurements)
- **Tailor Job Sheet**: Detailed work order for tailors (includes all measurements)

## Architecture

### Core Components

1. **PrinterInterface** (`lib/features/printing/domain/printers/printer_interface.dart`)
   - Abstract interface defining printing operations
   - Provides clean abstraction for PDF generation and printing

2. **PdfPrinter** (`lib/features/printing/domain/printers/pdf_printer.dart`)
   - Concrete implementation using `pdf` and `printing` packages
   - Handles PDF generation and native print dialog integration

3. **OrderDetail** (`lib/shared/models/order_detail.dart`)
   - Data transfer objects for printer operations
   - Contains order, garment, and measurement information

4. **PrintPreviewScreen** (`lib/features/printing/presentation/print_preview_screen.dart`)
   - UI widget for PDF preview and print/save/share actions

## Dependencies

Add these packages to `pubspec.yaml`:

```yaml
dependencies:
  pdf: ^3.9.0
  printing: ^5.11.0
  path_provider: ^2.1.2
  share_plus: ^7.2.2
```

Run `flutter pub get` to install dependencies.

## Usage

### Basic Usage

```dart
import 'package:fdh/features/printing/domain/printers/pdf_printer.dart';
import 'package:fdh/shared/models/order_detail.dart';

// Create printer instance
final printer = PdfPrinter();

// Generate customer receipt
final customerPdf = await printer.generateCustomerPdf(order);

// Generate tailor job sheet
final tailorPdf = await printer.generateTailorPdf(order);

// Print PDF (opens native print dialog)
await printer.printPdf(customerPdf);

// Save PDF to local file
final filePath = await printer.savePdfToFile(customerPdf, 'receipt.pdf');
```

### Using Print Preview Screen

```dart
import 'package:fdh/features/printing/presentation/print_preview_screen.dart';

// Navigate to print preview
Navigator.of(context).push(
  MaterialPageRoute(
    builder: (context) => PrintPreviewScreen(
      order: order,
      printType: 'customer_receipt', // or 'tailor_sheet'
    ),
  ),
);
```

## Page Formats

### Standard Formats

- **A4 Format**: Default format for desktop printing
- **Thermal 80mm**: Optimized for 80mm thermal roll printers

### Page Size Constants

```dart
// Thermal roll format (80mm width)
static const PdfPageFormat thermal80mm = PdfPageFormat(
  mmToPdfPoints(80),
  PdfPageFormat.a4.height,
  marginAll: mmToPdfPoints(5),
);

// A4 format
static const PdfPageFormat a4Format = PdfPageFormat.a4;
```

### Millimeter to PDF Points Conversion

```dart
// 1 mm = 2.8346456693 PDF points (72 DPI)
static double mmToPdfPoints(double mm) => mm * 2.8346456693;
```

## Document Templates

### Customer Receipt

**Layout**: Compact, single-column
**Content**:
- Shop name/logo
- Order number and status
- Customer information (name, phone, address)
- Delivery date
- Garments list (no measurements)
- Footer message

**Page Size**: A4 or thermal-roll width
**Excludes**: Measurements, detailed garment specifications

### Tailor Job Sheet

**Layout**: Detailed, multi-page capable
**Content**:
- Shop header
- Order information
- Customer contact details
- Delivery information
- Garments with full measurements
- Notes section
- Tailor signature section

**Page Size**: A4 format
**Includes**: All measurements, detailed specifications

## Thermal Printer Support

The system includes special formatting for thermal printers:

- **Width**: 80mm (226.77 PDF points)
- **Layout**: Single-column, compact fonts
- **Margins**: 5mm on all sides
- **Font Sizes**: Reduced for thermal compatibility

### Thermal Layout Features

- Compact shop header
- Condensed text layout
- Optimized spacing
- Single-column garment list

## Cross-Platform Behavior

### Print Dialog Integration

- **Android**: Uses native print dialog via `printing` package
- **iOS**: Uses native print dialog via `printing` package
- **Windows**: Uses system print dialog
- **macOS**: Uses system print dialog
- **Linux**: Uses system print dialog
- **Web**: Uses browser print dialog

### File Saving

- **Mobile**: Saves to app documents directory
- **Desktop**: Saves to user documents directory
- **Web**: Triggers download

## Error Handling

The system includes comprehensive error handling:

- PDF generation errors
- Print dialog failures
- File save errors
- Network connectivity issues

All errors are logged and user-friendly messages are displayed.

## Testing

### Unit Tests

Run tests with:
```bash
flutter test test/printers/pdf_printer_test.dart
```

### Test Coverage

- PDF generation for both document types
- Content validation (text presence/absence)
- Error handling scenarios
- Different page formats
- Edge cases (empty data, null fields)

### Manual Testing

1. Generate customer receipt PDF
2. Generate tailor job sheet PDF
3. Test print dialog on each platform
4. Test file saving functionality
5. Test thermal format layout

## Integration with Existing Code

### Order Detail Screen Integration

```dart
// In order_detail_screen.dart
void _showPrintOptions(
  BuildContext context,
  WidgetRef ref,
  String orderId,
  String printType,
) {
  // Navigate to print preview
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (context) => PrintPreviewScreen(
        order: order, // Convert from database order
        printType: printType,
      ),
    ),
  );
}
```

### Provider Integration

```dart
// Add to providers.dart
final pdfPrinterProvider = Provider<PrinterInterface>((ref) {
  return PdfPrinter();
});
```

## Performance Considerations

- PDF generation is asynchronous
- Large orders with many garments may take longer
- Thermal format is optimized for speed
- Caching can be implemented for frequently printed orders

## Future Enhancements

- Custom logo support
- Template customization
- Batch printing
- Print queue management
- Advanced thermal printer support (ESC/POS)

## Troubleshooting

### Common Issues

1. **PDF not generating**: Check order data completeness
2. **Print dialog not opening**: Verify platform permissions
3. **File save failing**: Check storage permissions
4. **Thermal layout issues**: Verify page format settings

### Debug Mode

Enable debug logging by setting:
```dart
// In main.dart
PdfPrinter.debugMode = true;
```

## Support

For issues or questions regarding the printing system:
1. Check this documentation
2. Review unit tests for usage examples
3. Check error logs for specific issues
4. Verify platform-specific requirements
