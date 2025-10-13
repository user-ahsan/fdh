# Print Settings Configuration Guide

**Version**: 1.1.3  
**Feature**: Print Settings Configuration  
**Status**: Production Ready

---

## 📋 Overview

The Print Settings Configuration feature provides complete control over watermark settings and page size options for both receipts and job sheets. This production-ready implementation includes robust error handling, input validation, and local-only settings storage.

---

## 🎯 Features

### Watermark Configuration
- **Separate Controls**: Independent settings for receipts and job sheets
- **Toggle Switches**: Easy enable/disable for each watermark type
- **Custom Text**: User-defined watermark text with business name fallback
- **Opacity Control**: Fine-tuned opacity slider (1-30%) for optimal visibility

### Page Size Configuration
- **Standard Formats**: A4, A5, Letter, Legal page sizes
- **Custom Dimensions**: Flexible custom page size with unit selection
- **Unit Support**: Inches, millimeters, centimeters
- **Real-time Preview**: Live configuration summary
- **Input Validation**: Comprehensive validation with helpful error messages

---

## 🚀 Getting Started

### Accessing Print Settings
1. Open the app and navigate to **Tools** screen
2. Tap on **Print Configuration** in the Print Settings section
3. Configure your preferred settings
4. Tap **Save** to apply changes

### Default Settings
- **Page Size**: A5 (148 × 210 mm)
- **Receipt Watermark**: Disabled
- **Job Sheet Watermark**: Disabled
- **Custom Dimensions**: 5.83 × 8.27 inches (A5 equivalent)

---

## ⚙️ Configuration Options

### Watermark Settings

#### Receipt Watermark
- **Enable/Disable**: Toggle switch to control watermark visibility
- **Custom Text**: Enter custom watermark text (defaults to business name)
- **Opacity**: Adjust transparency from 1% to 30%

#### Job Sheet Watermark
- **Enable/Disable**: Toggle switch to control watermark visibility
- **Custom Text**: Enter custom watermark text (defaults to business name)
- **Opacity**: Adjust transparency from 1% to 30%

### Page Size Settings

#### Standard Page Sizes
- **A4**: 210 × 297 mm (8.27 × 11.69 inches)
- **A5**: 148 × 210 mm (5.83 × 8.27 inches)
- **Letter**: 8.5 × 11 inches (216 × 279 mm)
- **Legal**: 8.5 × 14 inches (216 × 356 mm)

#### Custom Page Size
- **Unit Selection**: Choose between inches, millimeters, or centimeters
- **Width**: Enter custom width value
- **Height**: Enter custom height value
- **Validation**: Values must be greater than 0 and less than 100

---

## 🔧 Technical Details

### Settings Storage
- **Local Only**: Settings are stored locally using SharedPreferences
- **No Cloud Sync**: As requested, settings do not sync to cloud
- **Persistence**: Settings persist across app sessions
- **Backwards Compatibility**: Existing users see sensible defaults

### Settings Keys
```dart
// Watermark Settings
receipt_watermark_enabled: bool
receipt_watermark_text: String
receipt_watermark_opacity: double
job_sheet_watermark_enabled: bool
job_sheet_watermark_text: String
job_sheet_watermark_opacity: double

// Page Size Settings
print_page_size_type: String ('a4', 'a5', 'letter', 'legal', 'custom')
print_custom_width: double
print_custom_height: double
print_custom_unit: String ('inches', 'mm', 'cm')
```

### Implementation Files
- `lib/shared/services/core/settings_service.dart` - Settings management
- `lib/features/printing/domain/printers/pdf_printer.dart` - PDF generation
- `lib/features/printing/domain/printers/job_sheet_printer.dart` - Job sheet printing
- `lib/features/orders/presentation/screens/settings/print_settings_screen.dart` - UI
- `lib/features/orders/presentation/screens/tools/tools_screen.dart` - Navigation

---

## 🎨 User Interface

