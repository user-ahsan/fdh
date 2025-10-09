<!-- e22e3054-385f-46be-a5d4-79d46899cad2 f994f81e-893b-4439-a1c6-efed00fdc55e -->
# App Loading Time Optimization Plan

## Overview

Transform app startup from ~1400ms to <500ms perceived load time by showing instant splash screen with slide-up animation, displaying skeleton loaders immediately, and completely deferring all sync operations until after UI is rendered.

## Implementation Steps

### 1. Add Animated Splash Screen (500ms)

**File: `lib/shared/widgets/splash_screen.dart`**

Add slide-up animation wrapper:

- Wrap entire body in `AnimatedSlide` with 500ms duration
- Start from `offset: Offset(0, 0.3)` to `Offset(0, 0)` 
- Add fade animation simultaneously using `AnimatedOpacity`
- Auto-dismiss after 500ms using `Timer` in stateful wrapper
- Keep existing gradient background and logo display logic

### 2. Refactor Main Initialization Flow

**File: `lib/main.dart`**

Modify `AuthWrapper._initializeDeferredServices()`:

- Move `AppInitializationService().initialize()` call from line 233 into `_initializeDeferredServices()`
- Call it with `Future.delayed(Duration(milliseconds: 100))` to defer after first frame
- This ensures sync operations (currently 757ms) happen after UI is visible

Update database initialization at line 146-157:

- Keep synchronous but ensure non-blocking
- Database init should remain fast (~50ms)

### 3. Optimize App Initialization Service

**File: `lib/shared/services/core/app_initialization_service.dart`**

Remove all `Future.delayed` wrappers (lines 31, 44):

- Settings sync should execute immediately when called (already deferred by main.dart)
- Full sync should execute immediately when called (already deferred by main.dart)
- Let the caller control timing, not the service itself

### 4. Enhance Skeleton Loaders (Already Exist)

**File: `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart`**

Verify skeleton loaders are shown for both tabs:

- Active Orders tab: line 633 already has `SkeletonListView(itemCount: 5)`
- Completed Orders tab: should also have skeleton loader in loading state
- Ensure both use existing `SkeletonListView` widget from `lib/shared/widgets/skeleton_loader_widget.dart`

### 5. Add Splash Screen Auto-Dismiss

**File: Create wrapper for splash with auto-dismiss**

Modify `SplashScreen` from `StatelessWidget` to `StatefulWidget`:

- Add optional `onComplete` callback parameter
- Start 500ms timer in `initState()`
- Trigger slide-up + fade-out animation
- Call `onComplete` when animation finishes
- Keep gradient background throughout

### 6. Integration in AuthWrapper

**File: `lib/main.dart`**

Update AuthWrapper build method (line 245-246):

- Replace `SplashScreen(message: 'Initializing database...')` with animated version
- Auto-transition to next screen after 500ms
- Show skeleton loaders immediately in `TabbedHomeScreen` while data loads

## Expected Performance Impact

**Before:**

- Splash → Auth check → DB init → Sync (757ms) → UI = ~1400ms

**After:**

- Animated splash (500ms) → UI with skeletons → Background sync = ~500ms perceived

**Key Improvements:**

- Instant visual feedback (animated splash)
- UI visible at 500ms with skeleton loaders
- Sync happens invisibly in background
- No user-perceived blocking operations

### To-dos

- [ ] Convert SplashScreen to StatefulWidget with slide-up + fade animation (500ms duration)
- [ ] Move AppInitializationService call to deferred services with 100ms delay
- [ ] Remove Future.delayed wrappers from AppInitializationService.initialize()
- [ ] Verify both Active and Completed tabs show SkeletonListView during loading
- [ ] Test complete initialization flow to ensure smooth transitions