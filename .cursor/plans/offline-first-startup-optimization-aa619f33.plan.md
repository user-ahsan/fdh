<!-- aa619f33-49b3-48f2-a8e2-84836066a5f4 fec457e5-89bc-4229-bac7-baa418c74adc -->
# Offline-First Startup Optimization

## Objective

Make the app truly offline-first: instant UI with cached data, aggressive network failover, and detailed performance logging.

## Root Causes Identified

1. **Frame drops (111+87)**: Initial UI render blocking before sync even starts
2. **Network blocking startup**: SettingsSync (563ms) + RemoteOrders (556ms) block initialization
3. **Duplicate DB init**: Database.initialize called twice (wasting resources)
4. **Settings always from network**: No cache-first strategy
5. **Long timeouts**: 8s timeouts delay offline detection

## Implementation Plan

### 1. Fix Duplicate Database Initialization

**File**: `lib/main.dart` (AuthWrapper._initializeDatabase)

- Add flag to prevent duplicate initialization
- Add performance log for tracking

### 2. Make Settings Cache-First

**File**: `lib/shared/services/core/settings_service.dart`

- Change `pullFromRemote()` to use cached settings immediately
- Sync from remote in background without blocking
- Add timeout (2s) with fallback to cache
- Add detailed logging: cache hit/miss, network success/failure

### 3. Reduce Network Timeouts for Offline-First

**File**: `lib/shared/services/core/sync_engine.dart`

- Change order fetch timeout: 8s → 2s
- Add retry logic that doesn't block startup
- Log timeout events

**File**: `lib/shared/services/core/settings_service.dart`

- Add 2s timeout to settings fetch
- Log network failures vs timeouts

### 4. Remove Blocking Sync from Initialization

**File**: `lib/main.dart` (_initializeDeferredServices)

- Make AppInitializationService.initialize() fire-and-forget (already delayed 500ms, but still awaiting)
- Don't block on sync completion
- UI shows with cached data immediately

### 5. Add Comprehensive Startup Logging

Add phase markers throughout startup:

- Database open time
- Cache load time
- UI render start/complete
- Network request start/timeout/complete
- Sync phases (local→UI, background sync)

**Files to add logging**:

- `lib/main.dart`: UI render phases
- `lib/shared/services/core/settings_service.dart`: Cache operations
- `lib/shared/services/core/sync_engine.dart`: Network phases
- `lib/shared/services/core/connectivity_service.dart`: Connection detection

### 6. Fix Initial Frame Drops

**File**: `lib/main.dart` (AuthWrapper.initState)

- Move heavy initialization out of initState
- Use addPostFrameCallback for deferred work
- Add performance markers for UI build phases

## Expected Improvements

- Frame drops eliminated (UI renders immediately)
- Startup time: ~600ms → ~50ms (cache-only path)
- Network failures don't block UI
- Detailed logs show exactly where time is spent
- App works instantly offline

## Testing Verification

Run with:

1. Good network: Should show cached data instantly, sync in background
2. Slow network: Should show cached data, timeout after 2s, retry in background
3. Offline: Should show cached data immediately, no blocking
4. Check logs for detailed phase timing

### To-dos

- [ ] Fix duplicate database initialization in AuthWrapper
- [ ] Implement cache-first strategy for SettingsService with 2s timeout
- [ ] Reduce sync_engine network timeouts from 8s to 2s
- [ ] Make AppInitializationService fire-and-forget (non-blocking)
- [ ] Add detailed phase logging throughout startup sequence
- [ ] Move heavy initialization out of initState to eliminate frame drops