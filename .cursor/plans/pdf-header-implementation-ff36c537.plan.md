<!-- ff36c537-a94b-4369-a9c2-70eb3bc2b81a 65725cef-1d7e-4ea0-8921-2cfb9bc6f83e -->
# PDF Header Implementation - Edge-to-Edge with Conversion

## Overview

Implement a production-grade system for custom PDF headers on receipts with:

- PDF-to-image conversion using `pdf_render` package
- Edge-to-edge header rendering (0 margins on top/left/right)
- Robust error handling with detailed logging
- Cloud sync verification and enhancement
- Local corruption prevention
- Fallback mechanisms at every layer

## Implementation Steps

### 1. Add PDF Rendering Dependency

**File:** `pubspec.yaml`

Add the `pdf_render` package for cross-platform PDF-to-image conversion:

```yaml
dependencies:
  pdf_render: ^1.4.12
```

This package supports Android, iOS, Windows, macOS, Linux, and Web.

### 2. Create PDF Header Conversion Service

**New File:** `lib/shared/services/printing/pdf_header_converter.dart`

Implement a dedicated service that:

- Converts PDF first page to high-resolution image (PNG)
- Caches converted images with hash-based corruption detection
- Provides detailed logging for each conversion step
- Handles errors gracefully with fallback mechanisms
- Validates PDF before conversion
- Stores metadata (source PDF hash, conversion timestamp)

**Key methods:**

```dart
Future<String?> convertPdfToImage(String pdfPath)
Future<bool> validatePdfFile(String pdfPath)
Future<String?> getCachedImageForPdf(String pdfPath)
void clearCorruptedCache()
```

**Logging points:**

- PDF file validation (exists, readable, size)
- PDF page count and dimensions
- Conversion start/progress/completion
- Cache hit/miss
- Error details with stack traces
- Performance metrics (conversion time)

### 3. Enhance SettingsService PDF Header Methods

**File:** `lib/shared/services/core/settings_service.dart`

**Changes:**

a) **Update `uploadPdfHeaderToCloud`** (line 944):

- Add pre-upload validation
- Log upload progress and result
- Store both PDF and converted image URL
- Add retry logic with exponential backoff
- Verify upload integrity

b) **Update `downloadPdfHeaderFromCloud`** (line 485):

- Add download progress logging
- Verify downloaded file integrity (checksum)
- Trigger automatic conversion after download
- Handle partial downloads
- Store conversion metadata

c) **Add new methods:**

```dart
static Future<String?> getPdfHeaderImagePath()
static Future<bool> validatePdfHeader(String path)
static Future<void> regeneratePdfHeaderImage()
```

**Enhanced error handling:**

- Network timeouts with retry
- Storage quota errors
- Corrupted file detection
- Concurrent access prevention

### 4. Update PdfPrinter Header Rendering

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

**Update `_buildPdfHeader` method** (line 223):

Current logic shows placeholder for PDFs. Replace with:

```dart
pw.Widget _buildPdfHeader(PdfPageFormat pageFormat, String filePath) {
  try {
    // Log attempt
    final ext = path.extension(filePath).toLowerCase();
    
    if (ext == '.pdf') {
      // Try to get converted image
      final imagePath = await PdfHeaderConverter.getCachedImageForPdf(filePath);
      
      if (imagePath != null && File(imagePath).existsSync()) {
        final bytes = File(imagePath).readAsBytesSync();
        return pw.Container(
          width: pageFormat.width,
          margin: pw.EdgeInsets.zero, // Edge-to-edge
          child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.cover),
        );
      }
      
      // Fallback: trigger conversion and show placeholder
      PdfHeaderConverter.convertPdfToImage(filePath);
      return _buildPlaceholderHeader(pageFormat, 'Converting PDF...');
    }
    
    // Existing SVG/PNG/JPG logic remains...
    
  } catch (e) {
    // Enhanced error logging
    return _buildFallbackHeader(pageFormat, order);
  }
}
```

**Update all header containers:**

- Remove margins: `margin: pw.EdgeInsets.zero`
- Set width to full page width: `width: pageFormat.width`
- Maintain padding only inside the header content if needed

### 5. Update Tools Screen PDF Upload Flow (Offline-First)

**File:** `lib/features/orders/presentation/screens/tools/tools_screen.dart`

**Update PDF upload handler** (line 345) with offline-first workflow:

