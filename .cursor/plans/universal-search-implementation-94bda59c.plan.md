<!-- 94bda59c-f194-457b-a3be-88b1fe6f4c58 24736487-eed9-419e-916d-b51bdc6b5935 -->
# Universal Search Implementation

## Overview

Transform the search bar to search across both active and completed orders simultaneously. When a user clicks a search result, automatically navigate to the correct tab (active/completed) and open the order detail screen.

## Implementation Steps

### 1. Modify Search Logic in `tabbed_home_screen.dart`

**Current Issue:**

- Lines 582-587: Active tab searches only active orders (`statusFilter: 'active'`)
- Lines 779-784: Completed tab searches only completed orders (`statusFilter: 'completed'`)

**Solution:**

- When search query is not empty, remove the `statusFilter` parameter to search ALL orders
- When search query is empty, keep the current tab-specific filtering
- Update both `_ActiveOrdersTab._buildOrdersList` (line 582) and `_CompletedOrdersTab._buildOrdersList` (line 779)

### 2. Add Smart Navigation to Order Cards

**Update `OrderCardWidget`:**

- Check the order's status when tapped
- If the order status doesn't match current tab, switch tabs first
- Then navigate to order detail screen
- Need to pass `TabController` context to enable tab switching

**Specific Changes:**

- Modify `OrderCardWidget` to accept a callback or navigation handler
- In `_buildOrdersListBody` (lines 689-702 for active, similar for completed), wrap the `OrderCardWidget` with smart navigation logic
- Use `DefaultTabController.of(context)` to programmatically switch tabs before navigating to detail screen

### 3. Visual Indicator for Cross-Tab Results

**Enhancement:**

- Add a subtle badge or indicator on order cards that belong to the "other" tab
- For example, show a "Completed" badge on completed orders when viewing the active tab during search
- This helps users understand why they see mixed results

## Files to Modify

- `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart`
- Modify `_ActiveOrdersTab._buildOrdersList` search filtering logic
- Modify `_CompletedOrdersTab._buildOrdersList` search filtering logic  
- Update `_buildOrdersListBody` in both tab classes to add smart navigation
- Optionally add status badge for cross-tab results

## Technical Details

- Search will call `_filterOrders()` with `statusFilter: null` when search query is active
- Navigation will use `DefaultTabController.of(context).animateTo(index)` before pushing detail screen
- Tab index: 0 = active, 1 = completed (determined by order.status != 'completed')

### To-dos

- [ ] Modify _ActiveOrdersTab to search all orders when search query is not empty
- [ ] Modify _CompletedOrdersTab to search all orders when search query is not empty
- [ ] Implement smart tab switching in order card tap handler before navigating to detail screen
- [ ] Add status badge to order cards showing which tab they belong to during search