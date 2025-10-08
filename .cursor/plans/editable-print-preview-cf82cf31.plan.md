<!-- cf82cf31-9589-4881-891a-b83415950431 aaeecab1-adbb-432b-b678-22cee30e0f10 -->
# Editable Print Preview Implementation

## Overview

Transform the print preview into an editable table interface (similar to the attached image) where users can modify per-garment rates. The screen will display a table with columns: QT (Quantity), ITEM (Garment Name), RATE (per garment), and Sub-Total. Only garment names and the ADVANCED field are fixed; rates and calculations update automatically.

## Data Model Changes

### 1. Add `rate` field to Garment model

**File**: `lib/shared/models/order.dart`

- Add `final double rate` field to `Garment` class (default: 0.0)
- Update `copyWith`, `toJson`, `fromJson` methods
- Update factory constructors

### 2. Update database schema

**File**: `lib/features/orders/data/db/drift_tables.dart`

- Add `RealColumn get rate => real().withDefault(const Constant(0))();` to `Garments` table

### 3. Update DAO operations

**File**: `lib/features/orders/data/db/orders_dao.dart`

- Update `insertGarment` calls to include rate
- Ensure rate is persisted and retrieved correctly

### 4. Update OrderService

**File**: `lib/shared/services/orders/order_service.dart`

- Update `createOrder` to accept garments with rates
- Update `updateOrder` to handle rate changes
- Ensure rate is included when inserting/updating garments

### 5. Update GarmentDetail for printing

**File**: `lib/shared/models/order_detail.dart`

- Add `final double rate` to `GarmentDetail` class
- Update factory methods to include rate

## UI Implementation

### 6. Create Editable Print Preview Screen

**New File**: `lib/features/printing/presentation/editable_print_preview_screen.dart`

This will be a stateful widget that:

- Displays a table mimicking the image layout (no header, just table)
- Columns: QT | ITEM | RATE (per garment) | Sub-Total
- Fixed fields: garment names (ITEM), quantity (QT)
- Editable fields: RATE for each garment
- Auto-calculated fields: Sub-Total (QT × RATE per row)
- Bottom section shows: TOTAL (sum of all subtotals), ADVANCED (editable), BALANCE (TOTAL - ADVANCED)
- Use `TextFormField` widgets in table cells for editable fields
- Apply number input formatting and validation
- Use local state to track edits before committing to DB

**Key features**:

- Table with borders (similar to the image)
- TextField for each rate cell
- Real-time calculation as user types
- Display totals at the bottom
- Action buttons at the bottom: Print, Save, Share (these commit changes to DB)

### 7. Update Print Preview Navigation

**File**: `lib/features/printing/presentation/print_preview_screen.dart`

- Replace the current implementation to show editable table first
- After user clicks Print/Save/Share, generate PDF with the updated values
- Or alternatively, completely replace this file's logic with the editable preview

### 8. Create a service/provider for print data

**New File**: `lib/features/printing/domain/print_data_provider.dart`

A Riverpod provider to:

- Hold the current editable state of the order (rates, advanced, etc.)
- Provide methods to update rates
- Calculate totals and balance
- Persist changes to the database via OrderService

## Integration

### 9. Update navigation to editable preview

**Files**: Any files that navigate to `PrintPreviewScreen`

- Ensure they pass the order data correctly
- Update navigation calls if screen constructor changes

### 10. Handle database updates on Print/Save/Share

**File**: `lib/features/printing/presentation/editable_print_preview_screen.dart`

- When user clicks Print/Save/Share:

1. Validate all inputs
2. Update order in database with new rates, total, paid (advanced), remaining (balance)
3. Update garments with new rates
4. Trigger sync to cloud
5. Generate PDF with updated values
6. Perform the requested action (print/save/share)

## PDF Generation Updates

### 11. Update PDF printer to use rates

**File**: `lib/features/printing/domain/printers/pdf_printer.dart`

- Modify `_buildGarmentsSummary` to include a table with QT, ITEM, RATE, Sub-Total columns
- Display TOTAL, ADVANCED, BALANCE at the bottom
- Match the table layout from the image

## Calculation Logic

**Formulas**:

- Sub-Total (per garment) = Quantity × Rate
- TOTAL = Sum of all Sub-Totals
- BALANCE = TOTAL - ADVANCED

**Validation**:

- Rate must be >= 0
- Advanced must be >= 0 and <= TOTAL
- All numeric fields must be valid numbers

### To-dos

- [ ] Add rate field to Garment model, update constructors and JSON methods
- [ ] Add rate column to Garments table in Drift schema
- [ ] Update DAO and OrderService to handle rate field in persistence
- [ ] Add rate field to GarmentDetail model for printing
- [ ] Create new editable print preview screen with table UI
- [ ] Implement real-time calculation logic for subtotals, total, and balance
- [ ] Connect Print/Save/Share actions to database updates and sync
- [ ] Update PDF printer to display table with rates and calculations