```dart
onPressed: () async {
  try {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'svg'], // Allow images too
      allowMultiple: false,
    );
    
    if (result != null && result.files.isNotEmpty) {
      final file = result.files.first;
      if (file.path != null) {
        // Step 1: Copy to persistent local storage (OFFLINE)
        final appDir = await getApplicationDocumentsDirectory();
        final ext = path.extension(file.path!);
        final fileName = 'header_${DateTime.now().millisecondsSinceEpoch}$ext';
        final targetFile = File('${appDir.path}/$fileName');
        await File(file.path!).copy(targetFile.path);
        
        // Step 2: Save locally immediately (OFFLINE)
        await SettingsService.setPdfHeaderPath(targetFile.path);
        headerPath.value = targetFile.path;
        
        // Step 3: If PDF, convert locally with progress (OFFLINE)
        if (ext == '.pdf') {
          showDialog(/* local conversion progress dialog */);
          final imagePath = await PdfHeaderConverter.convertPdfToImage(targetFile.path);
          Navigator.pop(context);
          
          if (imagePath == null) {
            // Show error, but local PDF still saved and usable
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Header saved. Conversion will retry.')),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Header saved and converted locally')),
            );
          }
        }
        
        // Step 4: Queue background cloud sync (NON-BLOCKING)
        // This happens in SettingsService._pushAllToRemote automatically
        // User doesn't wait for this, app continues working
      }
    }
  } catch (e) {
    // Enhanced error display - emphasize that operation is local
  }
}
```

**Save button** (line 408) also follows offline-first:

```dart
onPressed: () async {
  // Save locally first (immediate, always succeeds)
  await SettingsService.setBusinessName(nameController.text.trim());
  await SettingsService.setBusinessLogo(logoPath.value);
  await SettingsService.setPrintLogo(printLogoEnabled.value);
  await SettingsService.setPdfHeaderPath(headerPath.value);
  
  // Show immediate success
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Saved locally')),
  );
  
  // Background sync (non-blocking, can fail without affecting local state)
  final isConnected = await _checkConnectivity();
  if (isConnected) {
    // Cloud upload happens in background, user doesn't wait
    _syncToCloudInBackground(logoPath.value, headerPath.value);
  }
}
```

### 6. Add Corruption Prevention & Recovery

**New File:** `lib/shared/services/printing/header_integrity_service.dart`

Implement integrity checks:

- SHA-256 hash calculation for stored files
- Metadata storage (JSON sidecar files)
- Periodic integrity validation
- Automatic corruption detection and recovery
- Backup header storage

**Methods:**

```dart
Future<bool> validateHeaderIntegrity(String headerPath)
Future<void> createBackup(String headerPath)
Future<String?> restoreFromBackup()
Future<void> scheduledIntegrityCheck()
```

### 7. Enhanced Error Handling Service Integration

**File:** `lib/shared/services/core/error_handling_service.dart`

Add specialized error types and handlers:

```dart
enum PdfHeaderErrorType {
  conversionFailed,
  uploadFailed,
  downloadFailed,
  corruptedFile,
  unsupportedFormat,
  insufficientStorage,
}

static void handlePdfHeaderError(
  String message,
  PdfHeaderErrorType errorType,
  {Exception? exception, StackTrace? stackTrace}
) {
  // Log with full context
  // Categorize by error type
  // Provide recovery suggestions
  // Track failure patterns
}
```

### 8. Add Detailed Logging Throughout

**All affected files:**

Add comprehensive logging:

```dart
// Before each operation
PerformanceLogger.startTiming('PdfHeader.convert');
ErrorHandlingService.logUserAction('Converting PDF header', context: 'PdfHeaderConverter');

// During operation
print('[PdfHeader] Step 1/5: Validating PDF file at $path');
print('[PdfHeader] PDF has ${pageCount} pages, dimensions: ${width}x${height}');

// After operation
PerformanceLogger.endTiming('PdfHeader.convert', context: 'success: ${result != null}');
ErrorHandlingService.logUserAction('PDF conversion completed', metadata: {
  'duration_ms': duration.inMilliseconds,
  'output_size_kb': fileSize ~/ 1024,
});

// On errors
ErrorHandlingService.handleError(
  'PDF conversion failed at step: rasterization',
  exception: e,
  type: ErrorType.conversion,
  context: 'PdfHeaderConverter.convertPdfToImage',
);
```

### 9. Update Sync Verification Logic

**File:** `lib/shared/services/core/settings_service.dart`

Enhance `pullFromRemote` (line 165) for PDF headers:

