<!-- cf0b84d0-f58f-4d2b-ae2c-63f79d3aac28 3d00ef45-38c7-4d72-b10f-e38ed47058c0 -->
# App Initialization & Performance Optimization Plan

## Current Issues (from logs)

- **Skipped 43 frames** during notification service initialization
- **Skipped 90 frames** during database initialization  
- **Davey jank: 767ms** - too much work on main thread
- Sync operations taking **1069ms** during startup
- Database self-healing migrations run on every open
- Multiple services initialized sequentially in `main()`

## Root Causes

1. **Heavy main() sequence**: `lib/main.dart` initializes 6+ services sequentially before `runApp`
2. **Database opened twice**: Once in `AppInitializationService`, again in `AuthWrapper`
3. **Self-healing migrations**: `app_database.dart` runs PRAGMA checks + ALTER TABLE on every open
4. **Notification service blocking**: `ReminderNotificationService` requests permissions synchronously
5. **Sync in postFrameCallback**: Still causes jank because it runs on main thread
6. **Settings pull blocking**: `SettingsService.pullFromRemote()` has 10s timeout

## Optimizations

### 1. Streamline main() initialization

**File**: `lib/main.dart`

- Keep only critical services: Supabase, ErrorHandling
- Remove: ConnectivityService, SettingsService, BackgroundSyncService, NotificationService, UserActionLogger
- Move deferred services to AuthWrapper after first frame
- Reduce sequential blocking

### 2. Consolidate database initialization  

**File**: `lib/main.dart` & `lib/shared/services/core/app_initialization_service.dart`

- Remove duplicate database init from `AppInitializationService`
- Keep single init in `AuthWrapper._initializeDatabase()`
- Use Isolate for database opening to avoid blocking main thread

### 3. Optimize database migrations

**File**: `lib/features/orders/data/db/app_database.dart`

- Cache migration check results in SharedPreferences
- Skip self-healing migrations if schema version matches and cache is valid
- Run PRAGMA checks only on first install or schema upgrade
- Reduce `_runSelfHealMigrations()` overhead by ~80%

### 4. Defer notification service initialization

**File**: `lib/shared/services/notifications/reminder_notification_service.dart`

- Move initialization from `main()` to background (5s delay)
- Don't block on permission requests during startup
- Use compute() or separate Isolate for timezone initialization

### 5. Optimize sync engine

**File**: `lib/shared/services/core/sync_engine.dart`

- Reduce initial sync page size from 50 to 20 orders
- Add debounce to prevent overlapping syncs
- Skip diagnostics during startup (move to manual trigger)
- Batch database writes more aggressively

### 6. Defer connectivity monitoring

**File**: `lib/shared/services/core/connectivity_service.dart`

- Move from `main()` to post-frame callback
- Use lazy initialization pattern
- Reduce initial reachability probe timeout from implicit to 2s max

### 7. Optimize settings service

**File**: `lib/shared/services/core/settings_service.dart`

- Reduce `pullFromRemote()` timeout from 10s to 3s
- Cache remote settings and use stale-while-revalidate pattern
- Skip remote pull if last pull was <5 minutes ago

### 8. Lazy load AuthWrapper initialization

**File**: `lib/main.dart`

- Show splash immediately
- Initialize DB in background thread
- Stream progress updates to splash screen
- Only show "Continue Offline" after 2s (not 500ms)

## Implementation Order

1. **Cache database migration state** (biggest impact)
2. **Move services out of main()** to AuthWrapper post-frame
3. **Reduce sync initial page size** and add debounce
4. **Defer notification service** initialization
5. **Optimize settings pull** with timeout + caching
6. **Consolidate database init** (remove duplicate)
7. **Add Isolate for DB opening** (advanced)

## Expected Results

- **First frame**: <200ms (from current ~767ms)
- **Database init**: <50ms (from ~90 frames skipped)
- **Notification init**: Non-blocking background
- **Initial sync**: <500ms (from 1069ms)
- **Offline-first**: Fully preserved - DB opens first, sync runs in background
- **App weight**: Reduced by deferring heavy services

## Offline-First Guarantees

- Database initializes before any network calls
- App functional immediately with local data
- Sync runs in background, non-blocking
- Network failures don't prevent app usage
- "Continue Offline" button still available as fallback

### To-dos

- [ ] Add migration state caching in app_database.dart to skip redundant PRAGMA checks
- [ ] Remove non-critical service initialization from main() and defer to post-frame
- [ ] Remove duplicate database initialization from AppInitializationService
- [ ] Reduce initial sync page size and add better debouncing
- [ ] Move notification service initialization to background with delay
- [ ] Add caching and reduce timeout in SettingsService.pullFromRemote
- [ ] Defer ConnectivityService initialization to post-frame callback