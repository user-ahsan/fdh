<!-- 4355b383-5a2a-49ce-bf74-9a71d190a313 912baea0-02ee-4739-ac27-f1f044d71f25 -->
# Production-Level Search Bar and Instagram-Style Bottom Dock

## Overview

Transform the search experience and bottom navigation into a polished, production-ready interface with a prominent search bar and an Instagram-style dock with a centered plus button.

## Changes

### 1. Search Bar Enhancement (`tabbed_home_screen.dart`)

**Remove search from AppBar title** (lines 101-124)

- Remove the TextField from AppBar title
- Keep only the sync status indicator in AppBar actions

**Add prominent search bar below AppBar**

- Create `_buildSearchBar()` widget method
- Position below AppBar, above TabBarView
- Use elevated Material design with:
  - Rounded corners (UIConstants.radiusMd)
  - Subtle shadow for depth
  - Search icon prefix, clear icon suffix
  - Placeholder: "Search by customer name or order number"
  - White/surface background with border
  - Smooth focus animations

**Update body layout** (lines 171-263)

- Wrap TabBarView in Column
- Add search bar as first child
- TabBarView as expanded second child
- Maintain existing dock positioning

### 2. Bottom Dock Restructure (`bottom_dock_widget.dart`)

**Update BottomDockWidget to support 3 items**

- Modify to handle center action button
- Add `onCenterAction` callback parameter
- Add `centerIcon` and `centerLabel` parameters

**Create new layout logic**

- Left: Active tab with `Icons.assignment` icon
- Center: Plus button with `Icons.add` icon, label "New Order"
- Right: Completed tab with `Icons.check_circle` icon
- Style center button distinctly (slightly larger, primary color)

**Visual enhancements**

- Adjust tab width calculation for 3 items
- Update animated pill indicator to skip center button
- Make center button stand out with elevated circular design
- Maintain consistent spacing and alignment

### 3. Integration Updates (`tabbed_home_screen.dart`)

**Remove FloatingActionButton** (lines 264-276)

- Delete the entire floatingActionButton property

**Update _DockTabSelector** (lines 900-948)

- Pass `onCenterAction` callback to BottomDockWidget
- Navigate to CreateOrderScreen when center button tapped
- Update tabs list to include center action:
  ```dart
  DockTab(icon: Icons.assignment, label: 'Active'),
  DockTab(icon: Icons.add, label: 'New Order', isCenter: true),
  DockTab(icon: Icons.check_circle, label: 'Completed'),
  ```


**Update DockTab model** (`bottom_dock_widget.dart`)

- Add optional `isCenter` boolean field to DockTab class
- Use this to differentiate center action button styling

### 4. Polish and Refinement

**Search bar functionality**

- Preserve existing debounced search logic
- Maintain search results counter display
- Keep clear button interaction
- Add subtle focus/blur animations

**Dock styling**

- Ensure proper touch targets (48dp minimum)
- Add haptic feedback on tab change
- Smooth animations for all interactions
- Proper color contrast for accessibility

## Key Files Modified

- `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart`
- `lib/features/orders/presentation/widgets/bottom_dock_widget.dart`

## Design Principles

- Follow existing UIConstants design system
- Maintain Material 3 design language
- Ensure accessibility standards
- Keep interactions smooth and responsive
- No purple colors (per project rules)

### To-dos

- [ ] Create production-level search bar component below AppBar with elevated Material design
- [ ] Restructure bottom dock to support 3 items (Active | + | Completed) with center action button
- [ ] Remove floating action button and integrate create order action into dock
- [ ] Polish animations, spacing, and visual hierarchy for production quality