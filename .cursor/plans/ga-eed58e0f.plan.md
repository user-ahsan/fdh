<!-- eed58e0f-b129-40ae-8e97-007e35ef45d5 374db0db-9c2a-4909-9414-da04b1ac38ab -->
# Garments to Orders JSONB Migration

## Overview

Migrate existing garments data from the local garments table to the orders table's JSONB column, update all code references to work with garments stored as JSON in orders, and remove the garments table from the local database schema.

## Implementation Steps

### 1. Database Schema Changes

**Update `lib/features/orders/data/db/drift_tables.dart`:**

- Add `garments` JSONB column to Orders table: `TextColumn get garments => text().nullable();`
- Remove the entire `Garments` table class definition

**Update `lib/features/orders/data/db/app_database.dart`:**

- Remove `Garments` from tables list in @DriftDatabase annotation
- Increment schema version from 12 to 13
- Add migration logic to:
  - Create new `garments` TEXT column in orders table
  - Migrate existing garments data from garments table to orders.garments column as JSON
  - Drop the garments table after migration

### 2. Data Migration Logic

**Create migration in `app_database.dart` schema version 13:**

```sql
-- Add garments column to orders table
ALTER TABLE orders ADD COLUMN garments TEXT DEFAULT '[]'

-- Migrate data: group garments by order_id and store as JSON array
UPDATE orders SET garments = (
  SELECT json_group_array(
    json_object(
      'id', g.id,
      'type', g.type,
      'garmentType', g.garment_type,
      'measurements', g.measurements,
      'quantity', g.quantity,
      'rate', g.rate,
      'notes', g.notes,
      'createdAt', g.created_at,
      'updatedAt', g.updated_at
    )
  )
  FROM garments g
  WHERE g.order_id = orders.id
)

-- Drop garments table
DROP TABLE garments
```

### 3. Update Data Models

**Update `lib/shared/models/order.dart`:**

- Modify Order class constructor to remove `garments` parameter from factory methods
- Update `toJson()` method to include garments directly in order JSON
- Update `fromJson()` method to read garments from order JSON instead of separate list
- Update `copyWith()` method to handle garments as JSON data

### 4. Update DAO Operations

**Update `lib/features/orders/data/db/orders_dao.dart`:**

- Remove all garments table references and methods:
  - `getGarmentsForOrder()`
  - `insertGarment()`
  - `updateGarment()`
  - `deleteGarment()`
  - `deleteGarmentsForOrder()`
  - `getGarmentsByType()`
- Update `insertOrder()` to encode garments as JSON in orders.garments column
- Update order retrieval methods to decode garments from JSON
- Add helper methods:
  - `encodeGarments(List<Garment> garments)` - serialize to JSON
  - `decodeGarments(String? garmentsJson)` - deserialize from JSON

### 5. Update Service Layer

**Update `lib/shared/services/orders/order_service.dart`:**

- Modify order creation to work with garments as embedded JSON
- Update all garment operations to work through orders instead of separate table
- Remove direct garments table operations

### 6. Update UI Components

**Update garment-related widgets:**

- `lib/features/orders/presentation/screens/garments/garment_form_widget.dart`
- `lib/features/orders/presentation/widgets/garment_selection_section.dart`
- Update to work with garments as part of order data structure

### 7. Regenerate Database Code

**Run code generation:**

```bash
dart run build_runner build --delete-conflicting-outputs
```

### 8. Update Supabase Schema

**Execute in Supabase SQL Editor:**

```sql
-- Add garments column to orders table
ALTER TABLE public.orders ADD COLUMN garments JSONB DEFAULT '[]'::jsonb;

-- Drop garments table (if it exists in Supabase)
DROP TABLE IF EXISTS public.garments;

-- Update RLS policies (garments policies already removed per security docs)
```

## Files to Modify

**Core Database Files:**

- `lib/features/orders/data/db/drift_tables.dart`
- `lib/features/orders/data/db/app_database.dart`
- `lib/features/orders/data/db/orders_dao.dart`

**Data Models:**

- `lib/shared/models/order.dart`

**Services:**

- `lib/shared/services/orders/order_service.dart`

**UI Components:**

- `lib/features/orders/presentation/screens/garments/garment_form_widget.dart`
- `lib/features/orders/presentation/widgets/garment_selection_section.dart`

**Documentation:**

- Update Supabase schema files in `docs/` directory

## Testing

After migration:

1. Verify existing orders retain their garments data
2. Test order creation with garments
3. Test garment editing functionality
4. Verify Supabase sync works with new structure
5. Run full app test suite

### To-dos

- [ ] Update database schema - add garments column to orders table and remove garments table definition
- [ ] Implement data migration logic to move existing garments data to orders.garments JSONB column
- [ ] Update Order data model to handle garments as embedded JSON instead of separate entities
- [ ] Refactor DAO operations to work with garments as part of orders instead of separate table
- [ ] Update service layer to work with new garments-in-orders data structure
- [ ] Update UI components to work with garments as embedded order data
- [ ] Run build_runner to regenerate database code after schema changes
- [ ] Update Supabase database schema to match local changes
- [ ] Test migration and verify all garments functionality works with new structure