```dart
if (response['pdf_header_path'] != null) {
  final cloudUrl = response['pdf_header_path'].toString();
  
  if (cloudUrl.startsWith('http')) {
    // Verify local cache first
    final cachedPath = await _getCachedHeaderPath(cloudUrl);
    
    if (cachedPath != null && await HeaderIntegrityService.validateHeaderIntegrity(cachedPath)) {
      // Use cached version
      await _prefs?.setString(_pdfHeaderPathKey, cachedPath);
    } else {
      // Download fresh copy
      final localPath = await downloadPdfHeaderFromCloud(cloudUrl);
      
      if (localPath != null) {
        // Validate download
        if (await HeaderIntegrityService.validateHeaderIntegrity(localPath)) {
          await _prefs?.setString(_pdfHeaderPathKey, localPath);
          
          // Trigger conversion if PDF
          if (path.extension(localPath) == '.pdf') {
            await PdfHeaderConverter.convertPdfToImage(localPath);
          }
        } else {
          // Mark as corrupted, retry
          ErrorHandlingService.handlePdfHeaderError(
            'Downloaded header failed integrity check',
            PdfHeaderErrorType.corruptedFile,
          );
        }
      }
    }
  }
}
```

### 10. Testing & Validation

Create comprehensive test scenarios:

1. **Conversion Tests:**

   - Single-page PDF → Image
   - Multi-page PDF (use first page)
   - Corrupted PDF handling
   - Large PDF (>10MB) handling
   - Empty/invalid PDF files

2. **Sync Tests:**

   - Upload PDF, verify cloud storage
   - Download on new device, verify local cache
   - Concurrent sync handling
   - Network interruption during upload/download

3. **Rendering Tests:**

   - Edge-to-edge rendering verification
   - Different page formats (A4, A5, thermal)
   - Image quality at different DPIs
   - Fallback to default header

4. **Corruption Tests:**

   - Detect corrupted cache
   - Auto-recovery from backup
   - Hash verification
   - Metadata consistency

## Files to Create

1. `lib/shared/services/printing/pdf_header_converter.dart` - PDF conversion service
2. `lib/shared/services/printing/header_integrity_service.dart` - Integrity validation

## Files to Modify

1. `pubspec.yaml` - Add pdf_render dependency
2. `lib/shared/services/core/settings_service.dart` - Enhanced upload/download with logging
3. `lib/features/printing/domain/printers/pdf_printer.dart` - Use converted images, edge-to-edge rendering
4. `lib/features/orders/presentation/screens/tools/tools_screen.dart` - Immediate conversion on upload
5. `lib/shared/services/core/error_handling_service.dart` - Add PDF-specific error types

## Key Implementation Details

**Edge-to-Edge Rendering:**

- Header container: `width: pageFormat.width`, `margin: pw.EdgeInsets.zero`
- Content below header: normal margins apply (20pt for A5, 5mm for thermal)
- Header image: `fit: pw.BoxFit.cover` to fill width

**Conversion Strategy:**

- Use `pdf_render` package for cross-platform support
- Render at 300 DPI for print quality
- Cache as PNG with maximum compression
- Store alongside original PDF with `.converted.png` suffix
- Include metadata JSON with hash and timestamp

**Error Recovery:**

- Layer 1: Try cached converted image
- Layer 2: Re-convert PDF if cache missing/corrupt
- Layer 3: Download fresh PDF from cloud
- Layer 4: Fallback to default business header
- Layer 5: Fallback to text-only header

**Logging Strategy:**

- Use `PerformanceLogger` for timing
- Use `ErrorHandlingService` for errors
- Use `print` with `[PdfHeader]` prefix for debug
- Log all file operations (read/write/delete)
- Log all network operations (upload/download)
- Log conversion metrics (time, size, quality)

### To-dos

- [ ] Add pdf_render package to pubspec.yaml dependencies
- [ ] Create PdfHeaderConverter service with PDF-to-image conversion, caching, validation, and detailed logging
- [ ] Create HeaderIntegrityService for corruption detection, hash validation, backup/restore
- [ ] Enhance SettingsService.uploadPdfHeaderToCloud with validation, retry, logging, integrity checks
- [ ] Enhance SettingsService.downloadPdfHeaderFromCloud with integrity validation, auto-conversion, detailed logging
- [ ] Add helper methods to SettingsService: getPdfHeaderImagePath, validatePdfHeader, regeneratePdfHeaderImage
- [ ] Update PdfPrinter._buildPdfHeader to use converted images with edge-to-edge rendering (zero margins, full width)
- [ ] Update tools_screen.dart PDF upload to support images, trigger immediate conversion, show progress
- [ ] Add PDF-specific error types and handlers to ErrorHandlingService
- [ ] Enhance SettingsService.pullFromRemote to verify header integrity, trigger conversion, handle corruption
- [ ] Add comprehensive logging to all PDF header operations (validation, conversion, upload, download, render)
- [ ] Test PDF conversion with various scenarios (valid, corrupted, large files, edge cases)
- [ ] Test edge-to-edge rendering on different page formats (A4, A5, thermal) and verify content margins