<!-- 1c338f51-0070-4aff-b80f-f5f7f2ef05b4 1b2f4bb9-57d7-4250-8065-1b756b010bdf -->
# Offline-First Fast Initialization Plan

## Critical Issue Fix

**Fix hooks error in TabbedHomeScreen (line 43-51)**: The `useEffect` at line 43 calls `DefaultTabController.of(context)` which accesses inherited widgets during `initHook` phase, causing Flutter assertion failure. Move tab controller listener setup to a later lifecycle phase or use a post-frame callback.

## Architecture Changes

### 1. Fast Splash Screen with Logo

**Modify `lib/shared/widgets/splash_screen.dart`**:

- Display app icon/logo from `SettingsService.businessLogo` or default "DH" badge
- Show for maximum 500ms during initial auth check only
- Remove heavy operations from splash display

### 2. Offline-First Auth Wrapper

**Refactor `lib/main.dart` AuthWrapper**:

- Initialize local database immediately (before auth check)
- Check auth in background without blocking UI
- If not authenticated within 500ms, show "Continue Offline" button
- If user continues offline, navigate to TabbedHomeScreen with local data only
- If authenticated, proceed normally but defer sync to post-frame
- Auto-login silently when network becomes available

### 3. Background Sync Strategy

**Update `lib/shared/services/core/app_initialization_service.dart`**:

- Move all sync operations to post-frame callbacks
- Database initialization should be synchronous and fast
- Sync should be optional and triggered only when authenticated + connected
- Remove blocking operations from initialize() method

### 4. Skeleton Loaders for Authenticated Users

**Create `lib/shared/widgets/skeleton_loader_widget.dart`**:

- Create reusable skeleton components (card, list item, text line)
- Display skeletons while data is loading from streams
- Use subtle shimmer animation (gray gradients, no purple)

**Modify `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart`**:

- Show skeleton loaders when `activeOrdersAsync.isLoading`
- Display full UI shell (tabs, app bar, drawer) immediately
- Replace list content with skeleton cards until data arrives
- Preserve all existing functionality (search, filters, sorting)

### 5. Fast Database Initialization

**Ensure `lib/features/orders/data/db/app_database.dart`** has:

- Lazy initialization pattern
- No sync operations in constructor
- Fast schema setup (<100ms)

### 6. Connectivity-Based Auto-Sync

**Update `lib/shared/services/core/connectivity_service.dart`** integration:

- Listen to connectivity changes
- When online + has cached credentials, attempt auto-login
- Trigger background sync automatically when authenticated + connected
- Show sync status in UI (non-blocking)

## Key Files to Modify

1. `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart` - Fix hooks error, add skeleton loaders
2. `lib/main.dart` - Refactor AuthWrapper for offline-first with "Continue Offline" button
3. `lib/shared/widgets/splash_screen.dart` - Fast logo splash (500ms max)
4. `lib/shared/services/core/app_initialization_service.dart` - Defer all sync to post-frame
5. `lib/shared/widgets/skeleton_loader_widget.dart` - New file for skeleton components
6. `lib/shared/providers/providers.dart` - Ensure providers work offline

## Offline Operation Guarantee

All operations must work offline:

- Order creation, updates, deletion
- Customer receipt printing
- Job sheet printing
- Garment management
- Search and filters
- All UI navigation

Data syncs opportunistically when:

- User is authenticated
- Network is available
- Background sync timer triggers

### To-dos

- [ ] Fix TabbedHomeScreen hooks error - move DefaultTabController.of() access out of useEffect initHook phase
- [ ] Create skeleton_loader_widget.dart with reusable skeleton components (card, list, text line)
- [ ] Modify splash_screen.dart for fast 500ms display with app logo
- [ ] Refactor AuthWrapper in main.dart for offline-first with Continue Offline button, immediate DB init, background auth check
- [ ] Update app_initialization_service.dart to defer all sync operations to post-frame callbacks
- [ ] Integrate skeleton loaders into TabbedHomeScreen for loading states
- [ ] Ensure all operations (create, update, print) work without authentication or network