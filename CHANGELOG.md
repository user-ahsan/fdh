# Changelog

All notable changes to the DulhaHouse Order Management application will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.1.10] - 2025-01-15

### Added

#### 🔄 Measurements System Overhaul
- **Order-Level Measurements Architecture**: Complete refactoring from garment-level to order-level measurements
  - All 19 measurement fields now stored at order level
  - Proper categorization: Shirt (11 fields) and Pant/Trouser (8 fields)
  - String field support for alphanumeric measurements (Shoulder, Turban)
  - Enhanced input validation with 100-character limits
  - Comprehensive data integrity monitoring

#### 📊 Enhanced Synchronization
- **Sync Engine Improvements**: Added robust measurement validation and error handling
  - `_validateAndDecodeMeasurements()` method with 10KB size limits
  - JSON parsing error protection and corruption prevention
  - Enhanced pre-sync validation and post-sync verification
  - Improved realtime sync measurement handling
  - Better error logging and debugging capabilities

#### 🖨️ Printing Features Synchronization
- **Job Sheet Printer Alignment**: Updated to work with order-level measurements
  - Correct measurement categorization (shirt vs trouser)
  - Proper field name consistency across all components
  - Enhanced measurement display and layout
  - Fixed missing fields in trouser measurements set

### Changed

#### 🔧 Technical Improvements
- **Database Operations**: Enhanced encoding/decoding with comprehensive error handling
  - Improved `encodeOrderMeasurements()` and `decodeOrderMeasurements()` methods
  - Enhanced corruption detection and auto-healing mechanisms
  - Better validation for measurement data integrity
  - Robust handling of edge cases and malformed data

#### 🎨 UI Consistency
- **Measurement Editor**: Added input validation and improved user experience
  - Text field validation with character limits
  - Consistent field naming across all components
  - Better error handling and user feedback
  - Unified measurement handling across all screens

#### 📱 Export/Import System
- **Data Preservation**: Updated to correctly handle order-level measurements
  - Proper measurement encoding in export operations
  - Correct measurement decoding in import operations
  - Enhanced data integrity during transfer operations
  - Better error handling for corrupted measurement data

### Fixed

#### 🐛 Critical Bug Fixes
- **Garment Measurements Removal**: Eliminated garment-level measurement references
  - Removed obsolete `GarmentFormWidget` (unused file)
  - Updated help text to reflect order-level measurements
  - Cleaned up database migration code for obsolete garment table
  - Fixed measurement field inconsistencies in printing components

#### 🔄 Sync Issues
- **Realtime Sync**: Fixed missing garments field in realtime operations
  - Added garments field to `OrdersCompanion` creation
  - Enhanced measurement handling in insert/update operations
  - Improved error logging for sync failures
  - Better handling of malformed measurement data

### Technical Details

#### Files Modified
- `lib/shared/widgets/order_measurements_editor.dart` - Added input validation
- `lib/shared/services/core/sync_engine.dart` - Enhanced measurement validation
- `lib/features/printing/domain/printers/job_sheet_printer.dart` - Fixed field categorization
- `lib/features/orders/presentation/screens/settings/help_screen.dart` - Updated help text
- `lib/features/orders/data/db/app_database.dart` - Cleaned up migration code

#### Files Removed
- `lib/features/orders/presentation/screens/garments/garment_form_widget.dart` - Obsolete widget

#### Database Schema
- Measurements now stored in `orders.measurements` column as JSON
- Garments stored as JSON in `orders.garments` column
- Removed obsolete garment table migration code

#### Performance
- Enhanced sync performance with better validation
- Improved error handling reduces sync failures
- Better memory usage with optimized measurement handling

---

## [1.1.9] - 2025-01-15

### Fixed

#### 🔧 App Drawer Linting Errors
- **Missing CorruptionAlertWidget**: Fixed critical compilation errors in app drawer
  - Created missing `CorruptionAlertWidget` class with complete functionality
  - Fixed import error for `corruption_alert_widget.dart` file
  - Resolved "Target of URI doesn't exist" and "isn't a class" errors
  - App drawer now compiles without linting errors
  - Files Created: `lib/shared/widgets/corruption_alert_widget.dart`

#### 📊 Data Integrity Alert System
- **CorruptionAlertWidget Implementation**: Added comprehensive data integrity monitoring
  - Shows data integrity issues when corruption incidents are detected
  - Displays count of orders with resolved integrity issues
  - Includes detailed view dialog showing specific incident information
  - Auto-healing status indicators for automatically resolved issues
  - Dismissible alert with clear all functionality
  - Integrates seamlessly with existing `CorruptionNotifier` provider
  - Professional UI with red-themed warning design

