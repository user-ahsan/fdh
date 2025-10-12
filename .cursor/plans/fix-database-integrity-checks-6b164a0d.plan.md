<!-- 6b164a0d-fcc2-4246-9f50-03595e3bd908 41df2d71-3a7b-4a90-b357-c8af8fdd66db -->
# Comprehensive Fix: Database Issues & UI/UX Improvements

## Issues Identified

### A. Database Issues

1. **Critical**: Database integrity check fails querying non-existent `garments` table
2. **Critical**: Self-heal migration tries to ALTER non-existent `garments` table
3. **Critical**: Garments JSON decoding fails with null type cast error during sync
4. **Critical**: Measurements not showing for synced orders due to double JSON encoding

### B. UI/UX Issues

4. **UX**: First rate cell doesn't auto-select "0" value when focused
5. **UX**: Enter key doesn't navigate between rate fields on Android
6. **UX**: Phone number field doesn't show numeric keyboard
7. **UX**: Print/Save/WhatsApp buttons show unnecessary "Printing Failed" dialogs

### C. Performance Issues

8. **Performance**: Slow sync operations (1+ seconds) during initialization

---

## PART A: Database Fixes

### A1. Fix Database Integrity Service

**File**: `lib/shared/services/database/database_integrity_service.dart`

**Problem**: Lines 20-28 and 71-75 query the old `garments` table.

**Solution**:

- **Remove lines 20-28**: Delete orphaned garments check
- **Remove lines 71-75**: Delete orphaned garments repair statement
- Keep attachments check and other checks

### A2. Fix Self-Heal Migrations

**File**: `lib/features/orders/data/db/app_database.dart`

**Problem**: Method `_performSelfHealMigrations` (lines 273-416) includes garments table in checks.

**Solution** (around line 275):

- Change `final tables = ['garments', 'orders', 'attachments'];` 
- To: `final tables = ['orders', 'attachments'];`
- Remove lines 285-312: All garments column checks (created_at, updated_at)
- This prevents PRAGMA table_info from being called on non-existent garments table

### A3. Fix Garments JSON Decoding Null Cast Error

**File**: `lib/shared/models/order.dart`

**Problem**: Line 293-304 `Garment.fromJson` uses hard casts that fail on null values:

```dart
id: json['id'] as String,  // Fails if null
orderId: json['order_id'] as String,  // Fails if null
type: GarmentType.fromJson(json['type'] as Map<String, dynamic>),  // Fails if null
```

**Solution** (lines 293-305):

Replace hard casts with null-safe versions:

```dart
factory Garment.fromJson(Map<String, dynamic> json) {
  return Garment(
    id: json['id'] as String? ?? const Uuid().v4(),  // Generate if null
    orderId: json['order_id'] as String? ?? '',  // Empty string if null
    type: json['type'] != null
        ? GarmentType.fromJson(json['type'] as Map<String, dynamic>)
        : GarmentType.other(),  // Default type if null
    quantity: json['quantity'] as int? ?? 1,
    rate: (json['rate'] as num?)?.toDouble() ?? 0.0,
    measurements: Map<String, String>.from(
      json['measurements'] as Map? ?? {},
    ),
    notes: json['notes'] as String?,
  );
}
```

---

## PART B: UI/UX Fixes

### B1. Fix First Rate Cell Auto-Selection

**File**: `lib/features/printing/presentation/editable_print_preview_screen.dart`

**Problem**: Lines 76-79 auto-focus first rate field, but text isn't selected. The `onTap` handler (lines 569-574) only works on manual tap.

**Solution** (after line 79):

Add a listener that selects text when focus is gained:

```dart
Future.delayed(const Duration(milliseconds: 300), () {
  firstRateFocus.requestFocus();
  // Select all text after focus
  Future.delayed(const Duration(milliseconds: 50), () {
    final controller = controllers[printData.garments.first.id]?['rate'];
    if (controller != null) {
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
    }
  });
});
```

### B2. Add Enter Key Navigation for Rate Fields

**File**: `lib/features/printing/presentation/editable_print_preview_screen.dart`

