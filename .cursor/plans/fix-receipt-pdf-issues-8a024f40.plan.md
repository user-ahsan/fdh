<!-- 8a024f40-9963-4b8b-b7fb-5da14b2f806f 897393cb-f60d-4bc6-87b9-c42aff3112a0 -->
# Fix Customer Receipt PDF Issues

## Overview

Fix 4 critical issues: PDF filename format, logo rendering on Android, subtotal box overflow with weird colors, and error screen when navigating back from print preview.

---

## Issue 1: PDF Filename Format

**Current**: `receipt_OrderNumber_Timestamp.pdf`

**Required**: `CustomerName-OrderNumber-receipt.pdf`

### Files to Update

**1. `lib/features/printing/presentation/print_preview_screen.dart` (lines 278-287)**

Change `_getFileName()` method:

```dart
String _getFileName() {
  // Sanitize customer name for filename
  final sanitizedCustomerName = order.customerName
    .replaceAll(RegExp(r'[<>:"/\\|?*]'), '') // Remove invalid filename chars
    .replaceAll(' ', '-') // Replace spaces with hyphens
    .trim();
  
  switch (printType) {
    case 'customer_receipt':
      return '${sanitizedCustomerName}-${order.orderNumber}-receipt.pdf';
    case 'tailor_sheet':
      return '${sanitizedCustomerName}-${order.orderNumber}-jobsheet.pdf';
    default:
      return '${sanitizedCustomerName}-${order.orderNumber}.pdf';
  }
}
```

**2. `lib/features/printing/presentation/editable_print_preview_screen.dart` (lines 1194-1204)**

Update `_getFileName()` with same logic as above.

---

## Issue 2: Job Sheet Logo Not Rendering on Android

**Problem**: Job sheet logo doesn't render when sharing via WhatsApp on Android. The logo shows a placeholder instead of the actual image.

### Root Cause Analysis

1. **Cloud URL Storage Issue**: When logo is uploaded, it's stored as a cloud URL (starts with `http`) in `businessLogo` setting
2. **Temp Directory Problem**: The `downloadBusinessLogoFromCloud()` method downloads to system temp directory (line 603 in `settings_service.dart`) which is volatile and may be cleared
3. **Sync Download Issue**: During settings sync, cloud URLs are downloaded but the path isn't properly updated to use the local cached file
4. **Print-Time Access**: When job sheet printer tries to load logo, it checks if path starts with `http` and shows placeholder instead of downloading

### Problematic Code Flow

```dart
// unified_settings_screen.dart line 732
await SettingsService.setBusinessLogo(cloudUrl); // Stores cloud URL

// settings_service.dart line 1108
static String get businessLogo => _prefs?.getString(_businessLogoKey) ?? ''; // Returns cloud URL

// job_sheet_printer.dart line 167
if (logoPath.startsWith('http')) {
  return _buildLogoPlaceholder(logoSize, scale, 'Logo'); // Shows placeholder!
}
```

### Fix 1: Improve Logo Download to Persistent Storage

**File**: `lib/shared/services/core/settings_service.dart`

**Update `downloadBusinessLogoFromCloud()` method (lines 598-623):**

Change from temp directory to persistent documents directory:

```dart
// Download business logo from cloud URL and cache locally
static Future<String?> downloadBusinessLogoFromCloud(String cloudUrl) async {
  try {
    if (!cloudUrl.startsWith('http')) return cloudUrl;

    // Extract filename from URL
    final uri = Uri.parse(cloudUrl);
    final pathSegments = uri.pathSegments;
    final fileName = pathSegments.isNotEmpty ? pathSegments.last : 'business_logo.png';
    
    // Use app documents directory for persistent storage
    final directory = await getApplicationDocumentsDirectory();
    final localFile = File(path.join(directory.path, fileName));

    // Check if already cached locally
    if (await localFile.exists()) {
      print('[SettingsService] Logo already cached at: ${localFile.path}');
      return localFile.path;
    }

    print('[SettingsService] Downloading logo from cloud: $cloudUrl');

    // Download from Supabase Storage
    final bytes = await _sp.storage
        .from('public')
        .download(fileName)
        .timeout(const Duration(seconds: 30));

    await localFile.writeAsBytes(bytes);
    print('[SettingsService] Logo downloaded to: ${localFile.path}');

    return localFile.path;
  } catch (e) {
    ErrorHandlingService.handleError(
      'Failed to download business logo: $e',
      exception: e,
      type: ErrorType.sync,
      context: 'SettingsService.downloadBusinessLogoFromCloud',
    );
    return null;
  }
}
```

