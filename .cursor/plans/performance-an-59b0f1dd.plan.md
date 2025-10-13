<!-- 59b0f1dd-953f-49b5-846a-7bc894c6ea36 79615296-747b-465f-8727-91eac3a0f6bb -->
# Performance and Print Settings Fixes

## Issues Identified

### 1. **Analytics Chart Performance (Frame Skipping)** 

- **Problem**: LineChart and PieChart in `analytics_dashboard_screen.dart` cause frame drops
- **Root Cause**: Charts rebuild on every state change, heavy rendering operations on main thread
- **Lines**: 539-663 (LineChart), 743-763 (PieChart)

### 2. **Watermark Not Applied to Job Sheet**

- **Problem**: Settings saved in `print_settings_screen.dart` but not used in PDF generation
- **Root Cause**: `job_sheet_printer.dart` reads settings but watermark positioned at height:0 (line 288)
- **Current Code**: Line 274-314 checks settings but container has `height: 0`

### 3. **Missing Logo Size Control**

- **Problem**: No setting to adjust logo size in job sheet
- **Current**: Logo size is `100 * scale` (line 325) - not configurable

## Implementation Plan

### Task 1: Fix Analytics Chart Performance

**File**: `lib/features/analytics/presentation/screens/analytics_dashboard_screen.dart`

**Changes**:

1. Wrap LineChart with `useMemoized` to prevent rebuilds (lines 539-663)
2. Wrap PieChart with `useMemoized` to prevent rebuilds (lines 743-763)
3. Add `clipBehavior: Clip.hardEdge` to reduce overdraw
4. Reduce chart animation duration or disable for better performance
5. Consider adding a setting to toggle chart display

### Task 2: Fix Watermark Implementation in Job Sheet

**File**: `lib/features/printing/domain/printers/job_sheet_printer.dart`

**Issue**: Watermark container has `height: 0` making it invisible

**Current Code** (lines 286-314):

```dart
return pw.Container(
  alignment: pw.Alignment.center,
  height: 0,  // ← THIS IS THE PROBLEM
  child: pw.Stack(...)
);
```

**Fix**: Remove `height: 0` and use proper positioning with `pw.Positioned.fill` or absolute positioning

### Task 3: Add Logo Size Setting

**Files**:

- `lib/shared/services/core/settings_service.dart` (add setting)
- `lib/features/orders/presentation/screens/settings/print_settings_screen.dart` (add UI)
- `lib/features/printing/domain/printers/job_sheet_printer.dart` (apply setting)

**Implementation**:

1. Add `jobSheetLogoSize` setting (default: 100.0, range: 50-200)
2. Add slider in Print Settings screen
3. Use setting in job sheet: `final logoSize = SettingsService.jobSheetLogoSize * scale`

## Files to Modify

1. `lib/features/analytics/presentation/screens/analytics_dashboard_screen.dart` - Optimize charts
2. `lib/features/printing/domain/printers/job_sheet_printer.dart` - Fix watermark, add logo size
3. `lib/shared/services/core/settings_service.dart` - Add logo size setting
4. `lib/features/orders/presentation/screens/settings/print_settings_screen.dart` - Add logo size control

## Expected Outcomes

1. ✅ Analytics dashboard runs smoothly without frame drops
2. ✅ Watermarks display correctly on job sheets when enabled
3. ✅ Logo size adjustable from Print Settings (50px - 200px)
4. ✅ All settings persist correctly

### To-dos

- [ ] Optimize analytics chart rendering with useMemoized and reduce overdraw
- [ ] Fix job sheet watermark positioning by removing height:0 constraint
- [ ] Add jobSheetLogoSize setting to SettingsService (50-200 range)
- [ ] Add logo size slider to Print Settings screen
- [ ] Apply logo size setting in job_sheet_printer.dart