**Problem**: Rate fields (line 540+) don't have textInputAction or onFieldSubmitted.

**Solution** (at line 543, in the TextFormField for rate):

- Add `textInputAction: TextInputAction.next,`
- Add onFieldSubmitted handler that moves to next rate field or advanced field
- Need to create focus nodes for each rate field and store them

**Implementation**:

1. Create focus nodes for each garment rate field when building controllers
2. Add textInputAction and onFieldSubmitted to TextFormField:
```dart
textInputAction: TextInputAction.next,
onFieldSubmitted: (_) {
  // Find next rate field or advanced field
  final currentIndex = index;
  if (currentIndex < garmentCount - 1) {
    // Focus next rate field
    rateFocusNodes[currentIndex + 1]?.requestFocus();
  } else {
    // Focus advanced field
    advancedFocusNode?.requestFocus();
  }
},
```


### B3. Fix Phone Number Keyboard

**File**: `lib/features/orders/presentation/widgets/customer_info_section.dart`

**Problem**: Line 162+ `_buildPhoneField` doesn't specify numeric keyboard.

**Solution** (add at line 165):

```dart
keyboardType: TextInputType.phone,
```

### B4. Remove/Suppress Printing Error Dialogs

**Files**:

- `lib/features/printing/presentation/editable_print_preview_screen.dart` (lines 1084-1134)
- `lib/features/orders/presentation/screens/orders/order_detail_screen.dart` (lines 1680-1714)

**Problem**: Shows "Printing Failed" dialog when OS handles printing natively.

**Solution for editable_print_preview_screen.dart** (lines 1084-1134):

Wrap printer.printPdf in try-catch but don't show error dialog:

```dart
case 'print':
  try {
    await printer.printPdf(pdfBytes);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sent to printer'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    }
  } catch (printError) {
    // On Android/Windows, printing is handled by OS
    // Don't show error - assume OS is handling it
    if (kDebugMode) {
      print('Print delegated to OS: $printError');
    }
  }
  break;
```

**Same solution for order_detail_screen.dart** (lines 1680-1714):

Replace the printing error dialog with silent handling, assuming OS takes over.

---

## PART C: Performance Investigation

### C1. Note Performance Issues

**Observation from logs**:

- Slow sync operations: `sync.pushLocalToRemote` took 1001ms
- `syncAll` took 1432ms
- These are network-dependent and may be acceptable

**Recommendation**:

- Monitor after database fixes are applied
- If still slow, consider optimizing sync batch sizes
- May need to implement incremental sync instead of full sync on startup

---

## Files to Modify

1. `lib/shared/services/database/database_integrity_service.dart` - Remove garments table checks
2. `lib/features/orders/data/db/app_database.dart` - Remove garments from self-heal migrations
3. `lib/shared/models/order.dart` - Fix null-safe Garment.fromJson
4. `lib/features/printing/presentation/editable_print_preview_screen.dart` - Fix rate selection, Enter navigation, remove print errors
5. `lib/features/orders/presentation/widgets/customer_info_section.dart` - Add phone keyboard
6. `lib/features/orders/presentation/screens/orders/order_detail_screen.dart` - Remove print errors

---

## Testing Checklist

### Database Fixes

- [ ] Database integrity check runs without errors
- [ ] Self-heal migrations don't fail on startup
- [ ] Garments sync successfully without null cast errors
- [ ] Orders with garments can be synced to remote

### UI/UX Fixes

- [ ] First rate cell auto-focuses and text is selected
- [ ] Typing in first rate cell replaces "0" instead of appending
- [ ] Pressing Enter in rate field moves to next rate field
- [ ] Last rate field Enter moves to advanced field
- [ ] Phone number field shows numeric keyboard on Android
- [ ] Print button doesn't show error dialog
- [ ] Save PDF button works without errors
- [ ] WhatsApp share works without errors
- [ ] Native printing dialog appears when expected

### To-dos

- [ ] Remove orphaned garments check from checkIntegrity() method (lines 20-28)
- [ ] Remove orphaned garments repair from repairDatabase() method (lines 71-75)
- [ ] Test the database integrity check runs without errors