### Technical Details
- **Version**: 1.1.9+11
- **Files Created**:
  - `lib/shared/widgets/corruption_alert_widget.dart` - Complete corruption alert widget
- **Files Modified**:
  - `lib/shared/widgets/app_drawer.dart` - Fixed import and widget usage
- **Provider Integration**: Properly exports `corruptionNotifierProvider` for widget access
- **UI Features**: Responsive design with detailed incident cards and timestamps
- **Error Resolution**: Zero linting errors across all modified files

## [1.1.8] - 2025-01-15

### Fixed

#### 📱 Phone Number Display Consistency
- **Order Card Widget Formatting**: Extended phone number formatting to order cards
  - Phone numbers in order cards now display as `0310-1234567` (single-dash format)
  - Call button in order cards now uses formatted phone `0310-1234567`
  - WhatsApp functionality unchanged (strips to digits and adds country code)
  - Consistent phone display across entire app (order details + order cards + order lists)
  - Files Modified: `lib/features/orders/presentation/widgets/order_card_widget.dart`

### Technical Details

- Phone display is now uniform throughout the application
- Display format: `0310-1234567` (visual presentation everywhere)
- Call format: `tel:0310-1234567` (tel: scheme handles dashes automatically)
- WhatsApp format: `923101234567` (strips all non-digits for WhatsApp API)

## [1.1.7] - 2025-01-15

### Fixed

#### 🔄 Order Sync Improvements
- **Garments Not Being Fetched from Cloud**: Fixed critical sync issue
  - Added `garments` field to Supabase SELECT query in sync engine
  - Added `measurements` field to Supabase SELECT query for completeness
  - Garments JSON now properly stored in local database during sync
  - Fixed issue where orders like "awais" had garments in cloud but not displayed in app
  - Files Modified: `lib/shared/services/core/sync_engine.dart`

- **Measurements Not Syncing on Low-End Devices**: Improved reliability
  - Increased fetch timeout from 2s to 5s for better network tolerance
  - Increased push timeout from 2s to 10s to accommodate slow devices/networks
  - Enhanced error handling with detailed logging (payload size, garments count, etc.)
  - Push operations now skip failed orders instead of marking them as synced
  - Better error messages for debugging sync failures
  - Files Modified: `lib/shared/services/core/sync_engine.dart`

#### 📱 Phone Number Display & WhatsApp UX
- **Phone Number Formatting**: Improved display format throughout app
  - Added new `formatPhoneNumberForDisplay()` method with single-dash format
  - Phone numbers now display as `0310-1234567` (instead of `0310-123-4567`)
  - Cleaner, more readable format for Pakistani phone numbers
  - Call button uses formatted phone number
  - Files Modified: `lib/shared/services/validation/validation_service.dart`

- **Removed WhatsApp Dialogue Box**: Streamlined user experience
  - WhatsApp now automatically falls back to web version when app not installed
  - Removed "WhatsApp Not Found" dialogue prompt
  - Seamless transition: tries app → tries business app → opens web automatically
  - WhatsApp Web functionality remains unchanged and working perfectly
  - Better UX with no interruptions
  - Files Modified:
    - `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`
    - `lib/features/orders/presentation/widgets/order_card_widget.dart`

### Technical Details

- **Sync Engine Optimization**:
  - Remote order fetch now includes all necessary fields (garments, measurements)
  - Proper JSON encoding/decoding for both string and object formats from Supabase
  - Timeout adjustments prevent premature failures on slower connections
  - Detailed metadata logging helps diagnose future sync issues

- **Phone Number Handling**:
  - Display format: `0310-1234567` (visual presentation)
  - WhatsApp format: `923101234567` (strips all non-digits for API)
  - Call format: `tel:0310-1234567` (tel: scheme handles dashes automatically)

## [1.1.6] - 2025-01-14

### Fixed

#### 📱 WhatsApp Integration Improvements
- **Phone Number Formatting**: Fixed automatic "+" addition to phone numbers
  - Changed regex from `r'[^\d+]'` to `r'\D'` to remove all non-digits including "+"
  - Phone numbers like "03101234567" now stay as-is without modifications
  - WhatsApp URLs now correctly formatted for Pakistani phone numbers
