<!-- c1e7d33b-e126-4cc1-8e62-106f207075e4 42c20ff1-d433-44e3-9cd3-37724de6960b -->
# Order Measurements Persistence & UI Enhancement Plan

## Overview

Fix critical measurement persistence issues, implement abbreviated delivery date pills, redesign Order Detail screen to match Create Order screen layout, and ensure proper balance display across all order screens.

## Key Changes

### 1. Order-Level Measurements Persistence & Robustness

**Files**: `lib/features/orders/data/db/orders_dao.dart`, `lib/shared/services/orders/order_service.dart`

- Add corruption prevention for measurements JSON encoding/decoding
- Implement try-catch with fallback empty map for decode operations  
- Add validation before JSON encoding (check for valid map structure)
- Ensure measurements properly persist during create and update operations
- Cloud sync already handles measurements via existing sync service

### 2. Delivery Date Pills - Abbreviated Design

**File**: `lib/shared/widgets/delivery_date_selector.dart`

Current pills: "Tomorrow", "1 Week", "2 Weeks", etc.
New abbreviated design for ALL pills:

- "1D" → expands to "1 Day" on selection
- "2D" → "2 Day"  
- "3D" → "3 Day"
- "1W" → "1 Week"
- "2W" → "2 Weeks"
- "3W" → "3 Weeks"
- "1M" → "1 Month"
- "1.5M" → "1.5 Months"
- "2M" → "2 Months"

Implementation:

- Modify `_PillOption` class to include both abbreviated and full labels
- Update pill rendering to show abbreviated form by default
- Expand to full label when selected using stateful logic
- Apply to all quick selection options

### 3. Order Detail Screen Redesign

**File**: `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`

Match Create Order Screen design exactly:

- Replace current layout with Create Order screen's card-based design
- Add DeliveryDateSelector widget (read-only mode)
- Include OrderReminderWidget section
- Add payment info section with balance bar (using PaymentInfoSection widget in read-only mode)
- Show order-level measurements using OrderMeasurementsEditor (read-only display)
- Keep same heading style and structure
- Display measurement values as text (not editable input fields)
- Maintain two-column layout (Shirt | Pant/Trouser)
- Preserve measurement field order and grouping

### 4. Balance Display Fix

**Files**: `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`, `lib/features/orders/presentation/screens/orders/job_sheet_edit_screen.dart`

Current issue: Balance calculation not showing actual remaining amount

Fixes:

- In Order Detail: Add PaymentInfoSection with proper total, paid, and balance display with progress bar
- In Job Sheet Edit: Add payment summary card showing total, advance, and balance with visual indicator
- Ensure `order.remaining` field is used (already calculated as `total - paid`)
- Add balance progress bar visualization matching Create Order design

### 5. Error Handling & Debugging

- Add comprehensive logging for measurement rendering
- Wrap measurement decode operations in try-catch
- Add null checks for all order fields
- Log rendering errors with DetailedLogger
- Add fallback UI for corrupted data

## Implementation Order

1. Fix measurements persistence with corruption prevention
2. Update delivery date pills with abbreviated labels
3. Redesign Order Detail screen layout
4. Add balance display to Job Sheet Edit screen  
5. Add error handling and logging throughout

### To-dos

- [ ] Add corruption prevention and robust error handling for order-level measurements persistence
- [ ] Implement abbreviated delivery date pills (1D, 2D, 1W, etc.) with expand-on-select behavior
- [ ] Redesign Order Detail screen to match Create Order screen design with all sections
- [ ] Add proper balance display with progress bar to Order Detail and Job Sheet Edit screens
- [ ] Add comprehensive error handling and debugging logs for measurements rendering