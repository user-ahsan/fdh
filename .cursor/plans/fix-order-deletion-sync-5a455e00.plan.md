<!-- 5a455e00-edb6-4a89-a591-3640e5a05f4e 88bad315-6730-429c-8be9-2a058feb1705 -->
# Fix Order Deletion Sync Issues

## Problem Analysis

### Issue 1: Deleted Orders Re-appearing

When an order is deleted on Device A and synced to cloud, then Device B (which has the order locally) syncs, it pushes the local copy back to cloud, effectively un-deleting it. This happens because:

1. In `lib/shared/services/core/sync_engine.dart` (line 236-240), `getAllOrders()` is called which **excludes deleted orders** (line 523 filters `deleted.equals(false)`)
2. Local deleted orders are never pushed to inform the cloud of the deletion
3. The sync logic in `_syncOrdersAndGarments()` (lines 346-540) only pushes non-deleted orders
4. When syncing, Device B treats its local copy as the source of truth and re-uploads it

**Root Cause**: The sync engine uses `getAllOrders()` which filters out deleted orders, so deleted orders with `syncStatus != 'synced'` never get pushed to mark them as deleted on the server.

### Issue 2: Delete All Data Affecting Garments

In `lib/features/orders/presentation/screens/tools/tools_screen.dart` (lines 105-117), the "Delete ALL Data" function attempts to delete garment types from cloud and disables built-in garments. This should NOT happen since garments are hardcoded.

## Implementation Plan

### Fix 1: Exclude Deleted Orders from Sync Push

**File**: `lib/shared/services/core/sync_engine.dart`

**Location**: Lines 236-240 in `_syncOrdersAndGarments()` method

**Change**: Modify the query to exclude deleted orders from the local changes that get pushed:

```dart
final List<Order> localChanged = localAll.where((o) {
  final changedSince = since == null || o.updatedAt.isAfter(since);
  final pending = o.syncStatus != 'synced';
  final notDeleted = !o.deleted;  // ADD THIS
  return (changedSince || pending) && notDeleted;  // AND THIS
}).toList();
```

This prevents deleted orders from being pushed back to the server, avoiding the re-activation issue.

### Fix 2: Clean Up Delete All Data Function

**File**: `lib/features/orders/presentation/screens/tools/tools_screen.dart`

**Location**: Lines 94-161 in the "Delete ALL Data" button handler

**Changes**:

1. **Remove garment type deletion** (lines 105-117) - Remove the code that deletes garment types from cloud
2. **Remove garment settings clearing** (lines 137-140) - Remove the code that clears garment type caches and disables built-ins
3. **Update the dialog text** (lines 73-74) - Change description to reflect that only orders and attachments are deleted
4. **Update success message** (lines 143-148) - Change message to reflect actual deletion scope

The cleaned function should:

- Delete remote attachments (line 96-98)
- Delete cloud orders only (lines 101-132, keeping only the orders deletion part)
- Delete local orders and related data (line 136)
- NOT touch garment types at all

**Specific removals**:

- Lines 105-117: Delete entire block that handles garment_types deletion
- Lines 137-140: Delete calls to `setCachedRemoteGarmentTypes`, `setCustomGarmentTypes`, and `setBuiltInsEnabled`
- Line 66: Update text from "Deletes all orders, garments, attachments, and garment types (incl. defaults) locally and in Supabase" to "Deletes all orders and attachments locally and in the cloud"
- Line 74: Update text from "This will permanently delete all orders, garments, and attachments locally and in the cloud. This cannot be undone." to "This will permanently delete all orders and attachments locally and in the cloud. This cannot be undone."
- Line 146: Update text from "All data deleted (orders, attachments, garment types)" to "All data deleted (orders, attachments)"

## Testing Verification

After changes, verify:

1. **Deletion Sync**: 

   - Delete an order on Device A
   - Sync on Device A (order marked deleted in cloud)
   - Sync on Device B (should remove order locally, not re-upload)

2. **Delete All Data**:

   - Use "Delete ALL Data" button
   - Verify orders are deleted from local and cloud
   - Verify garment types remain intact and usable

### To-dos

- [ ] Modify sync_engine.dart to exclude deleted orders from being pushed to cloud
- [ ] Remove garment type deletion from tools_screen.dart Delete All Data function