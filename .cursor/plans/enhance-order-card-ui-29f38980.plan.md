<!-- 29f38980-03da-4356-aae7-e7f8455b5f03 f2ecc3ce-fac8-4599-9541-82d59856b70a -->
# Enhance Order Card UI/UX

## Overview

Redesign the order card shown in the home screen to be more functional and user-friendly with garment pills, print buttons, and improved payment information display.

## Files to Modify/Delete

### 1. Delete Unused Home Screen

**File:** `lib/features/orders/presentation/screens/orders/home_screen.dart`

- This file is not used anywhere (main.dart uses `TabbedHomeScreen`)
- Safe to delete to simplify codebase

### 2. Enhance Order Card Widget

**File:** `lib/features/orders/presentation/widgets/order_card_widget.dart`

Currently shows (lines 82-237):

- Customer name, order number, phone, delivery date
- Payment status chip on right side
- Sync status icon

**New design will include:**

**Layout structure:**

```
┌─────────────────────────────────────────────┐
│ [Status Bar] Customer Name    [Urgent/Overdue]│
│                                              │
│ LEFT SIDE:           RIGHT SIDE:             │
│ Total: ₹5000        📱 Phone                 │
│ Paid: ₹2000         🧾 Order #123            │
│ Remaining: ₹3000    📅 Delivery Date         │
│                     ☁️ Sync Status           │
│                                              │
│ Garment Pills:                               │
│ [Sherwani x2] [Long Coat x1] [Kurta x3]     │
│                                              │
│ [Print Receipt] [Print Job Sheet]            │
└─────────────────────────────────────────────┘
```

**Changes needed:**

1. Move payment info (Total/Paid/Remaining) to LEFT side, vertically stacked
2. Add garment pills section showing garment type + quantity
3. Add two action buttons at bottom: "Print Receipt" and "Print Job Sheet"
4. Keep right side for: phone, order number, delivery date, sync status
5. Maintain simple, functional design with proper spacing

**Implementation details:**

- Create `_buildPaymentInfo()` widget for left-side vertical payment display
- Create `_buildOrderInfo()` widget for right-side info (phone, order #, delivery, sync)
- Create `_buildGarmentPills()` widget that:
  - Fetches garments using `garmentCountProvider` and garments data
  - Displays pills with garment type + quantity (e.g., "Sherwani x2")
  - Uses `Wrap` widget for automatic wrapping
  - Pills styled with rounded corners, subtle background
- Create `_buildPrintActions()` widget with two buttons:
  - "Print Receipt" button → navigates to print preview with customer_receipt type
  - "Print Job Sheet" button → navigates to print preview with tailor_sheet type
- Update main card layout to use Row with two columns (payment info left, order info right)

### 3. Update Tabbed Home Screen Card

**File:** `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart`

The `_OrderListCard` widget (lines 894-1152) duplicates order card logic. We have two options:

**Option A (Recommended):** Use the enhanced `OrderCardWidget` for consistency

- Replace `_OrderListCard` with `OrderCardWidget` 
- Remove duplicate code
- Ensure both screens show identical card design

**Option B:** Keep separate but sync design

- Update `_OrderListCard` to match new `OrderCardWidget` design
- Maintain two implementations if there's a specific reason

**Choose Option A for simplicity and maintainability.**

### 4. Add Garment Data Provider

**File:** `lib/shared/providers/providers.dart`

Add new provider to fetch garments with details (not just count):

```dart
final garmentsForOrderProvider = FutureProvider.family<List<app_db.Garment>, String>((ref, orderId) async {
  final ordersDao = ref.read(ordersDaoProvider);
  return await ordersDao.getGarmentsForOrder(orderId);
});
```

This will provide garment type and quantity for pills display.

## Key UX Principles

1. **Simple & Functional:** Clear information hierarchy, no clutter
2. **Quick Actions:** Print buttons directly accessible from card
3. **Visual Grouping:** Payment info grouped on left, order details on right
4. **Scannable:** Garment pills provide quick overview of order contents
5. **Consistent:** Same card design used throughout the app

## Production-Ready Requirements

- Proper error handling for missing data
- Loading states for async garment data
- Accessibility: proper tap targets (min 48px)
- Responsive layout that works on different screen sizes
- Use existing `UIConstants` for spacing, colors, typography
- Maintain existing color scheme (no purple)
- Keep animations minimal/none per user preference

### To-dos

- [ ] Delete unused home_screen.dart file
- [ ] Add garmentsForOrderProvider to providers.dart
- [ ] Redesign OrderCardWidget with new layout: payment left, order info right, garment pills, print buttons
- [ ] Replace _OrderListCard in tabbed_home_screen.dart with OrderCardWidget for consistency
- [ ] Verify card displays correctly with all new elements