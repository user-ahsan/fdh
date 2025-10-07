<!-- bcecd250-6bbe-4123-8eff-0c9fd56ec95c 975206b5-5204-4916-985d-574086e0d023 -->
# Order Management Production Overhaul

## 1. Database Schema Changes

### Drift Tables (`lib/features/orders/data/db/drift_tables.dart`)

```dart
// In Orders table, ADD:
TextColumn get measurements => text().nullable()();

// In Garments table, REMOVE:
// measurements column (delete the line)
```

### Drift Migration

- Schema version bump required
- No data migration (existing orders will have null measurements)

### Supabase SQL (`supabase_setup.sql`)

```sql
ALTER TABLE public.orders ADD COLUMN measurements JSONB DEFAULT '{}'::jsonb;
ALTER TABLE public.garments DROP COLUMN IF EXISTS measurements;
```

Update `upsert_order` function to include measurements in INSERT and UPDATE.

## 2. Add Long Gown Garment Type

**File: `lib/shared/models/garment_type.dart`**

Add constant:

```dart
static const GarmentType longGown = GarmentType(
  id: 'long_gown',
  name: 'long_gown',
  displayName: 'Long Gown',
  measurementFields: [],
  measurementLabels: <String, String>{},
  isBuiltIn: true,
  sortOrder: 7,
);
```

Add to `builtInValues` list after `gownCoat`.

## 3. Measurement Field Constants

**Create new file: `lib/shared/constants/measurement_fields.dart`**

Define two constant lists:

```dart
const List<String> shirtMeasurementFields = [
  'Sherwani Length', 'Coat Length', 'Waistcoat Length', 'Kurta Length',
  'Shoulder', 'Arm', 'Chest', 'Belly', 'Hip', 'Crossback', 'Neck'
];

const List<String> pantMeasurementFields = [
  'Length', 'Waist', 'Thigh', 'Knee', 'Lower leg', 'Bottom', 'Turban', 'Shoe'
];
```

## 4. New Widget Files (All Separate)

### `lib/shared/widgets/delivery_date_selector.dart`

- Stateless widget
- Parameters: `DateTime selectedDate`, `ValueChanged<DateTime> onDateChanged`
- UI: Date display with calendar icon + Wrap of pill chips below
- Pills: Tomorrow, 1w, 2w, 3w, 1m, 1.5m, 2m
- On pill tap: calculate date and call `onDateChanged`
- On calendar icon tap: `showDatePicker`, then call `onDateChanged`

### `lib/shared/widgets/order_measurements_editor.dart`

- HookWidget
- Parameters: `Map<String, String> initialMeasurements`, `ValueChanged<Map<String, String>> onChanged`, `Map<String, FocusNode>? externalFocusNodes`
- Layout: Two columns (Shirt | Pant), responsive (stacks on narrow)
- Fields: TextFormField with `keyboardType: TextInputType.text`
- Focus: Sequential using `onFieldSubmitted` and `focusNode.requestFocus(nextNode)`
- Controllers stored in `useRef` to prevent rebuilds
- Update parent map on each field change

### `lib/shared/widgets/measurement_display.dart`

- StatelessWidget
- Parameters: `Map<String, String> measurements`
- Read-only display in two columns (Shirt | Pant)
- Only show non-empty values
- Format: "Label: Value"

### `lib/features/orders/presentation/widgets/custom_order_number_field.dart`

- StatelessWidget
- Parameters: `TextEditingController controller`, `FocusNode? focusNode`, `VoidCallback? onFieldSubmitted`
- TextFormField with optional validator (positive int or empty)
- Label: "Custom Order Number (Optional)"

### `lib/features/orders/presentation/widgets/customer_info_section.dart`

- StatelessWidget
- Parameters: Two controllers (name, phone), two focus nodes, two onFieldSubmitted callbacks
- Two TextFormFields (name required, phone required)
- No format validation on phone

### `lib/features/orders/presentation/widgets/payment_info_section.dart`

- StatelessWidget  
- Parameters: Two controllers (total, paid), `double remainingAmount`, `ValueChanged<void> onChanged`
- Layout: Two fields side-by-side (responsive)
- Display remaining amount with color (red if > 0)
- Calculate remaining on each change

### `lib/features/orders/presentation/widgets/order_notes_field.dart`

- StatelessWidget
- Parameters: `TextEditingController controller`, `FocusNode? focusNode`
- TextFormField with `maxLines: null`, `textInputAction: TextInputAction.newline`
- No auto-focus on enter (user taps payment manually)

### `lib/features/orders/presentation/widgets/garment_selection_section.dart`

- HookWidget
- Parameters: `Set<String> selectedGarmentIds`, `ValueChanged<Set<String>> onChanged`, `Map<String, int> quantities`, `ValueChanged<Map<String, int>> onQuantitiesChanged`
- Chip-based selection from `SettingsService.getActiveGarmentTypes()`
- No measurements (removed completely)

### `lib/features/orders/presentation/widgets/order_card_widget.dart`

- StatelessWidget
- Parameters: `Order order`, `VoidCallback onTap`
- Card with ListTile showing: name (bold), order number, phone, delivery date (red if overdue), sync icon
- Min height 72px for touch target

