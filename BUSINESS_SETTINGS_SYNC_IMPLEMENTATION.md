# Business Settings Sync Implementation - Summary

## Overview
Successfully implemented production-grade synchronization for business profile settings (logo, print logo toggle, order start counters) and PDF header uploads with Supabase backend using cloud storage for files, smart timestamp-based merging, and background synchronization while maintaining offline-first functionality.

## Changes Implemented

### 1. Supabase Schema Updates (`supabase_setup.sql`)

**Added columns to `user_settings` table:**
- `business_logo TEXT` - URL to Supabase Storage
- `print_logo BOOLEAN DEFAULT FALSE` - Toggle for showing logo on receipts
- `pdf_header_path TEXT` - URL to Supabase Storage for PDF headers
- `order_start_counters JSONB DEFAULT '{}'::jsonb` - Year to counter mapping
- `currency TEXT DEFAULT 'PKR'`
- `date_format TEXT DEFAULT 'dd/MM/yyyy'`
- `time_format TEXT DEFAULT '24'`
- `print_header TEXT`

**Removed deprecated columns:**
- `business_ntn`
- `tax_rate`
- `business_email`

**Updated `upsert_user_settings` RPC function** to handle new columns.

### 2. SettingsService Core Changes (`lib/shared/services/core/settings_service.dart`)

**Removed Deprecated Settings:**
- Removed `businessNtn`, `taxRate`, `defaultPrintMethod`, `printFooter` getters/setters
- Removed corresponding keys and export/import references

**Added Timestamp Tracking:**
- Added `_settingsTimestampsKey` for tracking per-field modification times
- Added helper methods: `_getTimestamps()`, `_updateTimestamp()`, `_getTimestamp()`
- Updated all setters to call `_updateTimestamp()` before pushing to remote

**Cloud File Upload/Download:**
- Implemented `uploadBusinessLogoToCloud(String localPath)` - Uploads logo to Supabase Storage, returns cloud URL
- Implemented `downloadBusinessLogoFromCloud(String cloudUrl)` - Downloads and caches logo locally
- Enhanced `uploadPdfHeaderToCloud()` - Simplified and improved error handling
- Implemented `downloadPdfHeaderFromCloud(String cloudUrl)` - Downloads and caches PDF header locally

**Pull from Remote with Smart Merge:**
- Implemented `pullFromRemote()` method with timestamp-based conflict resolution
- Uses explicit type parameters for type-safe merging
- Handles file downloads automatically for logo and PDF header
- Suppresses remote push during import to avoid sync loops
- Merges JSONB `order_start_counters` correctly

**Updated Remote Push:**
- Modified `_pushAllToRemote()` to include new fields:
  - `business_logo`, `print_logo`, `pdf_header_path`, `order_start_counters`
  - `currency`, `date_format`, `time_format`, `print_header`, `business_address`, `business_phone`
- Removed deprecated fields: `business_ntn`, `tax_rate`

**Updated Export/Import:**
- Modified `exportSettings()` to include `pdfHeaderPath` and remove deprecated fields
- Modified `importSettings()` to handle `pdfHeaderPath` and skip deprecated fields

### 3. App Initialization (`lib/shared/services/core/app_initialization_service.dart`)

**Added Background Settings Sync:**
- Added post-frame callback to pull settings from remote after authentication check
- Runs asynchronously without blocking app startup
- Silent failure with error logging only

### 4. Connectivity Service (`lib/shared/services/core/connectivity_service.dart`)

**Added Settings Sync to Background Sync:**
- Calls `SettingsService.pullFromRemote()` after `SyncEngine.syncAll()`
- Ensures settings stay in sync when connectivity is restored
- Includes logging for debugging

### 5. PDF Printer (`lib/features/printing/domain/printers/pdf_printer.dart`)

**Updated Cloud URL Handling:**
- Modified `_buildPdfHeader()` to handle cloud URLs
- Throws exception for uncached cloud URLs to trigger fallback to default header
- Note: Cloud URLs should be downloaded and cached via `pullFromRemote()` before PDF generation

**Removed Deprecated Fields:**
- Removed `businessNtn` references
- Removed NTN display from PDF receipts

### 6. Logo Upload UI Updates

**Unified Settings Screen** (`lib/features/orders/presentation/screens/settings/unified_settings_screen.dart`):
- Updated `_pickLogo()` to upload logo to cloud storage after local copy
- Shows appropriate success/failure messages
- Stores cloud URL in settings while keeping local file as cache

**Tools Screen** (`lib/features/orders/presentation/screens/tools/tools_screen.dart`):
- Updated business profile logo upload to use cloud storage
- Added comprehensive error handling with user-friendly messages
- Maintains local cache for offline use

## Technical Implementation Details

### Offline-First Architecture
1. Local SharedPreferences is always the source of truth for the running app
2. Remote sync happens asynchronously in background
3. Merge conflicts resolved using timestamps (most recent wins)
4. File downloads are cached locally; cloud URLs are fallback
5. All sync operations wrapped in try-catch to never block UI

### File Storage Structure
- **Supabase Storage Bucket:** `user_files`
- **Business Logo Path:** `business_logo_{userId}_{timestamp}.{ext}`
- **PDF Header Path:** `pdf_header_{userId}_{timestamp}.pdf`
- Files are uploaded to cloud and cached locally

### Timestamp-Based Conflict Resolution
- Each setting field has an individual timestamp tracked in SharedPreferences
- Format: `{"business_name": "2025-10-09T12:34:56Z", ...}`
- During merge, remote value is used if:
  - Local timestamp doesn't exist (never been set locally), OR
  - Remote `updated_at` > local timestamp
- Otherwise, local value is kept (local is newer)

### Error Handling
- All cloud operations wrapped in try-catch
- Fallback to local-only if cloud fails
- User-friendly error messages in UI
- Silent failure in background sync (logged only)

## Files Modified

1. `supabase_setup.sql` - Schema and RPC function updates
2. `lib/shared/services/core/settings_service.dart` - Core sync logic (810 lines)
3. `lib/shared/services/core/app_initialization_service.dart` - Startup settings pull
4. `lib/features/printing/domain/printers/pdf_printer.dart` - Cloud file handling
5. `lib/features/orders/presentation/screens/settings/unified_settings_screen.dart` - Logo upload
6. `lib/features/orders/presentation/screens/tools/tools_screen.dart` - Logo upload
7. `lib/shared/services/core/connectivity_service.dart` - Background settings sync

## Testing Recommendations

1. **Fresh Install Test:**
   - Install app on new device
   - Login with existing account
   - Verify settings are pulled from cloud
   - Verify logo and PDF header download and display correctly

2. **Upload Test:**
   - Upload new business logo
   - Verify cloud upload success message
   - Check Supabase Storage for uploaded file
   - Verify settings table updated with cloud URL

3. **Sync Test:**
   - Make changes on Device A
   - Wait for background sync
   - Open app on Device B
   - Verify changes appear after pull

4. **Offline Test:**
   - Disable internet
   - Make local changes
   - Re-enable internet
   - Verify changes sync to cloud

5. **Conflict Resolution Test:**
   - Make different changes on two devices while offline
   - Bring both online
   - Verify timestamp-based resolution works correctly

## Migration Notes for Existing Users

Existing users will experience:
- Settings automatically pulled from cloud on next app start
- Local settings preserved if newer than cloud
- Logo and PDF header files downloaded to cache on first use
- Deprecated settings (NTN, tax rate) removed from export/import

## Future Enhancements (Out of Scope)

- Auto-cleanup of old files in Supabase Storage
- Compression for uploaded images
- Support for multiple business profiles
- Settings versioning for rollback capability

