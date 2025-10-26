<!-- c780a137-b3a4-49e7-bd1f-1b85559b834d b4f97f8d-f9f8-46b4-97e7-f45402a2321d -->
# Fix Order Garments Display Bug

## Root Cause

The `orderByIdProvider` was returning `app_db.Order` (Drift order) with garments as a raw JSON string. The UI then had to make a separate async call to decode garments, causing them not to appear immediately or at all if the async call failed.

## Solution

Keep the provider change that returns `models.Order` with garments pre-loaded, and update `order_detail_screen.dart` to work with `models.Order` instead of `app_db.Order`.

## Changes Required

### 1. Update `order_detail_screen.dart` Type Signatures

**Lines 110-115**: Change `_buildOrderDetails` parameter type

```dart
Widget _buildOrderDetails(
  BuildContext context,
  WidgetRef ref,
  models.Order order,  // Changed from app_db.Order
  ValueNotifier<bool> isLoading,
)
```

**Lines 116-119**: Fix measurements decoding

- `models.Order` has `measurements` as `String?` field (already JSON)
- Parse it directly instead of calling DAO method
```dart
final measurements = order.measurements != null && order.measurements!.isNotEmpty
    ? (jsonDecode(order.measurements!) as Map<String, dynamic>)
        .map((k, v) => MapEntry(k, v.toString()))
    : <String, String>{};
```


### 2. Simplify Garments Display (Lines 945-1025)

**Remove redundant FutureBuilder** - garments are already in the order:

```dart
Widget _buildGarmentsSection(WidgetRef ref, models.Order order) {
  final garments = order.garments;
  
  if (garments.isEmpty) {
    return Card(...child: Text('No garments found'));
  }
  
  return Card(
    ...
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: garments.map((garment) => 
        _buildGarmentChipFromModel(context, garment)
      ).toList(),
    ),
  );
}
```

### 3. Update Method Signatures Throughout File

**All methods receiving order parameter** - change from `app_db.Order` to `models.Order`:

- `_buildOrderHeader` (line ~185)
- `_buildCustomerInfo` (line ~230)
- `_buildDeliveryDateSection` (line ~280)
- `_buildReminderSection` (line ~320)
- `_buildMeasurementsSection` (line ~1078)
- `_buildNotesSection` (line ~1190)
- `_buildPaymentSection` (line ~1220)
- `_buildAttachmentsSection` (line ~1250)
- `_buildSyncStatusCard` (line ~1290)

### 4. Fix Print Methods (Lines 1388-1480)

Change print methods to accept and use `models.Order`:

```dart
Future<void> _printReceipt(
  BuildContext context,
  WidgetRef ref,
  models.Order? order,  // Changed from app_db.Order
) async {
  models.Order? orderToUse = order;
  if (orderToUse == null) {
    orderToUse = await ref.read(ordersDaoProvider).getOrderByIdWithGarments(orderId);
    if (orderToUse == null) return;
  }
  // Rest of method uses orderToUse directly - no refetch needed
```

### 5. Pass Order from Provider to Actions (Lines 1366-1386)

Update `_handleMenuAction` to receive order and pass it to print methods:

```dart
Future<void> _handleMenuAction(
  BuildContext context,
  WidgetRef ref,
  String action,
  ValueNotifier<bool> isLoading,
  models.Order order,  // Add order parameter
) async {
  switch (action) {
    case 'print_receipt':
      await _printReceipt(context, ref, order);  // Pass order
      break;
    case 'print_job_sheet':
      await _printJobSheet(context, ref, order);  // Pass order
      break;
    // ...
  }
}
```

Update call site (line 40):

```dart
onSelected: (value) => _handleMenuAction(context, ref, value, isLoading, orderData),
```

## Benefits

1. Garments display immediately with order data
2. Eliminates 2-3 redundant database queries per screen load
3. Eliminates async gaps causing missing garments
4. Cleaner code with direct data access
5. Fixes compilation errors from provider type change

### To-dos

- [ ] Update _buildOrderDetails parameter from app_db.Order to models.Order
- [ ] Fix measurements decoding to parse JSON directly from models.Order.measurements field
- [ ] Remove FutureBuilder from _buildGarmentsSection and display garments directly from order.garments
- [ ] Update all helper method signatures to accept models.Order instead of app_db.Order
- [ ] Update _printReceipt and _printJobSheet to accept models.Order and eliminate redundant fetches
- [ ] Update _handleMenuAction to receive and pass order to print methods
- [ ] Add dart:convert import for jsonDecode if not already present
- [ ] Verify garments display immediately in order details without async delay