- **Enhanced WhatsApp Launch Strategy**: Implemented robust 3-tier fallback system
  - First tries regular WhatsApp app (`whatsapp://` scheme)
  - Falls back to WhatsApp Business if regular app not available
  - Shows clear, user-friendly dialog offering WhatsApp Web as final fallback
  - Dialog explains "WhatsApp is not installed on your device" with "Use Web" option
  - Uses `https://wa.me/` for cross-platform web compatibility
  - Better UX on devices without WhatsApp installed

#### 🖨️ Job Sheet Printing Enhancements
- **Removed Editable Preview for Job Sheets**: Streamlined printing workflow
  - Job sheets now print directly without showing preview screen
  - Removed all tailor_sheet handling from EditablePrintPreviewScreen
  - Editable preview now only handles customer receipts
  - Cleaner, faster printing experience for job sheets
- **Fixed Notes Section**: Changed to blank space for handwritten notes
  - Notes section now always shows "Notes:" heading with empty space below
  - Removed automatic printing of order notes content
  - Provides 60px blank space for tailors to write custom notes by hand
  - More practical for production environment
- **Fixed Measurements Display**: Corrected measurements to use order-level only
  - Removed incorrect garment-level measurement integration
  - All measurements now properly sourced from order.orderMeasurements
  - Simplified measurement collection logic
  - Supports both numeric values (e.g., "36") and text values (e.g., "Slim Fit")
  - Maintains proper categorization into Shirt and Trouser sections

#### 💰 Payment Validation Updates
- **Removed Advance Amount Restriction**: Business requirement change
  - Advance payment can now exceed total amount
  - Useful for deposits on future orders
  - Removed validation from create_order_screen.dart
  - Removed validation from print_data_provider.dart
  - Removed validation from create_order_use_case.dart
  - Kept validation that advance cannot be negative

### Changed

#### 📝 Code Quality
- **Cleaned Up Unused Code**: Removed obsolete functions and imports
  - Removed unused import: SettingsService from editable_print_preview_screen.dart
  - Removed unused import: JobSheetPrinter from editable_print_preview_screen.dart
  - Removed unused methods: _calculateContentHeight, _estimateGarmentsHeight, _estimateMeasurementsHeight, _estimateNotesHeight
  - Improved code maintainability and reduced bundle size

#### 🔧 Technical Improvements
- **WhatsApp Integration**: Enhanced error handling and user messaging
- **Print System**: Simplified job sheet generation flow
- **Data Flow**: Corrected measurements data source for job sheets
- **Validation Logic**: Updated to match business requirements

### Technical Details
- **Version**: 1.1.6+8
- **Files Modified**:
  - `lib/features/orders/presentation/widgets/order_card_widget.dart` - WhatsApp fixes
  - `lib/features/orders/presentation/screens/orders/order_detail_screen.dart` - WhatsApp fixes
  - `lib/features/printing/presentation/editable_print_preview_screen.dart` - Removed job sheet handling
  - `lib/features/orders/presentation/screens/orders/create_order_screen.dart` - Removed advance validation
  - `lib/features/printing/domain/print_data_provider.dart` - Removed advance validation
  - `lib/shared/use_cases/create_order_use_case.dart` - Removed advance validation
  - `lib/features/printing/domain/printers/job_sheet_printer.dart` - Fixed notes and measurements
- **Linter Status**: All changes pass linter validation with zero errors
- **Backwards Compatibility**: Fully compatible with existing orders and data

## [1.1.5] - 2025-01-13

### Fixed

#### 🔧 Measurements Data Sync
- **Critical Measurements Sync Bug**: Fixed major data synchronization issues with measurements fields
  - Resolved JSONB vs TEXT type mismatch between local SQLite and Supabase database
  - Fixed double-encoded JSON data corruption in existing orders
  - Standardized measurements handling across all sync services (sync_service.dart, sync_engine.dart, realtime_sync_service.dart)
  - Corrected inconsistent null vs empty object handling in sync payloads
- **Data Integrity Improvements**:
  - Enhanced measurements encoding/decoding with robust error handling
  - Added comprehensive data validation during sync operations
  - Implemented automatic data cleanup for corrupted measurements
  - Fixed view dependencies that were preventing schema updates
- **Sync Service Consistency**:
  - Unified measurements data format across all sync methods
  - Fixed measurements payload inconsistency (now sends `null` instead of `{}` for empty measurements)
  - Improved error handling and logging for measurements operations

