<!-- 0684b32a-819e-4c14-af9b-a618c4a418f2 7fc1ddba-076d-45aa-8211-0900b8157dcc -->
# Business Profile & PDF Header Cloud Sync Implementation

## Overview

Implement production-grade synchronization for business profile settings (logo, print logo toggle, order start counters) and PDF header uploads with Supabase backend. Files will be uploaded to Supabase Storage with URLs stored in the database. Settings will use smart timestamp-based merging for conflict resolution while maintaining offline-first architecture.

## Changes Required

### 1. Update Supabase Schema (`supabase_setup.sql`)

**Add missing columns to `user_settings` table:**

- `business_logo` TEXT (URL to Supabase Storage)
- `print_logo` BOOLEAN DEFAULT FALSE
- `pdf_header_path` TEXT (URL to Supabase Storage)
- `order_start_counters` JSONB DEFAULT '{}'::jsonb (stores year -> counter mapping)
- `currency` TEXT DEFAULT 'PKR'
- `date_format` TEXT DEFAULT 'dd/MM/yyyy'
- `time_format` TEXT DEFAULT '24'
- `print_header` TEXT

**Remove deprecated columns:**

- `business_ntn`
- `tax_rate`
- `business_email`

**Update the `upsert_user_settings` RPC function** to handle new columns.

### 2. SettingsService - Remove Deprecated Settings

**File:** `lib/shared/services/core/settings_service.dart`

- Remove `businessNtn`, `taxRate`, `defaultPrintMethod`, `printFooter` getters/setters
- Remove corresponding keys: `_businessNtnKey`, `_taxRateKey`, `_defaultPrintMethodKey`, `_printFooterKey`
- Update `exportSettings()` to remove deprecated fields
- Update `importSettings()` to skip deprecated fields

### 3. SettingsService - Add Cloud File Upload

**File:** `lib/shared/services/core/settings_service.dart`

**Business Logo Upload:**

- Enhance `setBusinessLogo()` to detect local file paths and auto-upload to Supabase Storage
- Add `uploadBusinessLogoToCloud(String localPath)` method
- Add `downloadBusinessLogoFromCloud(String cloudUrl)` method with local caching
- Store cloud URL in SharedPreferences and sync to `user_settings` table

**PDF Header Upload:**

- Current `uploadPdfHeaderToCloud()` exists but needs enhancement
- Add proper error handling and retry logic
- Add `downloadPdfHeaderFromCloud()` with local caching
- Update `setPdfHeaderPath()` to auto-upload if local file detected

### 4. SettingsService - Pull from Remote with Smart Merge

**Add new methods:**

```dart
/// Pull settings from Supabase and merge with local using timestamps
static Future<void> pullFromRemote() async
```

**Merge strategy (timestamp-based):**

1. Fetch remote settings from `user_settings` table
2. For each setting field:

   - If local has never been set (null/default) → use remote value
   - If remote `updated_at` > local last modified → use remote value
   - Otherwise → keep local value (local is newer)

3. For files (logo, PDF header):

   - Download from cloud URL to local cache if not already cached
   - Store both cloud URL and local cached path

4. Update local SharedPreferences with merged values
5. Suppress remote push during import to avoid sync loop

**Track individual setting timestamps:**

- Add internal map to track when each setting was last modified locally
- Use JSON in SharedPreferences: `_settingsTimestampsKey`
- Update timestamp whenever a setter is called

### 5. SettingsService - Update Remote Push

**Modify `_pushAllToRemote()`:**

- Add `business_logo` (cloud URL)
- Add `print_logo`
- Add `pdf_header_path` (cloud URL)
- Add `order_start_counters` (JSONB)
- Add `currency`, `date_format`, `time_format`, `print_header`
- Remove `business_ntn`, `tax_rate`
- Include individual field timestamps in payload for server-side conflict resolution

**Modify `_upsertUserSettingsRemote()`:**

- Update column discovery logic to handle new columns
- Ensure JSONB fields are properly serialized

### 6. App Initialization - Background Settings Sync

**File:** `lib/shared/services/core/app_initialization_service.dart`

**Add settings pull on initialization:**

```dart
// After user authentication check
if (session != null) {
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await SettingsService.pullFromRemote();
    } catch (e) {
      // Log error but don't block app startup
    }
  });
}
```

### 7. PDF Printer - Handle Cloud URLs

**File:** `lib/features/printing/domain/printers/pdf_printer.dart`

**Update `_buildPdfHeader()` method:**