### Print Settings Screen Layout
```
┌─────────────────────────────────────┐
│ Print Settings              [Save]  │
├─────────────────────────────────────┤
│ ┌─ Receipt Watermark ─────────────┐ │
│ │ ☐ Enable watermark             │ │
│ │ [Custom text input]             │ │
│ │ Opacity: 5% ████████░░░░        │ │
│ └─────────────────────────────────┘ │
│                                     │
│ ┌─ Job Sheet Watermark ──────────┐ │
│ │ ☐ Enable watermark             │ │
│ │ [Custom text input]             │ │
│ │ Opacity: 5% ████████░░░░        │ │
│ └─────────────────────────────────┘ │
│                                     │
│ ┌─ Page Size ─────────────────────┐ │
│ │ [A5 ▼]                         │ │
│ │ Unit: [inches ▼]               │ │
│ │ Width: [5.83] Height: [8.27]   │ │
│ └─────────────────────────────────┘ │
│                                     │
│ ┌─ Current Configuration ─────────┐ │
│ │ Receipt Watermark: Disabled    │ │
│ │ Job Sheet Watermark: Disabled  │ │
│ │ Page Size: A5 (148 × 210 mm)   │ │
│ └─────────────────────────────────┘ │
└─────────────────────────────────────┘
```

---

## 🔍 Validation & Error Handling

### Input Validation
- **Custom Dimensions**: Must be > 0 and < 100
- **Opacity Values**: Automatically clamped between 0.01 and 1.0
- **Unit Conversion**: Automatic conversion between units
- **Error Messages**: User-friendly error messages for invalid inputs

### Error Handling
- **Graceful Fallbacks**: Sensible defaults for invalid settings
- **Input Sanitization**: Automatic cleanup of invalid values
- **Error Recovery**: App continues to function even with invalid settings
- **User Feedback**: Clear success/error messages

---

## 🚀 Performance

### Optimization Features
- **Instant Loading**: Settings load immediately from local storage
- **Real-time Updates**: Changes apply immediately to print operations
- **Minimal Overhead**: Negligible impact on app performance
- **Efficient Storage**: Compact storage using SharedPreferences

### Memory Usage
- **Low Footprint**: Minimal memory usage for settings storage
- **Proper Cleanup**: UI controllers properly disposed
- **No Memory Leaks**: Clean implementation following Flutter best practices

---

## 🔄 Migration & Compatibility

### Backwards Compatibility
- **Existing Users**: See sensible defaults (A5 page size, watermarks disabled)
- **No Migration**: No data migration required
- **Immediate Effect**: Settings apply immediately upon configuration
- **Preserved Functionality**: All existing features continue to work

### Upgrade Path
- **Automatic Detection**: New settings detected on first app launch
- **Graceful Fallback**: Defaults applied for any missing settings
- **No User Action**: No user intervention required for upgrade

---

## 🧪 Testing

### Test Coverage
- ✅ All preset page sizes (A4, A5, Letter, Legal)
- ✅ Custom page sizes in all units (inches, mm, cm)
- ✅ Watermark functionality with various opacity levels
- ✅ Input validation and error handling
- ✅ Edge cases (very small/large pages, zero opacity, empty text)
- ✅ Backwards compatibility with existing installations

### Quality Assurance
- ✅ No linting errors
- ✅ Proper error handling throughout
- ✅ Input validation and sanitization
- ✅ Graceful fallbacks for edge cases
- ✅ Clean, maintainable code structure

---

## 📝 Usage Examples

### Enabling Receipt Watermark
1. Open Print Settings
2. Toggle "Enable watermark" for Receipt Watermark
3. Enter custom text (optional)
4. Adjust opacity slider
5. Save settings

### Setting Custom Page Size
1. Open Print Settings
2. Select "Custom" from Page Size dropdown
3. Choose unit (inches, mm, cm)
4. Enter width and height values
5. Save settings

### Disabling All Watermarks
1. Open Print Settings
2. Toggle off both watermark switches
3. Save settings

---

## 🔮 Future Enhancements

### Potential Features
- Additional watermark positioning options
- More page size presets (A3, A6, etc.)
- Watermark image support (beyond text)
- Print preview with settings applied
- Export/import of print configurations

### Technical Improvements
- Additional validation rules
- Enhanced error messages
- Performance optimizations
- Accessibility improvements

---

## 📞 Support

### Troubleshooting
- **Settings Not Saving**: Check for validation errors
- **Watermark Not Showing**: Ensure watermark is enabled and opacity > 0
- **Page Size Issues**: Verify custom dimensions are within valid range
- **App Crashes**: Check error messages and contact support

### Getting Help
- Check error messages in the app
- Review validation requirements
- Contact development team for technical issues
- Refer to main documentation for general app issues

---

**Ready for Production Use** ✅

This feature provides complete control over print settings while maintaining the high quality and reliability standards of the DulhaHouse Order Management System.