#### 🗄️ Database Schema Fixes
- **Supabase Schema Update**: Created migration script to convert measurements column from JSONB to TEXT
  - Handles existing view dependencies (active_orders, completed_orders)
  - Safely migrates existing data while preserving all measurements
  - Cleans up double-encoded JSON data automatically
  - Includes verification steps to ensure successful migration

### Changed

#### 🔄 Sync Operations
- **Measurements Sync**: All measurements now sync reliably between local and remote databases
- **Data Format**: Standardized measurements storage as TEXT with JSON string content
- **Error Handling**: Enhanced error detection and recovery for measurements data

### Technical Details
- **Version**: 1.1.5+7
- **Files Modified**:
  - `lib/features/sync/data/sync_service.dart` - Fixed measurements payload consistency
  - `lib/shared/services/core/sync_engine.dart` - Standardized measurements handling
  - `lib/shared/services/realtime/realtime_sync_service.dart` - Unified measurements processing
  - `docs/fix-measurements-schema.sql` - Database migration script for schema fix
- **Database Migration**: Required Supabase schema update to convert measurements column type
- **Data Recovery**: Automatic cleanup of corrupted measurements data during migration
- **Backwards Compatibility**: All existing measurements data preserved and restored

## [1.1.4] - 2025-01-13

### Fixed

#### ⚡ Performance Improvements
- **Analytics Dashboard Performance**: Optimized chart rendering to eliminate frame drops
  - Wrapped LineChart and PieChart with `useMemoized` to prevent unnecessary rebuilds
  - Reduced chart animation duration to 150ms for smoother performance
  - Added `clipBehavior: Clip.hardEdge` to reduce overdraw
  - Charts now only rebuild when data dependencies change

#### 🖨️ Print System Fixes
- **Job Sheet Watermark Display**: Fixed watermark not appearing on job sheets
  - Removed `height: 0` constraint that was hiding watermarks
  - Implemented proper positioning using `pw.Positioned.fill` and `pw.Stack`
  - Watermarks now display correctly with configurable opacity and rotation
- **Logo Size Configuration**: Added adjustable logo size for job sheets
  - New `jobSheetLogoSize` setting with range 50-200px (default: 100px)
  - Added logo size slider in Print Settings screen
  - Logo properly scales with PDF scale factor

### Changed

#### 🎨 UI Improvements
- **Print Settings Screen**: Added logo size control slider
  - Slider with 30 divisions for precise control
  - Real-time size preview display
  - Size preference persists across sessions

#### 🔧 Technical Improvements
- **Chart Widgets**: Extracted LineChart and PieChart into separate `HookWidget` components
- **Performance Optimization**: Memoized expensive chart calculations
- **Settings Service**: Added `jobSheetLogoSize` setting with proper validation (50-200px range)

### Technical Details
- **Version**: 1.1.4+6
- **Files Modified**:
  - `lib/features/analytics/presentation/screens/analytics_dashboard_screen.dart` - Chart optimization
  - `lib/features/printing/domain/printers/job_sheet_printer.dart` - Watermark fix and logo size
  - `lib/shared/services/core/settings_service.dart` - Logo size setting
  - `lib/features/orders/presentation/screens/settings/print_settings_screen.dart` - Logo size UI
- **Performance Gains**:
  - Analytics dashboard now maintains 60fps during scrolling
  - Eliminated frame skipping (previously 30-116 frames dropped)
  - Chart renders are now isolated and optimized

## [1.1.3] - 2025-01-12

### Added

#### 🖨️ Print Settings Configuration
- **Comprehensive Print Settings**: Added dedicated print configuration screen accessible via Tools → Print Configuration
- **Watermark Controls**: 
  - Separate watermark settings for receipts and job sheets
  - Toggle switches to enable/disable watermarks
  - Custom watermark text input with business name fallback
  - Opacity slider (1-30%) for fine-tuning watermark visibility
- **Page Size Configuration**:
  - Support for standard page sizes: A4, A5, Letter, Legal
  - Custom page size option with unit selection (inches, mm, cm)
  - Real-time preview of current configuration
  - Input validation for custom dimensions
- **Production-Ready Features**:
  - Local-only settings storage (no cloud sync as requested)
  - Graceful fallbacks and error handling
  - Input validation with helpful error messages
  - Backwards compatibility with existing installations

#### 🔧 Technical Improvements
- **Settings Service Enhancement**: Added new watermark and page size settings with proper getters/setters
- **PDF Generation Updates**: 
  - `getConfiguredPageFormat()` method for dynamic page size selection
  - Configurable watermark rendering for both receipts and job sheets
  - Unit conversion support (mm/cm to inches) for custom page sizes
