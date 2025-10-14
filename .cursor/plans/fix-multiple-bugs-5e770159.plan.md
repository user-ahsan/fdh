<!-- 5e770159-f645-44b7-8779-1982b874075f adbae06b-a2c1-472d-9c45-a80e82eb4e6f -->
# Fix Multiple Application Bugs

## Issues Identified

1. **WhatsApp Phone Number Format**: Automatically adding "+" to numbers
2. **WhatsApp Launch Strategy**: Better fallback for devices without WhatsApp (check Business too, show clear prompts)
3. **Job Sheet Preview Screen**: Editable preview screen handles job sheets but shouldn't
4. **Advance Amount Validation**: Preventing advance from exceeding total in multiple places
5. **Measurements Display**: Not appearing properly on job sheet PDFs - ALL measurements are order-level only (no garment-level measurements)
6. **Job Sheet Notes**: Should show "Notes:" heading with empty space, not print actual notes content

## Implementation Plan

### 1. Fix WhatsApp Phone Number Formatting

**Files to modify:**

- `lib/features/orders/presentation/widgets/order_card_widget.dart` (line 638)
- `lib/features/orders/presentation/screens/orders/order_detail_screen.dart` (line 369)

**Change:**

```dart
// Current (line 638 in order_card_widget.dart):
final phoneNumber = order.phone.replaceAll(RegExp(r'[^\d+]'), '');

// Fix to (remove + symbol, keep only digits):
final phoneNumber = order.phone.replaceAll(RegExp(r'\D'), '');
```

**Reason:** Pakistan phone format "03101234567" should stay as digits only for wa.me URLs. The `+` symbol was being preserved by the regex `[^\d+]` which means "not digit and not plus".

### 2. Improve WhatsApp Launch with Fallback Strategy

**Files to modify:**

- `lib/features/orders/presentation/widgets/order_card_widget.dart` (lines 636-663)
- `lib/features/orders/presentation/screens/orders/order_detail_screen.dart` (lines 368-394)

**New implementation strategy:**

```dart
Future<void> _handleWhatsApp(BuildContext context) async {
  FocusScope.of(context).unfocus();
  final phoneNumber = order.phone.replaceAll(RegExp(r'\D'), '');
  
  // Try WhatsApp first
  final whatsappUri = Uri.parse('whatsapp://send?phone=$phoneNumber');
  final whatsappBusinessUri = Uri.parse('whatsapp://send?phone=$phoneNumber&type=phone_number&app_absent=0');
  final webWhatsappUri = Uri.parse('https://wa.me/$phoneNumber');
  
  try {
    // Try regular WhatsApp
    if (await canLaunchUrl(whatsappUri)) {
      await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
      return;
    }
    
    // Try WhatsApp Business
    if (await canLaunchUrl(whatsappBusinessUri)) {
      await launchUrl(whatsappBusinessUri, mode: LaunchMode.externalApplication);
      return;
    }
    
    // If neither app is available, show helpful dialog
    if (context.mounted) {
      final useWeb = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('WhatsApp Not Found'),
          content: const Text(
            'WhatsApp is not installed on your device.\n\n'
            'Would you like to open WhatsApp Web in your browser instead?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Use Web'),
            ),
          ],
        ),
      );
      
      if (useWeb == true && context.mounted) {
        await launchUrl(webWhatsappUri, mode: LaunchMode.platformDefault);
      }
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error opening WhatsApp: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}
```

**Key improvements:**

- Try `whatsapp://` scheme first (regular WhatsApp)
- Try WhatsApp Business as fallback
- Show clear dialog if neither is found, offering web alternative
- Dialog explains the situation and lets user choose
- Use `https://wa.me/` for web fallback (works on all platforms)

### 3. Remove Job Sheet Handling from Editable Preview Screen

**File to modify:**

- `lib/features/printing/presentation/editable_print_preview_screen.dart`

**Changes:**

a. **Update printType comment** (line 20):

```dart
// Current:
final String printType; // 'customer_receipt' or 'tailor_sheet'

// Fix to:
final String printType; // 'customer_receipt' only
```

b. **Remove job sheet title** (lines 251-252):

```dart
// Remove the tailor_sheet case completely:
case 'tailor_sheet':
  return 'Tailor Job Sheet Preview';
```

c. **Remove notes field section** (lines 854-880):

Remove the entire conditional block for job sheet notes

d. **Remove job sheet generation in _handleShare** (lines 1034-1041):

Remove the tailor_sheet case

e. **Remove job sheet generation in _performAction** (lines 1112-1119):

Remove the tailor_sheet case

f. **Remove job sheet filename generation** (lines 1260-1261):

Remove the tailor_sheet case

**Reason:** Job sheets are printed directly without preview. The editable preview should only handle customer receipts.

### 4. Remove Advance Amount Validation

**Files to modify:**

a. **`lib/features/orders/presentation/screens/orders/create_order_screen.dart`** (lines 690-701):

```dart
// Remove this entire validation block:
if (paid > total) {
  DetailedLogger.ui(...);
  ScaffoldMessenger.of(context).showSnackBar(...);
  return;
}
```

b. **`lib/features/printing/domain/print_data_provider.dart`** (lines 184-186):

```dart
// Remove this validation:
if (state.advanced > state.total) {
  setError('Advanced amount cannot exceed total');
  return false;
}
```

c. **`lib/shared/use_cases/create_order_use_case.dart`** (lines 58-59):

```dart
// Remove this validation:
if (paid > total) {
  errors.add('Paid amount cannot exceed total amount');
}
```

**Reason:** Business requirement allows advance amount to exceed total (e.g., for deposits on future orders).

