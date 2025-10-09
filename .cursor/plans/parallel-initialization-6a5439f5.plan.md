<!-- 6a5439f5-d583-42ba-85cf-088123f6008c 6560dbae-4738-4ba9-8f7d-47e2b376ba82 -->
# Parallel Initialization Optimization

## Problem Analysis

The app is skipping 93 frames during startup because initialization tasks are blocking the main thread:

- Supabase initialization (30ms+)
- Database initialization with migrations (100-200ms)
- Settings sync (50-100ms)  
- Full data sync (508ms as logged)
- Services initialized sequentially with hardcoded delays

## Solution Strategy

### 1. Optimize `main()` function

**File:** `lib/main.dart`

- Keep Supabase and ErrorHandling initialization (required before app runs)
- These are lightweight, but ensure they don't block unnecessarily

### 2. Parallelize Database & Service Initialization  

**File:** `lib/main.dart` (AuthWrapper)

- Remove sequential `Future.delayed()` calls
- Initialize all non-dependent services in parallel using `Future.wait()`
- Show splash only until database is ready (not until all services are ready)
- Move to UI immediately after DB initialization

### 3. Background Sync After UI Load

**File:** `lib/shared/services/core/app_initialization_service.dart`

- Split sync into parallel tasks:
- Settings pull (lightweight, quick)
- Orders sync (heavy, can be background)
- Garment types sync
- Use `compute()` or separate isolates for heavy sync operations
- Remove blocking `await` on sync during initialization

### 4. Optimize SyncEngine for Parallelism

**File:** `lib/shared/services/core/sync_engine.dart`

- Reduce `_yield()` delays from 5ms to 0ms (just use `Future.value()`)
- Run `_syncGarmentTypes()` and `_syncOrdersAndGarments()` in parallel using `Future.wait()`
- Batch database operations are already good, keep them
- Remove unnecessary debouncing during initial sync

### 5. Reduce Service Initialization Delays

**File:** `lib/main.dart` (_initializeDeferredServices)

- Remove hardcoded delays (1500ms, 2000ms, 5000ms)
- Use `Future.wait()` to parallelize:
- SettingsService.initialize()
- BackgroundSyncService.initialize()
- ConnectivityService.initialize()
- ReminderNotificationService().initialize()
- Only AppInitializationService depends on session, defer it until after UI shows

### 6. Optimize Database Self-Heal Migrations

**File:** `lib/features/orders/data/db/app_database.dart`

- Move `_runSelfHealMigrations()` to background after initial connection
- Cache schema version check to avoid repeated SharedPreferences reads
- Run migrations only when schema version changes

## Implementation Order

1. **Parallelize service initialization in AuthWrapper** - Remove delays, use `Future.wait()`
2. **Show UI immediately after DB ready** - Remove dependency on all services being ready
3. **Move sync to background** - Make AppInitializationService non-blocking
4. **Optimize SyncEngine** - Parallel sync operations, reduce yields
5. **Optimize database migrations** - Background self-heal, cached version checks

## Expected Performance Improvements

- **Frame drops:** 93 → <10 frames
- **Time to UI:** ~2000ms → ~300ms (database init only)
- **Sync completion:** Still ~500ms but non-blocking (happens in background)
- **Main thread pressure:** Reduced by ~70%

## Files to Modify

1. `lib/main.dart` - AuthWrapper initialization flow
2. `lib/shared/services/core/app_initialization_service.dart` - Parallel sync
3. `lib/shared/services/core/sync_engine.dart` - Parallel sync operations
4. `lib/features/orders/data/db/app_database.dart` - Background migrations

### To-dos

- [ ] Parallelize service initialization in AuthWrapper using Future.wait() and remove hardcoded delays
- [ ] Show UI immediately after database initialization, remove dependency on all services
- [ ] Move AppInitializationService sync operations to background (non-blocking)
- [ ] Parallelize sync operations in SyncEngine and reduce yield delays
- [ ] Move database self-heal migrations to background with version caching