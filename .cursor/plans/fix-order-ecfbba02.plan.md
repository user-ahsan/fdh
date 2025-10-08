<!-- ecfbba02-14bd-499a-b90f-b1ff7ad7f679 0a6a073b-388b-47a9-84e3-9447e48371af -->
# Fix Order Creation and Sync Issues

## Problem Analysis

**Root Causes Identified:**

1. **remote_id Type Mismatch**: Supabase backend expects `remote_id` as UUID, but local code sends it as TEXT/String

- Error: `column "remote_id" is of type uuid but expression is of type text`
- Location: `lib/features/sync/data/sync_service.dart:307` sends `order.remoteId` (text)
- Backend schema diverged from `supabase_setup.sql:25`

2. **Garment Measurements Missing**: Individual garment measurements are NOT being saved to local DB

- `lib/shared/models/order.dart:229` - Garment model has `measurements` field
- `lib/features/orders/data/db/drift_tables.dart:35-47` - Garments table has NO measurements column
- `lib/shared/services/orders/order_service.dart:123-132` - GarmentsCompanion does NOT include measurements
- Garment measurements are LOST on save

3. **Garment Type Storage**: Garment type is stored as `type: Value(g.type.name)` (just the name string)

- Full GarmentType object with measurement fields is not persisted
- On retrieval, only name is available, losing display name and measurement field definitions

## Solution Approach

### 1. Fix remote_id UUID Casting (sync_service.dart)

- Cast `remote_id` to UUID when sending to Supabase
- Handle null remote_id gracefully
- Only send `remote_id` if it's a valid UUID string

### 2. Add Measurements Column to Garments Table (drift_tables.dart + migration)

- Add `TextColumn get measurements => text().nullable()()` to Garments table
- Create migration step to add column to existing databases
- Store measurements as JSON string (same pattern as order-level measurements)

### 3. Persist Garment Measurements (order_service.dart + orders_dao.dart)

- Update `GarmentsCompanion` creation to include measurements: `Value(jsonEncode(g.measurements))`
- Ensure measurements are saved when creating/updating orders

### 4. Enhance Garment Type Storage

- Store full GarmentType as JSON in garments table (add `garmentType` column)
- Keep `type` column for backward compatibility and queries
- Update sync to send complete garment type info to backend

## Files to Modify

1. **lib/features/sync/data/sync_service.dart**

- Line 307: Cast `remote_id` to UUID or omit if null/invalid

2. **lib/features/orders/data/db/drift_tables.dart**

- Add `measurements` column to Garments table
- Add `garmentType` column to Garments table (JSONB storage)

3. **lib/features/orders/data/db/app_database.dart**

- Add migration step (v7) to add measurements + garmentType columns

4. **lib/shared/services/orders/order_service.dart**

- Lines 123-132: Include measurements in GarmentsCompanion
- Lines 334-343: Include measurements when updating garments
- Store full garment type as JSON

5. **lib/shared/models/order.dart**

- Update Garment.toJson() to ensure measurements are included
- Ensure fromJson handles measurements correctly

## Implementation Steps

1. Update Drift schema to add measurements column to Garments table
2. Add database migration (version 7) for the new column
3. Update order_service.dart to persist garment measurements when creating/updating
4. Fix sync_service.dart to handle remote_id as UUID
5. Test order creation flow to ensure measurements persist
6. Verify sync to Supabase completes without UUID error

### To-dos

- [ ] Add measurements and garmentType columns to Garments table in drift_tables.dart
- [ ] Create database migration (v7) to add measurements column to existing databases
- [ ] Update order_service.dart to save garment measurements when creating/updating orders
- [ ] Fix sync_service.dart to cast remote_id to UUID when syncing to Supabase
- [ ] Ensure garment type and measurements sync correctly to Supabase backend