- **Print Integration**: Updated all print calls to use configured page format instead of hardcoded A5
- **UI Components**: New `PrintSettingsScreen` with intuitive controls and real-time preview

### Changed

#### 📱 User Experience
- **Tools Screen**: Added "Print Configuration" section for easy access to print settings
- **Print Workflow**: All printing operations now respect user-configured page sizes and watermark settings
- **Settings Management**: Print settings are stored locally and persist across app sessions

#### 🖨️ Printing System
- **Dynamic Page Formats**: Replaced hardcoded A5 format with configurable page size system
- **Watermark System**: Enhanced watermark rendering with user-configurable text and opacity
- **Job Sheet Printing**: Added watermark support to job sheets with proper scaling
- **Receipt Printing**: Updated receipt watermark system to use configurable settings

### Technical Details
- **Files Modified**: 
  - `lib/shared/services/core/settings_service.dart` - Added new settings keys and methods
  - `lib/features/printing/domain/printers/pdf_printer.dart` - Added page format helper and updated watermark logic
  - `lib/features/printing/domain/printers/job_sheet_printer.dart` - Added watermark support
  - `lib/features/orders/presentation/screens/settings/print_settings_screen.dart` - New settings UI
  - `lib/features/orders/presentation/screens/tools/tools_screen.dart` - Added navigation
  - Updated all print call locations to use configured format
- **Settings Keys Added**: 10 new local-only settings for watermark and page size configuration
- **Backwards Compatibility**: Existing users see sensible defaults (A5 page size, watermarks disabled)

## [1.1.2] - 2025-01-12

### Fixed

#### 🖨️ Job Sheet Printing
- **Measurements Display**: Fixed critical bug where measurements were not appearing in job sheets after order creation
- **Direct Printing**: Streamlined job sheet printing flow to bypass edit/preview screen and print directly
- **UI Improvements**: 
  - Removed delivery date from job sheet layout for cleaner appearance
  - Increased logo size from 60 to 100 scale units for better visibility
- **Code Cleanup**: Removed unused `JobSheetEditScreen` and cleaned up imports

#### 🔧 Technical Improvements
- Fixed type mismatch issues in measurement decoding
- Improved error handling in print operations
- Enhanced code maintainability by removing deprecated components

### Changed

#### 📱 User Experience
- Job sheet printing now goes directly to printer setup without intermediate screens
- Faster printing workflow for improved productivity
- Cleaner job sheet layout with better logo visibility

## [1.1.1] - 2025-10-12

### Changed

#### 🎨 UI Improvements
- **Currency Symbol**: Changed from "PKR" to "Rs" for better readability and standard formatting
- **Financial Labels**: Updated analytics dashboard labels for clarity:
  - "Total Revenue" → "Total"
  - "Total Paid" → "Total Advance"
  - "Remaining" → "Total Balance"

#### 📝 Documentation
- Updated analytics dashboard guide with new terminology
- Updated all formulas to reflect new label names
- Updated version history and release notes

### Technical Details
- Version bumped to 1.1.1+3
- UI-only changes, no breaking changes
- Fully backward compatible
- No database migrations required

---

## [1.1.0] - 2025-10-12

### Added

#### 🎯 Analytics Dashboard
- **Comprehensive Analytics Dashboard** with real-time business insights
  - Financial overview (total amount, total advance, total balance)
  - Order statistics (total, active, completed, overdue)
  - 30-day revenue trend chart with interactive tooltips
  - Payment collection rate with pie chart visualization
  - Top 5 customers by revenue
  - Orders breakdown by status
  - Period-based metrics (today, week, month)
  - Average order value and payment tracking

#### ⚡ Performance Optimizations
- **Offline-First Architecture** for analytics with intelligent caching
  - 5-minute in-memory cache for analytics data
  - Cache-first strategy for instant subsequent loads
  - 50x faster performance on cached data (1-3ms vs 100ms)
- **Smooth Animations & Transitions**
  - 300ms fade animations between states
  - Bouncing scroll physics for natural feel
  - Debounced UI updates to prevent rapid re-renders
- **Memory Management**
  - AutoDispose providers for automatic cleanup
  - RepaintBoundary isolation on expensive widgets
  - useMemoized hooks to prevent object recreation
- **Performance Logging** integration throughout analytics