- Check if `pdfHeaderPath` is a cloud URL (`startsWith('http')`)
- Download and cache the file locally using `SettingsService.downloadPdfHeaderFromCloud()`
- Use cached local file for PDF generation
- Current placeholder logic at lines 226-246 needs actual implementation

### 8. Business Logo Upload - Migrate to Cloud Storage

**File:** `lib/features/orders/presentation/screens/settings/unified_settings_screen.dart`

**Update `_pickLogo()` method (around line 714):**

- After copying to local app directory, call `SettingsService.uploadBusinessLogoToCloud(logoFile.path)`
- Store returned cloud URL via `SettingsService.setBusinessLogo(cloudUrl)`
- Keep local file as cache
- Show user-friendly messages for upload status

**File:** `lib/features/orders/presentation/screens/tools/tools_screen.dart`

**Update business profile section (around line 186):**

- Same cloud upload logic after logo selection
- Update to work with cloud URLs

### 9. PDF Header Upload Screen - Enhance Cloud Sync

**File:** `lib/features/orders/presentation/screens/settings/header_templates_screen.dart`

**Current implementation already calls `uploadPdfHeaderToCloud()` (line 53)**

- Already has fallback logic
- Just needs the enhanced backend methods from step 3

### 10. Connectivity Service - Trigger Settings Sync

**File:** `lib/shared/services/core/connectivity_service.dart`

**Add settings sync to `_performSync()` (around line 368):**

```dart
// After SyncEngine.syncAll()
await SettingsService.pullFromRemote();
```

This ensures settings stay in sync when connectivity is restored.

## Technical Details

### Offline-First Guarantees

1. Local SharedPreferences is always the source of truth for the running app
2. Remote sync happens asynchronously in background
3. Merge conflicts resolved using timestamps (most recent wins)
4. File downloads are cached locally; cloud URLs are fallback
5. All sync operations wrapped in try-catch to never block UI

### File Storage Structure

- **Supabase Storage Bucket:** `user_files` (already exists)
- **Business Logo Path:** `business_logo_{userId}_{timestamp}.{ext}`
- **PDF Header Path:** `pdf_header_{userId}_{timestamp}.pdf`
- Old files can be cleaned up manually via Supabase dashboard (optional enhancement)

### Timestamp Tracking

- Store per-field timestamps in SharedPreferences: `_settings_timestamps`
- Format: `{"business_name": "2025-10-09T12:34:56Z", ...}`
- Updated on every setter call
- Used for smart merge during pull

### Error Handling

- All cloud operations wrapped in try-catch
- Fallback to local-only if cloud fails
- User-friendly error messages in UI
- Silent failure in background sync (logged only)

## Files to Modify

1. `supabase_setup.sql` - Schema updates
2. `lib/shared/services/core/settings_service.dart` - Core sync logic
3. `lib/shared/services/core/app_initialization_service.dart` - Pull on startup
4. `lib/features/printing/domain/printers/pdf_printer.dart` - Cloud file handling
5. `lib/features/orders/presentation/screens/settings/unified_settings_screen.dart` - Logo upload
6. `lib/features/orders/presentation/screens/tools/tools_screen.dart` - Logo upload
7. `lib/shared/services/core/connectivity_service.dart` - Background settings sync

### To-dos

- [x] Update supabase_setup.sql to add missing columns (business_logo, print_logo, pdf_header_path, order_start_counters, currency, date_format, time_format, print_header) and remove deprecated ones (business_ntn, tax_rate, business_email)
- [x] Remove deprecated settings (businessNtn, taxRate, defaultPrintMethod, printFooter) from SettingsService including getters, setters, keys, and export/import methods
- [x] Add per-field timestamp tracking to SettingsService for smart merge conflict resolution
- [x] Implement uploadBusinessLogoToCloud() and enhance uploadPdfHeaderToCloud() with proper error handling and retry logic
- [x] Implement downloadBusinessLogoFromCloud() and downloadPdfHeaderFromCloud() with local caching
- [x] Implement pullFromRemote() method with smart timestamp-based merging logic
- [x] Update _pushAllToRemote() to include new fields and remove deprecated ones, ensure proper JSONB serialization
- [x] Add background settings pull to app_initialization_service.dart after authentication check
- [x] Update _buildPdfHeader() in pdf_printer.dart to download and cache cloud URLs
- [x] Update _pickLogo() in unified_settings_screen.dart to upload to cloud storage
- [x] Update business profile logo upload in tools_screen.dart to use cloud storage
- [x] Add settings sync to ConnectivityService._performSync() for background synchronization
- [x] Remove deprecated settings UI elements from unified_settings_screen.dart