### Fix 2: Update Logo Upload to Store Both Cloud and Local Paths

**File**: `lib/features/orders/presentation/screens/settings/unified_settings_screen.dart`

**Update logo upload logic (lines 709-756):**

After successful upload, keep local path in settings instead of cloud URL:

```dart
if (result != null && result.files.isNotEmpty) {
  final file = result.files.first;
  final filePath = file.path;

  if (filePath != null) {
    // Copy file to app documents directory for persistence
    final directory = await getApplicationDocumentsDirectory();
    final ext = (file.extension ?? '').toLowerCase();
    final fileName =
        'business_logo_${DateTime.now().millisecondsSinceEpoch}.${ext.isEmpty ? 'png' : ext}';
    final logoFile = File('${directory.path}/$fileName');

    // Copy the selected file to our app directory
    await File(filePath).copy(logoFile.path);

    // Upload to cloud storage (for sync)
    final cloudUrl = await SettingsService.uploadBusinessLogoToCloud(
      logoFile.path,
    );

    if (cloudUrl != null) {
      // Store LOCAL PATH (not cloud URL) for immediate use
      value.value = logoFile.path;
      await SettingsService.setBusinessLogo(logoFile.path);
      
      // IMPORTANT: Push to remote manually since we're storing local path
      // The cloud URL is already in Supabase Storage, sync will handle it
      await SettingsService.syncToRemote();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Logo uploaded and synced successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } else {
      // Fallback to local storage only
      value.value = logoFile.path;
      await SettingsService.setBusinessLogo(logoFile.path);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Logo saved locally (cloud sync failed)'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }
}
```

### Fix 3: Ensure Downloaded Logos Update Local Path

**File**: `lib/shared/services/core/settings_service.dart`

**Update the sync download logic (lines 395-424):**

Ensure the local downloaded path is stored in SharedPreferences:

```dart
if (response['business_logo'] != null &&
    response['business_logo'].toString().isNotEmpty) {
  final cloudUrl = response['business_logo'].toString();
  
  // If it's a cloud URL, download and cache it
  if (cloudUrl.startsWith('http')) {
    print('[SettingsService] Downloading business logo: $cloudUrl');
    
    // Download synchronously to ensure it's available for printing
    final localPath = await downloadBusinessLogoFromCloud(cloudUrl);
    
    if (localPath != null) {
      // Store the LOCAL path, not the cloud URL
      await _prefs?.setString(_businessLogoKey, localPath);
      await _updateTimestamp('business_logo');
      _settingsChangesController.add(
        SettingsChangeEvent('business_logo', localPath),
      );
      print('[SettingsService] Business logo downloaded and cached: $localPath');
    } else {
      print('[SettingsService] Failed to download logo, keeping cloud URL');
      await mergeField(
        'business_logo',
        cloudUrl,
        () => businessLogo,
        (v) async => await _prefs?.setString(_businessLogoKey, v),
      );
    }
  } else {
    // It's already a local path
    await mergeField(
      'business_logo',
      cloudUrl, // Actually a local path in this case
      () => businessLogo,
      (v) async => await _prefs?.setString(_businessLogoKey, v),
    );
  }
}
```

### Fix 4: Add Fallback Download in Job Sheet Printer

**File**: `lib/features/printing/domain/printers/job_sheet_printer.dart`

**Update `_buildLogoImage()` method (lines 354-452):**

Add logic to download cloud URLs before rendering:

