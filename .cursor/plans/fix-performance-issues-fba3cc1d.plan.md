<!-- fba3cc1d-6a63-4922-ae67-27ef32cbd823 147e557b-258d-47e0-9e42-d6badb1d7963 -->
# Fix Critical Performance Issues

## Problem Analysis

The app is skipping 75-115 frames during startup due to 2+ seconds of synchronous work on the main thread. Services are initialized too early and blocking UI rendering.

## Implementation Plan

### 1. Optimize Main Thread - Defer Service Initialization

**File: `lib/main.dart`**

Changes needed in `_AuthWrapperState`:

- Remove services from `_initializeDeferredServices()` that can wait
- Move BackgroundSyncService initialization to after first frame is painted
- Move NotificationService initialization to lazy loading (when first needed)
- Keep only critical services: Settings, Connectivity, Database
- Increase splash timer from 50ms to 300ms to allow proper initialization

Specific changes:

- Lines 220-387: Refactor `_initializeDeferredServices()`
- Move BackgroundSyncService (lines 248-265) to new `_initializeBackgroundServices()` method called after 2 seconds
- Move NotificationService (lines 286-338) to lazy singleton pattern
- Keep only Settings, Connectivity, NetworkProcessor in initial load
- Lines 178-186: Change splash timer from 50ms to 300ms

### 2. Fix WorkManager Duplicate Initialization  

**File: `lib/features/sync/data/background_sync_service.dart`**

The background callback is re-initializing Flutter/WorkManager unnecessarily:

- Lines 303-360: Modify `callbackDispatcher()`
- Don't initialize WorkManager in background isolate
- Check if Supabase is already initialized before calling `Supabase.initialize()`
- Wrap in try-catch and silently skip if already initialized
- Remove unnecessary Supabase re-initialization on lines 310-328

Change logic:

```dart
// Before initializing, check if already done
if (Supabase.instance.client.auth.currentSession != null) {
  // Already initialized, skip
}
```

### 3. Optimize Connectivity Service - Remove Database Queries

**File: `lib/shared/services/core/connectivity_service.dart`**

Reachability checks are doing expensive database queries:

- Lines 280-425: Refactor `_probeReachability()` 
- Replace database query (lines 291-296) with lightweight HTTP ping
- Use `http.head()` to Supabase auth endpoint instead
- Reduce timeout from 1s to 500ms
- Cache successful reachability for 30 seconds (currently 15s)

Replace with:

```dart
// Lightweight HTTP ping instead of database query
final response = await http.head(
  Uri.parse('${Supabase.instance.client.supabaseUrl}/auth/v1/health'),
).timeout(const Duration(milliseconds: 500));
return response.statusCode == 200;
```

### 4. Implement Progressive Loading

**File: `lib/main.dart`**

Add staged initialization:

- Lines 158-176: Add three-stage initialization
  - Stage 1 (immediate): Database, basic UI
  - Stage 2 (after 1s): Settings, Connectivity
  - Stage 3 (after 3s): BackgroundSync, Realtime, Notifications
- Show splash until Stage 1 completes
- Show loading indicator during Stage 2-3
- Let user interact with app during Stage 3

New methods to add:

```dart
Future<void> _initializeCriticalServices() async {
  // Database only
}

Future<void> _initializeEssentialServices() async {
  // Settings, Connectivity
}

Future<void> _initializeBackgroundServices() async {
  // BackgroundSync, Realtime, Notifications
}
```

### 5. Make NotificationService Lazy

**File: `lib/shared/services/notifications/reminder_notification_service.dart`**

NotificationService takes 1555ms but isn't needed immediately:

- Lines 30-58: Ensure `initialize()` is truly async
- Move timezone initialization to lazy load
- Don't block on permission requests
- Only initialize when first notification is scheduled
- Lines 87-133: Call `initialize()` in `scheduleOrderReminder()` if not initialized

The service already has `_initialized` flag (line 19), just ensure it's used everywhere.

### 6. Optimize Settings Service

**File: `lib/shared/services/core/settings_service.dart`**

Ensure SharedPreferences doesn't block:

- Lines 73-75: Already async, but add timeout
- Add 100ms timeout to initialization
- Use cached values if timeout occurs
- Implement retry logic for failed loads

### 7. Add Performance Monitoring

**Files: `lib/main.dart`, `lib/shared/services/core/performance_logger.dart`**

Add tracking to verify improvements:

- Log frame build times
- Track service initialization separately
- Add warning if any service takes >500ms
- Monitor total startup time

## Expected Improvements

- Main thread initialization: 2130ms → ~300ms (85% reduction)
- Frames skipped: 75-115 → <10
- Time to first interaction: ~3s → ~500ms
- BackgroundSync initialization: No longer blocks UI
- NotificationService: Lazy loaded when needed

## Testing Checklist

- [ ] App starts without frame skipping
- [ ] No FlutterJNI duplicate initialization warnings
- [ ] Services initialize in background without blocking UI
- [ ] Notifications still work when first scheduled
- [ ] Background sync still runs on schedule
- [ ] No regression in offline functionality
- [ ] Memory usage remains stable

### To-dos

- [ ] Refactor _initializeDeferredServices to defer non-critical services and implement staged initialization
- [ ] Fix WorkManager duplicate initialization in background callback by checking if already initialized
- [ ] Replace database query in _probeReachability with lightweight HTTP ping
- [ ] Implement three-stage progressive loading with splash screen timing adjustments
- [ ] Ensure NotificationService initialization is truly lazy and doesn't block
- [ ] Add timeout to Settings service initialization with fallback to cached values
- [ ] Add performance monitoring to track startup improvements
- [ ] Test all changes and verify no frame skipping, no duplicate initialization warnings, and all features still work