#### 📤 Export Features
- CSV export of complete analytics data
- Share reports via any app (email, messaging, cloud storage)
- Comprehensive data snapshot including all metrics and trends

### Changed
- **Navigation**: Analytics Dashboard now accessible from app drawer (below Export Data)
- **UI Performance**: Optimized widget rendering with RepaintBoundary wrappers
- **Chart Rendering**: Memoized expensive calculations for smoother scrolling
- **Provider Architecture**: Upgraded to use autoDispose for better memory management

### Performance Improvements
- First analytics load: 100ms → 50-70ms (30-50% faster)
- Cached analytics load: 100ms → 1-3ms (50x faster)
- Date range change: 120ms → 20-30ms (4x faster)
- Maintained 60fps scrolling (< 16ms frame time)
- Zero memory leaks with automatic cleanup

### Documentation
- Added comprehensive Analytics Dashboard user guide
- Added Analytics optimization technical documentation
- Updated development documentation with new features

---

## [1.0.0] - 2024-01-15

### Initial Release

#### Core Features
- **Order Management**
  - Create, edit, and delete orders
  - Track order status (active, completed, cancelled)
  - Delivery date management
  - Customer information tracking
  - Order number generation

#### Garment Management
- Multiple garment types support
- Garment-specific pricing
- Measurements tracking
- Attachments support (images, documents)

#### Payment Tracking
- Total amount calculation
- Advance payment recording
- Remaining balance tracking
- Payment history

#### Offline-First Architecture
- Local SQLite database with Drift ORM
- Background synchronization with Supabase
- Conflict resolution
- Works completely offline

#### Synchronization
- Real-time sync with Supabase backend
- Optimistic UI updates
- Automatic conflict resolution
- Network-aware sync strategies
- Background sync service

#### Printing & Export
- PDF job sheet generation
- Thermal printer support
- Custom business logos and headers
- ZIP export/import for data backup

#### Security
- Row-Level Security (RLS) policies
- User authentication with Supabase Auth
- Encrypted data transmission
- Local data protection

#### UI/UX
- Material Design 3 implementation
- Dark/light theme support
- Responsive layouts
- Search and filter capabilities
- Pull-to-refresh
- Skeleton loading states

#### Notifications
- Delivery reminder notifications
- Configurable reminder timing
- Notification history tracking

#### Settings & Customization
- Business information configuration
- Theme preferences
- Sync settings
- Currency and date format options
- Print preferences

#### Tools
- Database integrity checks
- Cache management
- Import/Export functionality
- Data synchronization tools

---

## Version History

- **1.1.9** (2025-01-15) - App Drawer Linting Fixes & Data Integrity Alert System
- **1.1.8** (2025-01-15) - Phone Number Display Consistency
- **1.1.7** (2025-01-15) - Order Sync Improvements & WhatsApp UX
- **1.1.6** (2025-01-14) - WhatsApp Integration & Job Sheet Printing Enhancements
- **1.1.5** (2025-01-13) - Measurements Data Sync Bug Fixes
- **1.1.4** (2025-01-13) - Performance & Print System Fixes
- **1.1.3** (2025-01-12) - Print Settings Configuration
- **1.1.2** (2025-01-12) - Job Sheet Printing Fixes
- **1.1.1** (2025-10-12) - UI Label Improvements & Currency Update
- **1.1.0** (2025-10-12) - Analytics Dashboard & Performance Optimizations
- **1.0.0** (2024-01-15) - Initial Release

---

## Upgrade Notes

### From 1.0.0 to 1.1.0

#### Database Changes
- No database migrations required
- New analytics data computed from existing orders
- All existing data remains compatible

#### New Features Available
1. Navigate to Menu → Analytics Dashboard to view business insights
2. Use pull-to-refresh to update analytics data
3. Export analytics reports via the share button

#### Performance Improvements
- Analytics data is cached for 5 minutes
- First load will take ~50-70ms to compute
- Subsequent loads are instant (~1-3ms from cache)
- Cache automatically refreshes every 5 minutes

#### Breaking Changes
- None. This is a backward-compatible update.

---

## Support

For issues, questions, or feature requests, please refer to:
- User Guide: `docs/analytics-dashboard-guide.md`
- Technical Documentation: `docs/analytics-optimization-summary.md`
- Development Guide: `docs/04-development.md`

---

**Build Number Format**: `major.minor.patch+build`
- Major: Breaking changes
- Minor: New features (backward compatible)
- Patch: Bug fixes
- Build: Internal build number

