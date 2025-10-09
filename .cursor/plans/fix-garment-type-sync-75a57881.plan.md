<!-- 75a57881-8a53-43fd-8a75-b3c0aa2b9d2f d8fbff4d-7403-47a1-a453-88eb66ac6574 -->
# Fix Garment Type Sync Issues

## Problem Summary

Garment types are hardcoded but not synced to Supabase. Local database only stores garment type names (not full JSON), causing reconstruction failures. Orders sync without complete garment type information, leading to data corruption.

## Root Causes

1. **Local DB**: `garmentType` column exists but is never populated (always null)
2. **Garment Type Sync**: Completely disabled in `SyncEngine._syncGarmentTypes()`
3. **Order Sync**: `SyncEngine` sends empty garments array; `SyncService` tries to reconstruct from name only
4. **No Type Safety**: Garment type reconstruction from string is fragile

## Implementation Plan

### 1. Store Full Garment Type JSON in Local Database

**File**: `lib/shared/services/orders/order_service.dart`

- Update `createOrder()` method (lines 121-134):
- Add `garmentType: Value(jsonEncode(g.type.toJson()))` to `GarmentsCompanion`
- This populates the currently-null `garmentType` column with full type data

- Update `updateOrder()` method (lines 332-345):
- Add same `garmentType` field when inserting updated garments
- Ensures updates also store complete type information

### 2. Enable Garment Type Sync to Supabase

**File**: `lib/shared/services/core/sync_engine.dart`

- Replace no-op `_syncGarmentTypes()` method (lines 141-144):
- Sync all `GarmentType.builtInValues` to Supabase `garment_types` table
- Use upsert based on `name` (unique constraint) to avoid duplicates
- Only sync on first run or when garment types change
- Mark as synced with cursor to prevent redundant syncs

### 3. Fix SyncService to Use Stored Garment Type JSON

**File**: `lib/features/sync/data/sync_service.dart`

- Update `_syncOrder()` method (lines 283-322):
- Read `garmentType` column from database (currently unused)
- If `garmentType` is not null, parse JSON directly instead of reconstructing
- Keep fallback to `GarmentType.fromString()` for backward compatibility
- Send complete garment type info to Supabase in `garmentsWithTypeInfo`

### 4. Fix SyncEngine to Include Garments in Order Sync

**File**: `lib/shared/services/core/sync_engine.dart`

- Update `_syncOrdersAndGarments()` method (line 328):
- Fetch garments for each order using `_ordersDao.getGarmentsForOrder(o.id)`
- Build garments array with full type info (similar to SyncService approach)
- Include in payload instead of empty array
- Ensure garment type JSON is parsed and sent correctly

### 5. Update Orders DAO to Retrieve Garment Type JSON

**File**: `lib/features/orders/data/db/orders_dao.dart`

- Verify `getGarmentsForOrder()` returns `garmentType` field (line 453-460)
- The Drift-generated code already includes this field
- Ensure calling code can access and parse the JSON

## Files to Modify

1. `lib/shared/services/orders/order_service.dart` - Store garment type JSON
2. `lib/shared/services/core/sync_engine.dart` - Enable garment type sync, fix order garments sync
3. `lib/features/sync/data/sync_service.dart` - Use stored garment type JSON
4. `lib/features/orders/data/db/orders_dao.dart` - Verify garment type retrieval (likely no changes needed)

## Expected Outcome

- Hardcoded garment types sync to Supabase once
- Each order's garments include complete garment type definitions
- No more reconstruction failures or data corruption
- Local and remote databases stay in sync
- Backward compatible with existing orders (fallback mechanism)

### To-dos

- [x] Add garmentType JSON field to GarmentsCompanion in order_service.dart createOrder and updateOrder methods
- [x] Implement _syncGarmentTypes() in sync_engine.dart to sync builtInValues to Supabase
- [x] Update SyncService._syncOrder() to read and use garmentType JSON from database instead of reconstructing
- [x] Update SyncEngine._syncOrdersAndGarments() to include garments array with full type info when pushing orders
- [x] Verify garment types sync to Supabase and orders include complete garment data