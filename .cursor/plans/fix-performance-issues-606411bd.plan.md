<!-- 606411bd-85e9-4298-88eb-79d17b6ff675 7b3f1d5c-3ca0-44f1-8add-9a39c39c9eec -->
# Fix Performance Issues and Database Locks

## Critical Issues Identified

### 1. Database Lock Contention (CRITICAL)

- Multiple isolates accessing database simultaneously:
  - Main thread (app initialization)
  - 3 background WorkManager tasks (syncOrders, immediateSync x2)
  - Each with separate Supabase instance
- Error: `SqliteException(5): database is locked`

### 2. Slow Connectivity Check Blocking Startup (CRITICAL)

- `isOnline` check takes **3145ms** (blocking)
- Causes `syncPendingOrdersWithResult` to take **3149ms**
- Network probe in `_probeReachability()` is synchronous

### 3. UI Thread Performance (CRITICAL)

- Skipped 103, 41, 198 frames during startup
- Davey event: **1664ms** (should be ~16ms for 60fps)
- Services initialized sequentially instead of parallel

### 4. Background Sync Conflicts (HIGH)

- 3 simultaneous background tasks at startup
- WorkManager tasks cancelled/rescheduled immediately
- Multiple Supabase initializations in different isolates

## Implementation Plan

### Phase 1: Fix Database Lock Contention

**File: `lib/features/orders/data/db/app_database.dart`**

- Add database connection pooling configuration
- Implement single-writer multiple-reader pattern
- Add WAL (Write-Ahead Logging) mode for better concurrency
- Add connection timeout and busy timeout settings

**File: `lib/features/orders/data/db/open_connection.dart`**

```dart
// Configure SQLite for better concurrency
PRAGMA journal_mode=WAL;
PRAGMA busy_timeout=5000;
PRAGMA cache_size=-64000; // 64MB cache
```

**File: `lib/features/sync/data/background_sync_service.dart`**

- Prevent multiple simultaneous background syncs with global mutex
- Cancel pending background tasks before registering new ones
- Debounce background sync requests (minimum 5 seconds apart)
- Share database instance instead of creating new ones in isolates

### Phase 2: Optimize Connectivity Service

**File: `lib/shared/services/core/connectivity_service.dart`**

- Move `_probeReachability()` to non-blocking background compute
- Cache connectivity status for 10 seconds to avoid repeated checks
- Use HTTP HEAD request with 500ms timeout instead of database query
- Make initial connectivity check optimistic (assume online, verify later)
- Lines 281-435: Refactor `_probeReachability()` to use isolates

### Phase 3: Optimize Startup Sequence

**File: `lib/main.dart`**

- Parallelize critical service initialization (lines 230-293)
- Defer background sync initialization until after first frame
- Delay data sync by 2-3 seconds to let UI render first
- Current sequential services (1040ms + 1106ms) → parallel (max ~1200ms)

**Changes:**

```dart
// Before: Sequential (slow)
await SettingsService.initialize();
await ConnectivityService.initialize();
await BackgroundSyncService.initialize();
await NotificationService.initialize();

// After: Parallel (fast)
await Future.wait([
  SettingsService.initialize(),
  ConnectivityService.initialize(),
  networkProcessor.start(),
], eagerError: false);

// Defer heavy services
Future.delayed(Duration(seconds: 1), () {
  BackgroundSyncService.initialize();
  NotificationService.initialize();
});
```

### Phase 4: Fix Background Sync Coordination

**File: `lib/features/sync/data/background_sync_service.dart`**

- Add static mutex to prevent concurrent background syncs
- Check if sync already in progress before starting new one (lines 248-298)
- Cancel all pending WorkManager tasks on app startup
- Increase `initialDelay` from 30s to 2 minutes to avoid startup conflicts

**File: `lib/shared/services/core/sync_engine.dart`**

- Add debouncing to `syncAll()` (5 second minimum between syncs)
- Skip sync if one is already in progress (lines 79-100)
- Optimize database queries:
  - Reduce batch size from unlimited to 50 orders
  - Add query timeout (2 seconds)
  - Use indexed fields (updated_at) for filtering

### Phase 5: Offload Heavy Work from Main Thread

**File: `lib/main.dart`**

- Use `compute()` or `Future.microtask()` for:
  - Database initialization (line 203-205)
  - Settings sync (line 235-240)
  - Initial connectivity check (line 254-257)
- Schedule work using `WidgetsBinding.scheduleFrameCallback()`

**File: `lib/shared/services/core/connectivity_service.dart`**

- Move `_performSyncAsync()` to true background isolate (lines 542-576)
- Use `Future.microtask()` for database operations

### Phase 6: Optimize Database Operations

**File: `lib/features/orders/data/db/orders_dao.dart`**

- Batch database writes instead of individual inserts
- Use transactions for related operations
- Add connection timeout for long-running queries

**File: `lib/shared/services/core/sync_engine.dart`**

- Implement proper batch upserts (lines 252-322)
- Use prepared statements for repeated queries
- Add `await _yield()` every 5 operations to prevent blocking (lines 306-309)

## Expected Performance Improvements

### Before:

- App startup: **1295ms** (blocking)
- Database lock errors: Multiple per session
- Frame drops: 103-198 frames
- Connectivity check: **3145ms**
- Service initialization: Sequential (**2146ms** total)

### After:

- App startup: **~400ms** (non-blocking)
- Database lock errors: Zero
- Frame drops: <10 frames
- Connectivity check: **<100ms** (cached/async)
- Service initialization: Parallel (**~500ms** max)

## Testing Strategy

1. Monitor startup performance with PerformanceLogger
2. Test offline mode initialization
3. Test rapid app open/close cycles
4. Verify no database lock errors in logs
5. Check frame drops reduced to <10 during startup
6. Verify background sync doesn't interfere with UI

### To-dos

- [ ] Configure SQLite for better concurrency (WAL mode, busy timeout, connection pooling)
- [ ] Add mutex to prevent concurrent background syncs and cancel pending tasks at startup
- [ ] Make connectivity checks non-blocking with caching and background compute
- [ ] Parallelize critical service initialization in main.dart
- [ ] Defer background sync and notifications until after first frame
- [ ] Optimize sync engine with debouncing, batch operations, and query limits
- [ ] Move heavy operations to background using compute() and microtasks
- [ ] Implement proper batch database operations with transactions