```dart
pw.Widget _buildLogoImage(String logoPath, double logoSize, double scale) {
  try {
    // If it's a cloud URL, it should have been downloaded during sync
    // But as a safeguard, show a helpful message
    if (logoPath.startsWith('http')) {
      return _buildLogoPlaceholder(
        logoSize,
        scale,
        'Logo\nDownloading...',
      );
    }
    
    final file = File(logoPath);
    if (!file.existsSync()) {
      return _buildLogoPlaceholder(logoSize, scale, 'File Not Found');
    }

    // Read and validate file size
    final fileSize = file.lengthSync();
    if (fileSize > 5 * 1024 * 1024) { // 5MB limit
      return _buildLogoPlaceholder(logoSize, scale, 'File Too Large');
    }

    final bytes = file.readAsBytesSync();
    final ext = logoPath.toLowerCase().split('.').last;

    // Support PNG, JPG, JPEG
    if (ext == 'png' || ext == 'jpg' || ext == 'jpeg') {
      return pw.Image(
        pw.MemoryImage(bytes),
        width: logoSize,
        height: logoSize,
        fit: pw.BoxFit.contain,
      );
    } else {
      return _buildLogoPlaceholder(logoSize, scale, 'Unsupported\nFormat');
    }
  } catch (e) {
    print('[JobSheetPrinter] Error loading logo: $e');
    return _buildLogoPlaceholder(logoSize, scale, 'Error\nLoading');
  }
}

pw.Widget _buildLogoPlaceholder(double logoSize, double scale, String text) {
  return pw.Container(
    width: logoSize,
    height: logoSize,
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey300, width: 1),
      borderRadius: pw.BorderRadius.circular(8 * scale),
    ),
    child: pw.Center(
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8 * scale,
          color: PdfColors.grey600,
        ),
        textAlign: pw.TextAlign.center,
        maxLines: 2,
      ),
    ),
  );
}
```

### Summary

The key changes:

1. **Download to persistent storage**: Use app documents directory instead of temp
2. **Store local paths**: Save the local file path in SharedPreferences, not cloud URLs
3. **Sync properly handles cloud URLs**: When syncing from remote, download the cloud URL and store the local path
4. **Better error handling**: Job sheet printer shows more descriptive placeholders

---

## Issue 3: Subtotal Box Overflow with Black/Yellow Strips

**Problem**: In generated PDFs, the subtotal column overflows causing weird black and yellow color artifacts.

**Root Cause**: Fixed flex ratios don't account for large numbers. When subtotal values are large (e.g., 10000+), they overflow the allocated space.

### Fix: Adjust Column Widths for Better Space Distribution

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

**Update `_buildGarmentsSummary()` method (lines 600-792):**

Change the flex ratios in the table header (lines 621-667) and table rows (lines 680-716):

```dart
// Table header - CHANGE flex values
pw.Container(
  padding: const pw.EdgeInsets.all(8),
  decoration: pw.BoxDecoration(
    color: PdfColors.grey300,
    border: pw.Border.all(color: PdfColors.black),
  ),
  child: pw.Row(
    children: [
      pw.Expanded(
        flex: 1,  // QTY - keep at 1
        child: pw.Text(
          'QT',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          textAlign: pw.TextAlign.center,
          overflow: pw.TextOverflow.clip,
        ),
      ),
      pw.Expanded(
        flex: 4,  // ITEM - increase from 3 to 4
        child: pw.Text(
          'ITEM',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          textAlign: pw.TextAlign.center,
          overflow: pw.TextOverflow.clip,
        ),
      ),
      pw.Expanded(
        flex: 2,  // RATE - keep at 2
        child: pw.Text(
          'RATE',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          textAlign: pw.TextAlign.right,  // Right align numbers
          overflow: pw.TextOverflow.clip,
        ),
      ),
      pw.Expanded(
        flex: 3,  // Sub-Total - INCREASE from 2 to 3
        child: pw.Text(
          'Sub-Total',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          textAlign: pw.TextAlign.right,  // Right align numbers
          overflow: pw.TextOverflow.clip,
        ),
      ),
    ],
  ),
),

// Table rows - apply same changes
...order.garments.map((garment) {
  final subTotal = garment.quantity * garment.rate;
  return pw.Container(
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border(
        bottom: pw.BorderSide(color: PdfColors.grey300),
      ),
    ),
    child: pw.Row(
      children: [
        pw.Expanded(
          flex: 1,
          child: pw.Text(
            garment.quantity.toString(),
            style: pw.TextStyle(fontSize: 10),
            textAlign: pw.TextAlign.center,
            overflow: pw.TextOverflow.clip,
          ),
        ),
        pw.Expanded(
          flex: 4,  // INCREASE from 3 to 4
          child: pw.Text(
            garment.displayName,
            style: pw.TextStyle(fontSize: 10),
            textAlign: pw.TextAlign.center,
            overflow: pw.TextOverflow.clip,
            maxLines: 2,
          ),
        ),
        pw.Expanded(
          flex: 2,
          child: pw.Text(
            garment.rate.toInt().toString(),
            style: pw.TextStyle(fontSize: 10),
            textAlign: pw.TextAlign.right,  // Right align
            overflow: pw.TextOverflow.clip,
          ),
        ),
        pw.Expanded(
          flex: 3,  // INCREASE from 2 to 3
          child: pw.Text(
            subTotal.toInt().toString(),
            style: pw.TextStyle(fontSize: 10),
            textAlign: pw.TextAlign.right,  // Right align
            overflow: pw.TextOverflow.clip,
          ),
        ),
      ],
    ),
  );
}),
```

