<!-- 1c7e48a2-a5f6-46ea-9adc-9674e3743602 c151b5af-ab09-4c3c-a9a2-4e19d7a37c3f -->
# Critical Performance & Focus Management Fix

## Bugs Identified from Logs

### 1. **Auto-Focus Bug** (CRITICAL)

- Search TextField auto-requests focus on navigation back: `onRequestShow at ORIGIN_CLIENT reason SHOW_SOFT_INPUT fromUser false` immediately after `pop`
- No focus prevention mechanism when returning from other screens

### 2. **Excessive Rebuilds** (CRITICAL - 8-12+ rebuilds per event)

- Logs show: `[UI.Orders] Orders data received` repeating 8-12+ times per keyboard event
- `OrderCardWidget built` repeating excessively
- Root cause: `MediaQuery.of(context).viewInsets.bottom` at line 283 triggers rebuild on EVERY keyboard animation frame
- Missing const constructors and RepaintBoundary optimization

### 3. **Dock Movement Bug** (CRITICAL)

- `AnimatedPositioned` with `bottom: MediaQuery.of(context).viewInsets.bottom` (line 283) causes dock to animate with keyboard
- Should remain fixed at bottom

### 4. **Frame Skips** (HIGH PRIORITY)

- `Skipped 42 frames!` and `Skipped 30 frames!` in logs
- Tab switching rebuilds entire widget tree
- No const constructors on critical widgets

## Implementation Plan

### File: `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart`

**Fix 1: Prevent Auto-Focus on Navigation Return**

- Add `FocusNode` management for search TextField
- Implement `RouteObserver` or `WidgetsBindingObserver` to detect route changes
- Set `autofocus: false` and `enableInteractiveSelection: true`
- Use `useEffect` to unfocus search when widget becomes visible after pop

**Fix 2: Stop Dock from Moving with Keyboard**

- Line 283: Change `bottom: MediaQuery.of(context).viewInsets.bottom` to `bottom: 0`
- Remove AnimatedPositioned or keep animation but fix bottom position
- Dock should remain fixed at screen bottom regardless of keyboard state

**Fix 3: Eliminate Excessive Rebuilds**

- Extract `MediaQuery.of(context).viewInsets.bottom` lookup to a single location using `MediaQuery.viewInsetsOf(context)` 
- Wrap search bar in `RepaintBoundary` with proper key
- Wrap TabBarView in `RepaintBoundary` with `AutomaticKeepAliveClientMixin`
- Add `const` constructors where possible
- Extract `_buildSearchBar` to separate StatelessWidget with const constructor
- Use `SelectiveMediaQuery` or cache `viewInsets` to prevent propagation

**Fix 4: Optimize OrderCardWidget Rebuilds**

- Add `const` constructor to OrderCardWidget where possible
- Wrap each card in `RepaintBoundary` with stable key
- Use `ListView.builder` optimization with `addAutomaticKeepAlives: false, addRepaintBoundaries: true`

**Fix 5: Tab Switching Optimization**

- Implement `AutomaticKeepAliveClientMixin` for tab views to prevent full rebuild on tab change
- Add `wantKeepAlive: true` for each tab
- Cache filtered/sorted order lists to prevent recomputation

**Fix 6: Search Bar Widget Extraction**

```dart
class _SearchBarWidget extends StatelessWidget {
  final TextEditingController controller;
  final ValueNotifier<String> searchQuery;
  final FocusNode focusNode;
  
  const _SearchBarWidget({
    required this.controller,
    required this.searchQuery,
    required this.focusNode,
  });
  
  @override
  Widget build(BuildContext context) {
    // Move search bar build logic here with const decorations
  }
}
```

**Fix 7: Reduce Stream Emission Frequency**

- Current 100ms debounce still allows rapid-fire updates
- Implement `distinct()` operator to only emit when data actually changes
- Add `throttle` instead of `debounce` to limit emission rate during keyboard events

### File: `lib/features/orders/presentation/widgets/order_card_widget.dart`

**Optimization 1: Add Const Constructor**

- Make all decoration objects `const`
- Extract static style definitions
- Reduce logs in build method (currently logs on every build)

**Optimization 2: Memoize Calculations**

- Move date calculations outside build method
- Cache formatted strings

### File: `lib/shared/providers/providers.dart`

**Stream Optimization**

- Lines 253-256, 278-281: Replace `Future.delayed` debounce with `distinct()` + `throttleTime()`
- Add stream transformation: `.distinct((prev, next) => _listsEqual(prev, next)).throttleTime(Duration(milliseconds: 150))`
- Only emit when actual data changes, not on every database trigger

## Changes Summary

1. **Add FocusNode management** for search with route-aware focus prevention
2. **Fix dock position** from `bottom: MediaQuery...viewInsets.bottom` to `bottom: 0`
3. **Extract MediaQuery lookup** to prevent keyboard animation frame rebuilds
4. **Add RepaintBoundary** on search bar, TabBarView, and OrderCardWidget
5. **Add const constructors** throughout widget tree
6. **Implement AutomaticKeepAliveClientMixin** for tab views
7. **Optimize order streams** with distinct() and throttle operators
8. **Extract _SearchBarWidget** as separate StatelessWidget
9. **Reduce logging** in build methods (only in debug mode checks)
10. **Cache computed values** like filtered/sorted orders

## Expected Results

- **No auto-focus** when returning from any screen
- **Dock stays fixed** at bottom during keyboard open/close
- **Rebuild count** reduced from 8-12+ to 1-2 per keyboard event
- **Zero frame skips** during normal operation
- **Smooth tab switching** with cached views
- **CPU usage** reduced significantly

### To-dos

- [ ] Add FocusNode management and route-aware focus prevention to search TextField
- [ ] Change dock bottom position from viewInsets.bottom to fixed 0
- [ ] Extract MediaQuery viewInsets lookup to prevent keyboard frame rebuilds
- [ ] Add RepaintBoundary on search bar, TabBarView, and list items
- [ ] Add const constructors to all widgets and static decorations
- [ ] Implement AutomaticKeepAliveClientMixin for tab views to prevent rebuild on switch
- [ ] Add distinct() and throttle operators to order streams in providers.dart
- [ ] Extract search bar to separate StatelessWidget with const constructor
- [ ] Optimize OrderCardWidget with const, RepaintBoundary, and reduce logging
- [ ] Cache filtered/sorted order lists to prevent recomputation on rebuilds