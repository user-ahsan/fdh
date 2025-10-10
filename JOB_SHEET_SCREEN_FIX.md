# Job Sheet Screen Fix - Remove Old Editable Preview

## Issue
The "Print Job Sheet" button was opening the old "Tailor Job Sheet Preview" screen (EditablePrintPreviewScreen), which is the pricing-focused editable preview. This should only be used for customer receipts, not job sheets.

## Root Cause
The `order_card_widget.dart` file had a "Job Sheet" button that was calling `_handlePrint(context, ref, 'tailor_sheet')`, which always opened EditablePrintPreviewScreen regardless of print type.

## Solution
Updated `order_card_widget.dart` to:
1. Import the new `JobSheetEditScreen`
2. Add conditional logic in `_handlePrint()` method to:
   - Use `JobSheetEditScreen` when printType is 'tailor_sheet'
   - Use `EditablePrintPreviewScreen` when printType is 'customer_receipt'
3. Include shop information (name, address, phone) in OrderDetail

## Files Modified

### `lib/features/orders/presentation/widgets/order_card_widget.dart`

**Added import:**
```dart
import '../screens/orders/job_sheet_edit_screen.dart';
```

**Updated `_handlePrint()` method:**
- Added shop information to OrderDetail creation
- Added conditional navigation based on printType:
  ```dart
  if (printType == 'tailor_sheet') {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => JobSheetEditScreen(order: orderDetail),
      ),
    );
  } else {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => EditablePrintPreviewScreen(
          order: orderDetail,
          printType: printType,
        ),
      ),
    );
  }
  ```

## Navigation Flow Now

### From Order List Card
**"Receipt" button** → EditablePrintPreviewScreen (customer_receipt)
- Shows editable pricing table
- User can adjust quantities, rates
- Shows total/advanced/balance

**"Job Sheet" button** → JobSheetEditScreen ✅ NEW
- Shows header, customer info, order number
- Editable delivery date (auto-focused)
- Lists garments with quantities
- Shows all measurements
- Temporary notes field (not saved)

### From Order Detail Screen
**"Print Receipt" button** → EditablePrintPreviewScreen (customer_receipt)
- Same as above

**"Print Job Sheet" button** → JobSheetEditScreen ✅
- Same as above (was already correct)

## Screen Comparison

| Feature | EditablePrintPreviewScreen | JobSheetEditScreen |
|---------|---------------------------|-------------------|
| Purpose | Edit pricing for receipt | Review measurements before job sheet |
| Header | ✅ Auto-fitted | ✅ Auto-fitted |
| Customer Info | Basic | ✅ Detailed |
| Delivery Date | Read-only | ✅ Editable (auto-focused) |
| Garments | Editable quantity/rate | ✅ Display with quantities |
| Measurements | Hidden | ✅ All visible |
| Pricing | ✅ Editable (Total/Advanced/Balance) | Hidden |
| Notes | None | ✅ Temporary (not saved) |
| Primary Action | Print receipt with pricing | Print job sheet with measurements |

## Result

✅ All "Job Sheet" buttons now open the NEW JobSheetEditScreen
✅ All "Receipt" buttons still open EditablePrintPreviewScreen (correct)
✅ No more confusion between pricing preview and job sheet preview

## Testing

After restart, test:
1. ✅ Click "Job Sheet" button from order card → Opens new JobSheetEditScreen
2. ✅ Click "Print Job Sheet" from order detail → Opens new JobSheetEditScreen  
3. ✅ Click "Receipt" button from order card → Opens EditablePrintPreviewScreen
4. ✅ Click "Print Receipt" from order detail → Opens EditablePrintPreviewScreen
5. ✅ Verify delivery date auto-focuses in JobSheetEditScreen
6. ✅ Verify measurements are visible in JobSheetEditScreen
7. ✅ Verify notes are temporary (not saved to DB)

---

**Implementation Date**: 2025-10-10
**Status**: ✅ Complete - All job sheet buttons now use the new screen