## 5. Create/Update Order Screen Rebuild

**File: `lib/features/orders/presentation/screens/orders/create_order_screen.dart`**

### Structure

- HookConsumerWidget
- All controllers in `useTextEditingController()`
- All focus nodes in `useFocusNode()`
- State: `useState` for delivery date, selected garments, quantities, measurements, remaining amount
- Form with SingleChildScrollView

### Focus Chain

1. Custom order number → 2. Customer name → 3. Phone → 4. (keyboard dismissed, no field focused) → 5. First measurement field → ... → Last measurement field → 6. Notes (stays on newline) → 7. User manually taps payment

### Sections (in order)

1. Custom Order Number Field (optional)
2. Customer Info Section (name, phone)
3. Delivery Date Selector
4. Garment Selection Section
5. Order Measurements Editor (full list, Shirt + Pant)
6. Order Notes Field
7. Attachments (existing ImageAttachmentWidget)
8. Payment Info Section
9. Action Buttons (Cancel, Create/Update)

### On Save

- Validate form
- Check at least one garment selected
- If custom order number entered: call `OrderNumberingService.setCustomStartingNumber(int)`
- Call `OrderService.createOrder` or `updateOrder` with measurements map
- Navigate back

## 6. Order Detail Screen Update

**File: `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`**

### Changes

- Add measurements display section using `MeasurementDisplay` widget
- Show timestamps in local time using `SettingsService.formatDateTime()`
- Garments display: Type, Quantity, Notes only (no measurements)

## 7. Home Screen Update

**File: `lib/features/orders/presentation/screens/orders/home_screen.dart`**

- Replace inline `OrderCard` class with import from `order_card_widget.dart`

## 8. Service Updates

### `lib/shared/services/orders/order_numbering_service.dart`

Add method:

```dart
Future<void> setCustomStartingNumber(int number) async {
  await _prefs.setInt(_orderCounterKey, number - 1);
}
```

### `lib/shared/services/orders/order_service.dart`

Update methods:

```dart
Future<Order> createOrder({
  // existing params...
  Map<String, String> measurements = const {},
}) async {
  // include measurements in OrdersCompanion
}

Future<void> updateOrder({
  // existing params...
  Map<String, String>? measurements,
}) async {
  // include measurements in update
}
```

## 9. DAO Updates

**File: `lib/features/orders/data/db/orders_dao.dart`**

Update insert/update to handle measurements:

```dart
measurements: Value(jsonEncode(measurementsMap)),
```

On read, decode:

```dart
final measurements = order.measurements != null 
  ? Map<String, String>.from(jsonDecode(order.measurements!))
  : <String, String>{};
```

## 10. Sync Service Update

**File: `lib/features/sync/data/sync_service.dart`**

Include measurements in order JSON sync payload.

## Debugging & Logging

**All components must include production-grade logging using existing services:**

- `DetailedLogger.ui()` for UI interactions (button taps, field changes, navigation)
- `DetailedLogger.businessLogic()` for business logic (calculations, validations)
- `DetailedLogger.db()` for database operations
- `PerformanceLogger.startTiming()` / `endTiming()` for performance-critical operations

**Key logging points:**

- Widget build lifecycle events
- User interactions (field focus, button taps, selections)
- Data mutations (measurements changed, garments selected)
- Validation results
- Service calls (create order, update order, sync)
- Database operations (insert, update, query)
- Error conditions

**Example:**

```dart
DetailedLogger.ui('DeliveryDate pill selected', metadata: {
  'pill': 'Tomorrow',
  'calculatedDate': calculatedDate.toIso8601String(),
});
```

## Implementation Order

1. Create measurement_fields.dart constants
2. Add Long Gown to garment_type.dart
3. Update drift_tables.dart (schema change)
4. Create all 9 new widget files (with logging)
5. Update order_numbering_service.dart (with logging)
6. Update order_service.dart (with logging)
7. Update orders_dao.dart (with logging)
8. Rebuild create_order_screen.dart (with comprehensive logging)
9. Update order_detail_screen.dart (with logging)
10. Update home_screen.dart to use order_card_widget (with logging)
11. Update sync_service.dart (with logging)
12. Provide Supabase SQL migration

## Validation Rules

- Customer name: Required
- Phone: Required (any text)
- Delivery date: Valid DateTime
- Custom order number: Optional positive integer
- Total: Required positive number
- Paid: Required non-negative number, ≤ total
- At least one garment: Required
- Measurements: All optional

### To-dos

- [ ] Update Drift tables schema and create migration for measurements
- [ ] Add Long Gown garment type and remove UnderChest from measurements
- [ ] Create DeliveryDateSelector widget with pills and calendar
- [ ] Create OrderMeasurementsEditor widget for order-level measurements
- [ ] Rebuild CreateOrderScreen with focus management, custom order number, and all enhancements
- [ ] Update OrderDetailScreen to display order-level measurements and local time
- [ ] Polish OrderCard component for production quality
- [ ] Update OrderService, OrderNumberingService, and SyncService for order-level measurements
- [ ] Update OrdersDao to handle order-level measurements
- [ ] Provide Supabase SQL migration script for backend schema changes