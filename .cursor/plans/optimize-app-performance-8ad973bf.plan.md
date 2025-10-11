<!-- 8ad973bf-93da-4103-9c39-b27ffe35427d 603d88a4-c0e7-4446-94fc-872ec0cce35f -->
# Optimize App Performance and Loading Time

## Performance Issues Identified

Current metrics:

- **App startup: 1681ms** (target: <1000ms)
- **Frame drops: 35 + 110 + 46 frames** skipped
- **Connectivity check: 898ms** blocking sync
- **Remote sync: 1015ms for 0 orders** inefficient
- **Redundant background syncs** at startup

## Implementation Strategy

### 1. Optimize Connectivity Service (connectivity_service.dart)

**Issue:** Connectivity checks blocking operations (898ms) with insufficient caching

**Changes:**

- Increase reachability cache from 10s to 30s (lines 288-294)
- Reduce HTTP timeout from 500ms to 300ms (line 304)
- Reduce auth fallback timeout from 1s to 500ms (line 354)
- Add fast-path for cached connectivity status
- Make all reachability checks fully async with no blocking
```dart
// Lines 288-294: Update cache duration
if (_cachedReachability != null &&
    _lastReachabilityCheck != null &&
    now.difference(_lastReachabilityCheck!) <
        const Duration(seconds: 30)) {  // Changed from 10 to 30
  return _cachedReachability!;
}

// Line 304: Reduce timeout
.timeout(const Duration(milliseconds: 300))  // Changed from 500

// Line 354: Reduce fallback timeout
const Duration(milliseconds: 500)  // Changed from 1 second
```


### 2. Defer Background Sync Initialization (main.dart)

**Issue:** Background sync starting too early, causing frame drops and slow startup

**Changes:**

- Move background sync initialization from 5s to after UI stabilizes (lines 324-329)
- Change data sync deferral from 5s to 5s (already correct)
- Add check to ensure first frame is rendered before any background operations
```dart
// Lines 324-329: Update deferral timing
Future.delayed(const Duration(seconds: 5), () {  // Wait for UI to fully stabilize
  if (mounted) {
    _initializeBackgroundServices();
  }
});
```


### 3. Optimize Background Sync Service (background_sync_service.dart)

**Issue:** Multiple redundant syncs firing at startup, WorkManager tasks not properly debounced

**Changes:**

- Increase initialization cache from 5 minutes to 10 minutes (lines 27-34)
- Increase sync debounce from 5s to 15s (lines 282)
- Add startup flag to prevent sync during initial app launch
- Delay WorkManager's `initialDelay` from 2 minutes to 5 minutes (line 78)
```dart
// Lines 27-34: Increase initialization cache
if (elapsed.inMinutes < 10) {  // Changed from 5 to 10

// Line 78: Increase initial delay
initialDelay: const Duration(minutes: 5),  // Changed from 2

// Line 282: Increase debounce
if (_lastSyncAttempt != null &&
    now.difference(_lastSyncAttempt!) < const Duration(seconds: 15)) {  // Changed from 5
```


### 4. Optimize Sync Operations (order_service.dart)

**Issue:** Sync operations happening too frequently at startup, blocking UI

**Changes:**

- Make sync operations fully fire-and-forget with longer timeout (line 164)
- Reduce sync timeout from 10s to 5s for faster failure (line 164)
- Add startup delay before any sync operations
```dart
// Line 164: Adjust timeout
Future.microtask(
  () => _syncService.syncPendingOrdersWithResult(),
).timeout(const Duration(seconds: 5)).catchError((e) {  // Changed from 10
```


### 5. Optimize Main Initialization Sequence (main.dart)

**Issue:** Services initializing sequentially, causing cumulative delays

**Changes:**

- Ensure all critical services run in true parallel (lines 248-310)
- Add explicit frame scheduling to avoid blocking (lines 178-183)
- Increase splash timer from 300ms to 500ms to ensure smooth first render (line 188)
```dart
// Line 188: Increase splash delay for smoother render
Future.delayed(const Duration(milliseconds: 500), () {  // Changed from 300

// Lines 248-310: Already parallel, ensure no blocking calls
```


### 6. Add Startup Performance Guard

**New functionality:** Prevent any background operations during critical startup phase

Add to `background_sync_service.dart`:

- Static flag `_isStartupPhase` (initially true)
- Method to mark startup complete (called after 5 seconds)
- Check flag before any sync operations
```dart
static bool _isStartupPhase = true;
static DateTime? _startupCompleteTime;

static void markStartupComplete() {
  _isStartupPhase = false;
  _startupCompleteTime = DateTime.now();
}

// In performBackgroundSync, add check:
if (_isStartupPhase) {
  print('[BackgroundSyncService] Startup phase, skipping sync');
  return;
}
```


## Expected Performance Improvements

- **Startup time:** 1681ms → ~800-900ms (save ~700-800ms)
- **Frame drops:** Eliminate 90%+ of frame skipping
- **Connectivity checks:** 898ms → ~50-200ms (cached responses)
- **Initial sync:** Deferred 5s, won't block startup
- **Background sync:** Properly debounced, no redundant calls

## Testing Checklist

- [ ] App launches in under 1000ms
- [ ] No frame drops during first 5 seconds
- [ ] Background sync fires after 5s, not immediately
- [ ] Connectivity checks use cache effectively
- [ ] Sync operations don't block UI
- [ ] WorkManager tasks don't fire redundantly