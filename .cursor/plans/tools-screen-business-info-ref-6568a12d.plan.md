<!-- 6568a12d-6ca9-42ec-ae03-a5761bd566bc e35b3419-e2df-4a06-819a-5bbdac839ba8 -->
# Tools Screen & Business Information Refactor Plan

## Changes Overview

1. **Hide Garment Type Management** from Tools screen (keep code intact)
2. **Move PDF Header** to Business Information section in Tools screen
3. **Implement Connectivity-Aware Save** for business info (name, logo, header)
4. **Simplify Order Reminders** - remove customized reminder fields
5. **Verify Sync Completeness** for business settings

---

## 1. Hide Garment Type Management from Tools Screen

**File:** `lib/features/orders/presentation/screens/tools/tools_screen.dart`

**Action:** Comment out or remove the navigation ListTile for "Garment Types & Measurements" (lines 27-37)

- Keep import statement for `GarmentTypeManagementScreen` 
- Add comment noting it's hidden but available for future use

---

## 2. Integrate PDF Header into Business Information Section

**File:** `lib/features/orders/presentation/screens/tools/tools_screen.dart`

**Changes to `_businessProfileSection` method:**

1. Remove the separate "PDF Header" navigation item (lines 38-46)
2. Add PDF header upload UI to `_businessProfileSection` after logo section:

   - Add `ValueNotifier<String>` for header path
   - Display current header status (similar to logo)
   - Add "Upload PDF Header" button
   - Show remove button if header exists

3. Update the Save button to handle all three components:

   - Business name
   - Business logo (with cloud upload)
   - PDF header (with cloud upload)
   - Print logo toggle
   - Order start counter

**Save Button Logic:**

```dart
onPressed: () async {
  // 1. Check connectivity
  final isConnected = await _checkConnectivity();
  
  // 2. Save locally first
  await SettingsService.setBusinessName(name);
  await SettingsService.setBusinessLogo(logoPath);
  await SettingsService.setPrintLogo(printLogo);
  await SettingsService.setPdfHeaderPath(headerPath);
  
  // 3. Try cloud upload if online
  if (isConnected) {
    // Upload logo if local file
    if (logoPath.isNotEmpty && !logoPath.startsWith('http')) {
      await SettingsService.uploadBusinessLogoToCloud(logoPath);
    }
    // Upload header if local file
    if (headerPath.isNotEmpty && !headerPath.startsWith('http')) {
      await SettingsService.uploadPdfHeaderToCloud(headerPath);
    }
    // Success: synced message
  } else {
    // Offline: will sync when connected
  }
}
```

**Helper method to add:**

```dart
Future<bool> _checkConnectivity() async {
  final session = Supabase.instance.client.auth.currentSession;
  if (session == null) return false;
  
  try {
    await Supabase.instance.client
      .from('orders')
      .select('id')
      .limit(1)
      .timeout(Duration(seconds: 3));
    return true;
  } catch (_) {
    return false;
  }
}
```

**Delete file:** `lib/features/orders/presentation/screens/settings/header_templates_screen.dart` (no longer needed)

---

## 3. Verify Settings Sync Infrastructure

**Files to verify (read-only):**

- `lib/shared/services/core/settings_service.dart` - already has `uploadBusinessLogoToCloud()`, `uploadPdfHeaderToCloud()`, `_pushAllToRemote()`
- Supabase schema already includes: `business_logo`, `pdf_header_path`, `print_logo`, `order_start_counters`

**Confirmed working:**

- ✅ Business settings sync to `user_settings` table via `_pushAllToRemote()`
- ✅ Cloud file uploads work (logo and PDF header)
- ✅ Auto-sync on connectivity restored via `ConnectivityService._performSync()`
- ✅ Settings pulled on app init via `AppInitializationService`

---

## 4. Simplify Order Reminder Configuration

**Problem:** Order update methods include redundant `reminderDaysBeforeDelivery` and `reminderTime` fields that are hardcoded constants from `TimezoneHelper`.

**Solution:** Remove these fields entirely, keep only `reminderEnabled` boolean.

### Files to modify:

**A. `lib/shared/services/orders/order_service.dart`**

- Remove reminder field updates from `updateOrder()` method
- The method already doesn't touch reminder fields in the update - verify this is correct

**B. `lib/features/orders/presentation/screens/orders/create_order_screen.dart`**

- In `_updateOrderReminder()` method (lines 873-951):
  - Remove `reminderDaysBeforeDelivery` field updates
  - Remove `reminderTime` field updates
  - Keep only `reminderEnabled` and `notificationId`
- In `_saveOrder()` method (lines 736-765):
  - Remove reminder field updates after order update
  - Simplify to just pass `reminderEnabled` boolean

**C. `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`**

- In `_updateOrderReminder()` method (lines 729-805):
  - Remove `reminderDaysBeforeDelivery` field updates (lines 788-789)
  - Remove `reminderTime` field updates (line 791)
  - Keep only `reminderEnabled` and `notificationId`

**D. Order model construction:**

- In both screens where `models.Order` is constructed for reminder scheduling:
  - Keep using `TimezoneHelper.getDaysBeforeDelivery()` for the notification service
  - But don't persist these fields to database during order updates

**Note:** The actual notification scheduling in `ReminderNotificationService` uses `TimezoneHelper` constants internally - this is fine and should remain unchanged.

---

## 5. Final Verification

**Check these work correctly:**

1. Business info saves locally when offline
2. Business info syncs to cloud when online
3. Logo and header files upload to Supabase Storage
4. Settings sync on app startup pulls business info
5. Connectivity-restored triggers settings sync
6. Order reminders work without extra fields being updated constantly

**No changes needed to:**

- Database schema (already supports all fields)
- Supabase RPC functions (already handles business settings)
- Sync engine (already syncs settings via `SettingsService.pullFromRemote()`)
- Background sync (already includes settings sync)

### To-dos

- [ ] Hide garment type management navigation from Tools screen
- [ ] Integrate PDF header upload UI into business information section
- [ ] Implement connectivity-aware save button for business info (name, logo, header)
- [ ] Delete standalone header templates screen file
- [ ] Remove redundant reminder fields from create_order_screen update methods
- [ ] Remove redundant reminder fields from order_detail_screen update methods
- [ ] Test and verify business settings sync works end-to-end