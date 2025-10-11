<!-- 24cb5fd9-b396-4696-a9eb-92fe6f3b1aeb 6d48c2f3-9c85-4868-bc08-140d031899cf -->
# Fix Printing, Offline Sync, and Share Issues

## Issue 1: Printing Not Working Without Internet

**Root Cause:** The PDF generation works offline, but the `printing` package's `Printing.layoutPdf()` method may require system resources that fail silently without proper error handling when offline.

**Files to Modify:**

- `lib/features/printing/domain/printers/pdf_printer.dart` (lines 220-225)
- `lib/features/printing/domain/printers/job_sheet_printer.dart`

**Changes:**

1. Wrap `printPdf()` method with better error handling
2. Add fallback to save PDF locally if printing fails
3. Show user-friendly message when printing fails offline with option to save instead
```dart
// In pdf_printer.dart
@override
Future<void> printPdf(Uint8List pdfBytes) async {
  try {
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
    );
  } catch (e) {
    // If printing fails, offer to save instead
    throw Exception('Printing failed. Try saving the PDF instead or connect to internet.');
  }
}
```


## Issue 2: Rate Box Overflow Error

**Root Cause:** The rate TextFormField at line 512-553 in `editable_print_preview_screen.dart` has a fixed width of 90 pixels, which can cause overflow when larger numbers are entered or on smaller screens.

**File to Modify:**

- `lib/features/printing/presentation/editable_print_preview_screen.dart` (lines 512-553)

**Changes:**

1. Increase rate field width from 90 to 100 pixels
2. Add `maxLines: 1` and proper overflow handling
3. Consider making the row scrollable horizontally if needed
```dart
// Around line 512
SizedBox(
  width: 100,  // Increased from 90
  child: TextFormField(
    controller: rateController,
    focusNode: focusNode,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    textAlign: TextAlign.right,
    maxLines: 1,  // Add this
    style: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: Colors.black,
    ),
    // ... rest of decoration
  ),
),
```


## Issue 3: Auto-Sync and Offline Status Updates

**Root Cause:** The app drawer's connectivity status is based on providers that watch connectivity, but the UI doesn't automatically update when connection is restored. The `ConnectivityService._onConnectionRestored()` already triggers sync, but the UI doesn't reflect the change immediately.

**Files to Modify:**

- `lib/shared/widgets/app_drawer.dart` (lines 30-287)
- `lib/shared/services/core/connectivity_service.dart` (lines 445-460)

**Changes:**

1. Add a stream listener in the drawer to react to connectivity changes
2. Ensure providers are properly notified when connection state changes
3. Trigger a provider refresh when connection is restored to update the UI
```dart
// In app_drawer.dart, add useEffect to listen to connectivity changes
useEffect(() {
  final subscription = ConnectivityService.connectionStream.listen((isConnected) {
    if (isConnected) {
      // Trigger sync and refresh providers
      ref.invalidate(databaseSyncStatusProvider);
      ref.invalidate(connectivityStatusProvider);
    }
  });
  return subscription.cancel;
}, []);
```


## Issue 4: Share Button Not Attaching PDF

**Root Cause:** The WhatsApp share implementation in `editable_print_preview_screen.dart` (lines 926-1007) uses `url_launcher` with a URL scheme that only opens WhatsApp with text. It doesn't actually share the saved PDF file as an attachment.

**File to Modify:**

- `lib/features/printing/presentation/editable_print_preview_screen.dart` (lines 1-15, 926-1007)

**Changes:**

1. Add missing `import 'package:share_plus/share_plus.dart';` import
2. Replace the `url_launcher` WhatsApp implementation with `share_plus` XFile sharing
3. Use the same approach as in `print_preview_screen.dart` that properly attaches PDFs
```dart
// Add import at top (around line 6)
import 'package:share_plus/share_plus.dart';

// Replace _handleWhatsAppShare method (lines 926-1007)
Future<void> _handleWhatsAppShare(
  BuildContext context,
  WidgetRef ref,
  OrderService orderService,
  TextEditingController notesController,
) async {
  final printDataNotifier = ref.read(printDataProvider.notifier);
  final printData = ref.read(printDataProvider);

  if (!printDataNotifier.validateInputs()) {
    return;
  }

  try {
    printDataNotifier.setLoading(true);

    // Update order in database
    await _updateOrderInDatabase(orderService, printData);

    // Generate PDF
    final printer = PdfPrinter();
    Uint8List pdfBytes;
    switch (printType) {
      case 'customer_receipt':
        pdfBytes = await printer.generateCustomerPdf(
          _createUpdatedOrderDetail(printData),
        );
        break;
      case 'tailor_sheet':
        final notesText = notesController.text.trim();
        pdfBytes = await JobSheetPrinter().generate(
          _createUpdatedOrderDetail(printData),
          PdfPrinter.a5Format,
          logoPath: SettingsService.businessLogo,
          notes: notesText.isEmpty ? null : notesText,
        );
        break;
      default:
        throw Exception('Unknown print type: $printType');
    }

    // Share PDF using share_plus (works offline)
    final filename = _getFileName();
    await Share.shareXFiles(
      [XFile.fromData(pdfBytes, name: filename, mimeType: 'application/pdf')],
      text: 'Receipt for ${order.customerName} - Order ${order.orderNumber}',
    );

    printDataNotifier.setLoading(false);
    
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('PDF shared successfully'),
          backgroundColor: Colors.green,
        ),
      );
    }
  } catch (e) {
    printDataNotifier.setError('Error sharing: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    }
  }
}
```


## Additional Fix: Job Sheet Editable Screen

**File to Check:**

- `lib/features/orders/presentation/screens/orders/job_sheet_edit_screen.dart`

If this screen also has WhatsApp/share functionality, apply the same fix as above.

## Testing Checklist

After implementing these fixes:

1. Test printing customer receipts offline
2. Test printing job sheets offline  
3. Enter large rate values (e.g., 99999) and verify no overflow
4. Turn off internet, then turn it back on - verify drawer status auto-updates to green
5. Click WhatsApp/Share button on customer receipt - verify PDF is attached to share sheet
6. Click WhatsApp/Share button on job sheet - verify PDF is attached to share sheet
7. Test share feature works offline (PDF should be shareable without internet)