### 5. Fix Job Sheet Notes Section

**File to modify:**

- `lib/features/printing/domain/printers/job_sheet_printer.dart`

**Current behavior:** The `notes` parameter is passed to `generate()` method and if provided, notes content is printed on the job sheet.

**Required behavior:** Show only "Notes:" heading with empty space below for handwriting, regardless of whether notes content exists.

**Change in `_buildNotesSection` method:**

```dart
// Current (receives notes parameter and prints content):
pw.Widget _buildNotesSection(String? notes, double scale) {
  if (notes == null || notes.isEmpty) {
    return pw.SizedBox();
  }
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text('Notes:', ...),
      pw.SizedBox(height: ...),
      pw.Text(notes, ...),  // Prints actual notes
    ],
  );
}

// Fix to (always show heading with empty space):
pw.Widget _buildNotesSection(double scale) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        'Notes:',
        style: pw.TextStyle(
          fontSize: 14 * scale,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
      pw.SizedBox(height: 60 * scale), // Empty space for handwritten notes
    ],
  );
}
```

**Also update calls to this method:**

- Remove `notes` parameter from method signature
- Update all calls to `_buildNotesSection` to not pass notes
- Always include notes section (remove conditional rendering based on hasSpaceForNotes)

**Reason:** Job sheets are for tailors who need blank space to write custom notes by hand. Printed notes would take up valuable space.

### 6. Fix Measurements Display on Job Sheet - ORDER LEVEL ONLY

**CRITICAL:** ALL measurements are ORDER-LEVEL only. There are NO garment-level measurements. Remove any code trying to read measurements from garments.

**File to modify:**

- `lib/features/printing/domain/printers/job_sheet_printer.dart`

**Changes in `_buildMeasurementsPills` method (lines 489-564):**

```dart
// Current (WRONG - tries to merge order and garment measurements):
pw.Widget _buildMeasurementsPills(
  OrderDetail order,
  double availableWidth, {
  double scale = 1.0,
}) {
  final allMeasurements = <String, String>{};
  if (order.orderMeasurements.isNotEmpty) {
    allMeasurements.addAll(order.orderMeasurements);
  }
  // WRONG: This loops through garments trying to get measurements
  for (final garment in order.garments) {
    if (garment.measurements.isNotEmpty) {
      allMeasurements.addAll(garment.measurements);  // REMOVE THIS
    }
  }
  // ... rest of method
}

// Fix to (ONLY use order-level measurements):
pw.Widget _buildMeasurementsPills(
  OrderDetail order,
  double availableWidth, {
  double scale = 1.0,
}) {
  // Use ONLY order.orderMeasurements - no garment measurements
  final allMeasurements = order.orderMeasurements;
  
  if (allMeasurements.isEmpty) {
    return pw.SizedBox();
  }
  
  // Separate measurements into shirt and trouser categories
  final shirtMeasurements = <String, String>{};
  final trouserMeasurements = <String, String>{};
  
  // Filter out measurements with zero or empty values and categorize
  for (final entry in allMeasurements.entries) {
    final key = entry.key;
    final value = entry.value.trim();
    
    if (value.isEmpty) continue;
    final numericValue = double.tryParse(value);
    if (numericValue != null && numericValue == 0) continue;
    
    // Exclude turban and shoe measurements
    if (key.toLowerCase() == 'turban' || key.toLowerCase() == 'shoe') {
      continue;
    }
    
    // Categorize measurements
    if (_isShirtMeasurement(key)) {
      shirtMeasurements[key] = value;
    } else if (_isTrouserMeasurement(key)) {
      trouserMeasurements[key] = value;
    }
  }
  
  if (shirtMeasurements.isEmpty && trouserMeasurements.isEmpty) {
    return pw.SizedBox();
  }
  
  // ... rest of method continues as before
}
```

**Key changes:**

- Remove the loop that iterates through `order.garments` looking for measurements
- Use ONLY `order.orderMeasurements` directly
- Simplify to avoid unnecessary merging logic
- Keep the filtering and categorization logic for shirt/trouser measurements
- Keep support for both numeric values (e.g., "36") and text values (e.g., "Slim Fit")

**Investigation steps:**

1. Verify `order.orderMeasurements` is properly populated when creating OrderDetail
2. Log what measurements are in `order.orderMeasurements` when generating job sheet
3. Check if measurement field names are properly categorized in `_isShirtMeasurement` and `_isTrouserMeasurement`
4. Ensure text measurement field names are included in the category lists

## Testing Checklist

- [ ] WhatsApp opens with correct phone number (no extra +)
- [ ] WhatsApp regular app launches if available
- [ ] WhatsApp Business launches if regular app not available
- [ ] Clear dialog shown if neither WhatsApp app is found
- [ ] WhatsApp Web opens successfully from dialog
- [ ] Job sheet prints directly without preview
- [ ] Editable preview only shown for customer receipts
- [ ] Can save orders with advance > total
- [ ] Can print receipts with advance > total
- [ ] Job sheet shows "Notes:" heading with blank space (no printed notes content)
- [ ] Order-level measurements appear on printed job sheets (both numeric and text)
- [ ] No garment-level measurements attempted (feature removed)
- [ ] Measurements properly categorized into Shirt and Trouser sections

### To-dos

- [ ] Fix WhatsApp phone number formatting to remove + symbol
- [ ] Improve WhatsApp launch mode for web fallback
- [ ] Remove all job sheet handling from EditablePrintPreviewScreen
- [ ] Remove advance amount validation from all locations
- [ ] Investigate and fix measurements not appearing on job sheets