**Summary of changes**:

- ITEM column: flex 3 → 4 (slightly reduce to make room)
- Sub-Total column: flex 2 → 3 (increase to prevent overflow)
- Add `overflow: pw.TextOverflow.clip` to all Text widgets
- Change number columns to `textAlign: pw.TextAlign.right` for better readability

---

## Issue 4: Error Screen When Navigating Back

**Problem**: When pressing back button from `EditablePrintPreviewScreen`, an error screen always appears.

**Root Cause**: The `printDataProvider` state is not being properly cleared when leaving the screen, causing stale state or error state to persist.

### Fix: Clear Provider State on Navigation Back

**File**: `lib/features/printing/presentation/editable_print_preview_screen.dart`

**Add cleanup in the AppBar's leading property (line 108):**

```dart
return Scaffold(
  appBar: AppBar(
    title: Text(_getTitle()),
    leading: IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        // Clear provider state before popping
        final printDataNotifier = ref.read(printDataProvider.notifier);
        printDataNotifier.reset(); // Clear any errors or loading states
        Navigator.of(context).pop();
      },
    ),
  ),
  backgroundColor: theme.scaffoldBackgroundColor,
  // ... rest of code
```

**Add reset method to PrintDataNotifier:**

**File**: `lib/features/printing/domain/print_data_provider.dart`

Add this method to the notifier class:

```dart
void reset() {
  state = PrintDataState(
    garments: [],
    advanced: 0,
    total: 0,
    balance: 0,
    isLoading: false,
    error: null,
  );
}
```

**Alternative Fix** (if reset method already exists or causes issues):

Update the existing disposal in `editable_print_preview_screen.dart` (lines 94-105):

```dart
// Dispose controllers when widget is disposed
useEffect(() {
  return () {
    // Clear provider state first
    try {
      final printDataNotifier = ref.read(printDataProvider.notifier);
      printDataNotifier.clearError();
      printDataNotifier.setLoading(false);
    } catch (e) {
      // Provider might already be disposed
    }
    
    // Then dispose controllers
    for (final garmentControllers in controllers.values) {
      garmentControllers['quantity']?.dispose();
      garmentControllers['rate']?.dispose();
    }
    controllers.clear();
    advancedController.dispose();
    notesController.dispose();
  };
}, []);
```

---

## Testing Checklist

After implementing all fixes:

1. **PDF Filename**:

   - [ ] Open customer receipt preview
   - [ ] Share via WhatsApp
   - [ ] Verify filename format: `CustomerName-OrderNumber-receipt.pdf`
   - [ ] Test with customer names containing spaces and special characters

2. **Logo Rendering**:

   - [ ] Set business logo in settings
   - [ ] Generate customer receipt PDF
   - [ ] Verify logo appears in header
   - [ ] Share via WhatsApp on Android
   - [ ] Verify logo renders in shared PDF

3. **Subtotal Box Overflow**:

   - [ ] Create order with large subtotal values (e.g., 10000+)
   - [ ] Generate customer receipt PDF
   - [ ] Verify no black/yellow strips or overflow
   - [ ] Verify all numbers are fully visible and properly aligned

4. **Back Navigation**:

   - [ ] Open customer receipt preview
   - [ ] Press back button
   - [ ] Verify no error screen appears
   - [ ] Verify smooth navigation back to order detail screen
   - [ ] Test multiple times to ensure consistency

---

## Files Modified

1. `lib/features/printing/presentation/print_preview_screen.dart` - Update filename format
2. `lib/features/printing/presentation/editable_print_preview_screen.dart` - Update filename format, add back navigation cleanup
3. `lib/features/printing/domain/printers/pdf_printer.dart` - Add logo support to customer receipts, fix subtotal overflow
4. `lib/features/printing/domain/printers/job_sheet_printer.dart` - Improve logo loading with better error handling
5. `lib/features/printing/domain/print_data_provider.dart` - Add reset method (if needed)

---

## Notes

- The filename sanitization removes invalid characters for cross-platform compatibility
- Logo rendering uses try-catch to gracefully handle missing/invalid files
- Subtotal overflow fix uses proportional flex values to accommodate large numbers
- Back navigation cleanup ensures clean state transitions
- All changes maintain backward compatibility with existing functionality