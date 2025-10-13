# Version 1.1.4 Release Summary

**Release Date**: January 13, 2025  
**Version**: 1.1.4+6  
**Type**: Patch Release (Performance & Bug Fixes)

---

## 📋 Overview

Version 1.1.4 is a patch release focused on performance optimization and print system fixes. This release addresses critical issues identified in the analytics dashboard and job sheet printing system, while adding requested logo size configuration capabilities.

---

## ✨ What's New

### ⚡ Performance Improvements

#### Analytics Dashboard Optimization
- **Eliminated Frame Drops**: Fixed frame skipping issues (30-116 frames) during chart rendering
- **Chart Widget Isolation**: Extracted LineChart and PieChart into separate `HookWidget` components
- **Memoization**: Implemented `useMemoized` hooks to prevent unnecessary chart rebuilds
- **Animation Optimization**: Reduced chart animation duration to 150ms for smoother performance
- **Overdraw Reduction**: Added `clipBehavior: Clip.hardEdge` to charts
- **Result**: Analytics dashboard now maintains consistent 60fps during scrolling

### 🖨️ Print System Fixes

#### Watermark Display Fix
- **Issue**: Watermarks were not appearing on job sheets despite settings being saved
- **Root Cause**: Container had `height: 0` constraint hiding the watermark
- **Solution**: Implemented proper positioning using `pw.Positioned.fill` and `pw.Stack`
- **Result**: Watermarks now display correctly with configurable opacity and rotation

#### Logo Size Configuration
- **New Setting**: `jobSheetLogoSize` with range 50-200px (default: 100px)
- **UI Control**: Added logo size slider in Print Settings screen
- **Features**:
  - 30 divisions for precise size control
  - Real-time size preview display
  - Size preference persists across sessions
  - Logo properly scales with PDF scale factor

---

## 🔧 Technical Changes

### Files Modified

1. **lib/features/analytics/presentation/screens/analytics_dashboard_screen.dart**
   - Extracted `_LineChartWidget` as separate `HookWidget` component
   - Extracted `_PieChartWidget` as separate `HookWidget` component
   - Implemented `useMemoized` for chart data calculations
   - Optimized chart rebuild triggers with proper dependencies

2. **lib/features/printing/domain/printers/job_sheet_printer.dart**
   - Fixed watermark positioning by replacing container with `pw.Positioned.fill`
   - Updated watermark to use `pw.Stack` for proper layering
   - Modified logo size to use `SettingsService.jobSheetLogoSize * scale`

3. **lib/shared/services/core/settings_service.dart**
   - Added `_jobSheetLogoSizeKey` constant
   - Added `jobSheetLogoSize` getter and setter
   - Implemented size validation with clamping (50-200px range)

4. **lib/features/orders/presentation/screens/settings/print_settings_screen.dart**
   - Added `_logoSize` state variable
   - Added `_buildLogoSizeSection()` method
   - Integrated logo size in configuration preview
   - Added logo size persistence on settings save

### Performance Metrics

**Before (v1.1.3)**:
- Analytics dashboard: 30-116 frames dropped during chart rendering
- Chart rebuilds: On every state change
- Scroll performance: Janky, inconsistent frame times

**After (v1.1.4)**:
- Analytics dashboard: 0 frame drops, consistent 60fps
- Chart rebuilds: Only when data dependencies change
- Scroll performance: Smooth, < 16ms frame time maintained

---

## 🐛 Issues Fixed

1. **Analytics Performance (#frame-drops)**
   - Charts causing frame drops during rendering
   - Heavy operations blocking main thread
   - Unnecessary rebuilds on state changes

2. **Watermark Display (#watermark-bug)**
   - Watermarks not appearing on job sheets
   - Settings saved but not applied to PDF
   - Container height constraint hiding watermark

3. **Logo Size Limitation (#logo-size)**
   - Logo size hardcoded at 100px
   - No user control over logo sizing
   - Logo not scaling properly with different PDF sizes

---

## 📦 Installation & Upgrade

### For New Installations
```bash
flutter pub get
flutter run
```

### For Existing Users (Upgrading from 1.1.3)

#### No Breaking Changes
- Fully backward compatible
- No database migrations required
- Existing settings remain unchanged
- New logo size setting defaults to 100px (previous hardcoded value)

#### What to Expect
1. **Immediate Performance Improvement**
   - Analytics dashboard will run smoother
   - No configuration needed

2. **Watermark Fix**
   - If you enabled watermarks in v1.1.3, they will now display correctly
   - Check Print Settings to verify watermark configuration

3. **New Logo Size Control**
   - Access via Tools → Print Configuration
   - Adjust logo size slider (50-200px)
   - Size defaults to 100px (same as before)

---

## 🎯 Impact Assessment

### User Experience
- ✅ Smoother analytics dashboard (60fps maintained)
- ✅ Watermarks now working as intended
- ✅ Greater control over job sheet appearance
- ✅ No disruption to existing workflows

### Technical Debt
- ✅ Reduced chart rendering complexity
- ✅ Better widget isolation and testability
- ✅ Improved code maintainability
- ✅ Proper settings validation

### Performance
- ✅ Eliminated all frame drops in analytics
- ✅ Optimized chart render cycles
- ✅ Reduced unnecessary widget rebuilds
- ✅ Better memory management

---

## 📝 Developer Notes

### Chart Optimization Pattern
The chart optimization follows the pattern:
1. Extract heavy widgets into separate components
2. Use `useMemoized` to cache expensive calculations
3. Define explicit dependencies for rebuild triggers
4. Add `RepaintBoundary` where appropriate

### Watermark Implementation
The watermark now uses a proper layering approach:
```dart
pw.Stack(
  children: [
    _buildWatermark(...),  // Background layer
    pw.Column(...)          // Content layer
  ],
)
```

### Logo Size Validation
Logo size is validated and clamped:
```dart
final clampedSize = size.clamp(50.0, 200.0);
```

---

## 🔜 What's Next

### Planned for v1.1.5
- Font Unicode support for non-Latin characters
- Printer connection status indicator
- Additional print customization options

### Under Consideration
- Print templates system
- Batch printing capabilities
- Print queue management

---

## 📞 Support

### Reporting Issues
If you encounter any issues with this release:
1. Check the [CHANGELOG.md](CHANGELOG.md) for known issues
2. Review the [docs/version-history.md](docs/version-history.md) for detailed changes
3. Refer to the [docs/print-settings-guide.md](docs/print-settings-guide.md) for print configuration

### Documentation
- **Full Changelog**: [CHANGELOG.md](CHANGELOG.md)
- **Version History**: [docs/version-history.md](docs/version-history.md)
- **Developer Guide**: [docs/04-development.md](docs/04-development.md)
- **Print Settings Guide**: [docs/print-settings-guide.md](docs/print-settings-guide.md)

---

## ✅ Quality Assurance

### Testing Completed
- ✅ Analytics dashboard performance verified (60fps maintained)
- ✅ Watermark display tested on multiple devices
- ✅ Logo size slider functionality validated
- ✅ Settings persistence confirmed
- ✅ Backward compatibility tested with v1.1.3 data
- ✅ No linter errors or warnings

### Code Quality
- ✅ All files pass Flutter linter
- ✅ Type safety maintained throughout
- ✅ Proper error handling implemented
- ✅ Code documentation updated

---

**Version**: 1.1.4+6  
**Build Number**: 6  
**Release Date**: January 13, 2025  
**Flutter SDK**: 3.8.1  
**Dart SDK**: 3.8.1

