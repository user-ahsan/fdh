# Header Image Smart Scaling Implementation

## Overview

Implemented automatic smart scaling for header images with real-time analysis and recommendations to ensure optimal print quality.

## What Was Fixed

### 1. Image Scaling Issues
**Problem:** Headers were cropped and improperly sized
- Used `BoxFit.cover` which crops images to fill space
- No height calculation based on image aspect ratio
- No validation or guidance for users

**Solution:**
- Automatic aspect ratio detection
- Dynamic height calculation: `headerHeight = pageWidth / aspectRatio`
- Changed to `BoxFit.contain` to show full image without cropping
- Edge-to-edge rendering maintained (zero margins on top/left/right)

### 2. Image Analysis System
**New Service:** `lib/shared/services/printing/image_header_analyzer.dart`

Features:
- Reads actual image dimensions (width, height)
- Calculates physical size in mm at 300 DPI
- Assesses quality (Excellent, Good, Acceptable, Poor)
- Provides detailed recommendations

**Quality Assessment Criteria:**
- **Excellent:** Near optimal dimensions (1748x472px ±200/50px, aspect 4.37 ±0.5)
- **Good:** Close to optimal (±400/100px, aspect ±1.0)
- **Acceptable:** Usable (≥1000x200px, aspect 2-8)
- **Poor:** Below minimum standards

### 3. User Feedback
When uploading a header, users now see:
- Real-time image analysis dialog
- Quality rating with color-coded status
- Dimension summary (pixels, mm, file size)
- Specific recommendations:
  - ✅ What's good
  - ⚠️ Warnings for non-optimal settings
  - ❌ Critical issues
  - 📐 Optimal dimensions guide

**Recommended Dimensions:**
- **Optimal:** 1748x472px (148x40mm @ 300 DPI)
- **Acceptable range:** 1000-2000px wide, 150-500px tall
- **Aspect ratio:** 3:1 to 6:1 (width:height)

## Implementation Details

### Modified Files

1. **`lib/features/printing/domain/printers/pdf_printer.dart`**
   - Added image dimension decoding before rendering
   - Calculates optimal header height based on aspect ratio
   - Changed from `BoxFit.cover` to `BoxFit.contain`
   - Maintains edge-to-edge width with zero margins
   - Added detailed logging for rendered dimensions

2. **`lib/features/orders/presentation/screens/tools/tools_screen.dart`**
   - Added image analysis on header upload
   - Shows analysis dialog with recommendations
   - Provides immediate feedback on image quality
   - Maintains offline-first upload flow

3. **`lib/shared/services/printing/image_header_analyzer.dart`** (New)
   - Complete image analysis system
   - Quality assessment algorithm
   - Recommendation generation
   - Physical dimension calculations (300 DPI)

### Technical Approach

**Smart Height Calculation:**
```dart
// Read actual image dimensions
final image = img.decodeImage(bytes);
final imageWidth = image.width;
final imageHeight = image.height;
final aspectRatio = imageWidth / imageHeight;

// Calculate optimal height for full-width display
final headerHeight = pageFormat.width / aspectRatio;

// Render with calculated dimensions
pw.Container(
  width: pageFormat.width,
  height: headerHeight,
  margin: pw.EdgeInsets.zero,
  child: pw.Image(
    pw.MemoryImage(bytes),
    fit: pw.BoxFit.contain,  // Shows full image
    alignment: pw.Alignment.center,
  ),
)
```

**Quality Assessment Logic:**
- Compares actual dimensions to recommended values
- Evaluates aspect ratio suitability for headers
- Checks file size for compression/quality issues
- Generates color-coded recommendations

## User Experience

### Upload Flow
1. User selects header image (PNG/JPG/JPEG/SVG)
2. File copied to persistent storage (offline-first)
3. "Analyzing image..." progress indicator shown
4. Analysis dialog appears with:
   - Quality badge (colored by rating)
   - Dimension summary
   - Detailed recommendations
   - Optimal specifications guide
5. User clicks OK to continue
6. Background cloud sync (non-blocking)

### Receipt Rendering
1. Header image decoded to read dimensions
2. Optimal height calculated from aspect ratio
3. Rendered edge-to-edge (full width, no top/left/right margins)
4. Image scales proportionally (no cropping)
5. Content below header retains standard margins

## Benefits

### For Users
- **Immediate feedback** on image quality
- **Clear guidance** on optimal dimensions
- **No more cropped headers** - full image always shown
- **Better print quality** through recommendations
- **Professional results** with proper sizing

### For Developers
- **Production-ready** error handling
- **Detailed logging** for debugging
- **Performance tracking** via existing logger
- **Maintainable code** with clear separation of concerns
- **No breaking changes** - backward compatible

## Quality Standards

### Recommended Specifications
- **Resolution:** 300 DPI for print quality
- **Width:** 1748px (148mm - A5 page width)
- **Height:** 472px (40mm - optimal header height)
- **Aspect ratio:** 3.7:1 (width:height)
- **File size:** 50KB - 2MB (optimal compression)
- **Format:** PNG or JPG (SVG also supported)

### Acceptable Range
- **Width:** 1000-2000px
- **Height:** 150-500px
- **Aspect ratio:** 2:1 to 8:1
- **File size:** <2MB

## Testing Recommendations

1. **Upload test images:**
   - Optimal size (1748x472px)
   - Too small (500x100px)
   - Too large (3000x1000px)
   - Wrong aspect ratio (square, 1000x1000px)
   - Various file sizes (10KB, 500KB, 5MB)

2. **Verify rendering:**
   - Edge-to-edge width (no side margins)
   - Proportional height (no cropping)
   - Multiple page formats (A4, A5, thermal)

3. **Check analysis:**
   - Quality ratings accurate
   - Recommendations relevant
   - Dimensions correctly calculated

## Notes

- Maintains offline-first architecture
- Cloud sync happens in background
- No external dependencies added (uses existing `image` package)
- All changes follow project coding standards
- Production-ready error handling and logging
- Backward compatible with existing headers

