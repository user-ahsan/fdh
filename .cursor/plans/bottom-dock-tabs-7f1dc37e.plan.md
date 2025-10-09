<!-- 7f1dc37e-534e-4604-9df0-fb02cdf0accf a26c1e76-698f-47d2-a2ba-e18f6222a8d4 -->
# Bottom Dock Tab Conversion Plan

## Overview

Replace the current AppBar `TabBar` with a modern floating bottom dock that features:

- iOS-style floating container (elevated, rounded, with margin from edges)
- Animated overline pill indicator that slides between tabs
- Centered layout with icon + label for Active/Completed tabs
- Full theme integration (light/dark mode responsive)
- Retain all existing functionality (tab switching, search, sync, etc.)

## Implementation Strategy

### 1. Create Custom Bottom Dock Widget

**File**: `lib/features/orders/presentation/widgets/bottom_dock_widget.dart` (new)

Create a reusable `BottomDockWidget` that:

- Accepts tab items with icon, label, and callback
- Renders a floating container with elevation and rounded corners
- Implements animated pill indicator above active tab using `AnimatedPositioned` or `AnimatedContainer`
- Uses theme colors: `primaryContainer` for pill, `primary` for active text/icon, `onSurfaceVariant` for inactive
- Positions using `Align` with bottom padding (16-24dp from bottom, 16dp from sides)
- Pill dimensions: slightly wider than tab width, 3-4dp height, fully rounded

### 2. Update TabbedHomeScreen

**File**: `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart`

Changes:

- Remove `TabBar` from AppBar's `bottom` property (lines 125-137)
- Keep `DefaultTabController` wrapper for compatibility
- Add `Stack` wrapper around `Scaffold` body to overlay the dock
- Position `BottomDockWidget` above FAB using `Positioned` or in a `Stack`
- Wire up dock taps to `DefaultTabController.of(context).animateTo(index)`
- Ensure dock tabs reflect current `selectedTabIndex` state
- Adjust FAB positioning if needed (move slightly higher to avoid dock overlap)

### 3. Style & Theme Integration

Use existing constants from `ui_constants.dart`:

- Border radius: `UIConstants.radiusXl` (20dp) for dock container
- Elevation: `UIConstants.elevationMd` (3-4dp) for floating effect
- Spacing: `UIConstants.spacingMd` (12dp) internal padding
- Colors: 
  - Pill background: `Theme.colorScheme.primaryContainer` with 0.8-1.0 opacity
  - Active icon/text: `Theme.colorScheme.primary`
  - Inactive icon/text: `Theme.colorScheme.onSurfaceVariant` with 0.6 opacity
  - Dock background: `Theme.colorScheme.surface` with elevation shadow
- Animation: `UIConstants.duration` (200ms) for pill slide

### 4. Accessibility & Interactions

- Wrap each tab in `InkWell` or `GestureDetector` with proper tap feedback
- Add semantic labels for screen readers
- Ensure minimum touch target size (48x48dp per Material guidelines)
- Ripple effect on tap using `InkWell` with `borderRadius`

### 5. Responsive Layout

- Center dock horizontally
- Max width constraint (e.g., 400dp) for large screens
- Scale appropriately for tablet/desktop views
- Maintain 16dp margin from screen edges

## Files to Modify

1. `lib/features/orders/presentation/widgets/bottom_dock_widget.dart` (create new)
2. `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart` (remove TabBar, add dock)

## Key Implementation Details

**Dock Structure**:

```
Stack(
  children: [
    TabBarView(...), // existing content
    Positioned(
      bottom: 16,
      left: 16,
      right: 16,
      child: BottomDockWidget(
        selectedIndex: selectedTabIndex.value,
        onTabSelected: (index) {
          selectedTabIndex.value = index;
          DefaultTabController.of(context).animateTo(index);
        },
        tabs: [
          DockTab(icon: Icons.assignment, label: 'Active'),
          DockTab(icon: Icons.check_circle, label: 'Completed'),
        ],
      ),
    ),
  ],
)
```

**Pill Animation**:

- Use `AnimatedPositioned` or `AnimatedAlign` with curve `Curves.easeInOut`
- Calculate pill X position based on selected index and tab width
- Pill width: ~60-70% of tab width, centered above tab

## Testing Considerations

- Verify tab switching works correctly
- Ensure FAB doesn't overlap dock
- Test both light and dark themes
- Check animations are smooth (no jank)
- Verify pull-to-refresh still works
- Test on different screen sizes

### To-dos

- [ ] Create BottomDockWidget with animated pill indicator and theme integration
- [ ] Remove AppBar TabBar and integrate BottomDockWidget in TabbedHomeScreen
- [ ] Adjust FloatingActionButton position to prevent dock overlap