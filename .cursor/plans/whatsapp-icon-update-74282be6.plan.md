<!-- 74282be6-be0f-446e-bcac-8be653d6ecf6 a2bfb2d7-3bd0-4720-a43f-3ef97a603dcf -->
# Replace Chat Icon with WhatsApp Symbol

## Changes Required

### 1. Update Order Card Widget

**File:** `lib/features/orders/presentation/widgets/order_card_widget.dart`

In the `_buildPhoneRow` method around line 424, replace:

```dart
child: const Icon(Icons.chat, size: 18, color: Colors.white),
```

With a Text widget containing a WhatsApp symbol or "W":

```dart
child: const Text(
  '💬',  // or use a WhatsApp-specific Unicode symbol
  style: TextStyle(fontSize: 18, color: Colors.white),
),
```

### 2. Update Order Detail Screen

**File:** `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`

In the contact section around line 328, replace:

```dart
child: const Icon(Icons.chat, size: 20, color: Colors.white),
```

With the same WhatsApp symbol:

```dart
child: const Text(
  '💬',  // or use a WhatsApp-specific Unicode symbol
  style: TextStyle(fontSize: 20, color: Colors.white),
),
```

## Implementation Notes

- The WhatsApp green background color (`0xFF25D366`) is already in place, which helps with recognition
- Using a Unicode symbol instead of Material Icons makes it clearer this is specifically for WhatsApp
- Alternative symbols that could work: 'W', 'WA', or specific WhatsApp Unicode characters
- Both locations maintain the same tap handlers (`_handleWhatsApp`) - no logic changes needed