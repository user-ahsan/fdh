<!-- ab53dab6-2e55-4945-bf38-da0374d6dc34 df98435e-d318-4e3e-9934-f326efb7461f -->
# WhatsApp Button and Order Details Screen UX Enhancement

## 1. WhatsApp Button Implementation

### Order Card Widget (`lib/features/orders/presentation/widgets/order_card_widget.dart`)

- Add WhatsApp icon button next to the existing phone icon in `_buildPhoneRow` method
- Implement `_handleWhatsApp` method to launch WhatsApp with customer phone number
- Use `url_launcher` package (already imported) with WhatsApp URL scheme: `https://wa.me/<phone>`
- Style the WhatsApp button with green color (#25D366) to match WhatsApp branding
- Position: inline after phone icon, maintaining visual hierarchy

### Order Detail Screen (`lib/features/orders/presentation/screens/orders/order_detail_screen.dart`)

- Modify `_buildReadOnlyField` to accept an optional trailing widget parameter
- Add WhatsApp icon button next to phone number field in `_buildCustomerInfo`
- Implement `_handleWhatsApp` method for WhatsApp URL launching
- Same styling and behavior as order card

## 2. Order Details Screen UX Optimizations

### F-Pattern Reading Layout

Apply F-pattern reading principles where users scan horizontally at the top, then down the left side:

**Top Priority Information (Horizontal scan area):**

- Order header with order number and status - ✅ already optimal
- Customer info and contact actions - enhance with WhatsApp

**Left-aligned Content (Vertical scan area):**

- Group related fields visually with consistent left alignment
- Use proper visual hierarchy with labels and values

### Spacing & Readability Improvements

**Customer Information Section:**

- Increase spacing between name and phone from 12px to 16px
- Add visual separator (subtle divider) between customer info fields
- Make phone number more prominent with icon + action buttons in a row

**Delivery & Reminder Sections:**

- Combine delivery date and reminder into single card for related information
- Use internal divider instead of separate cards (reduces visual noise)
- Maintain 16px internal spacing between grouped elements

**Payment Section:**

- Restructure payment fields in a 2-column grid on wider screens
- Add subtle background color to value containers for better scanning
- Increase label-to-value spacing from 4px to 6px
- Make balance amount more prominent with color coding

**Measurements Section:**

- Already has good structure, enhance by:
- Adding 2px more spacing between measurement rows (12px → 14px)
- Making value containers slightly larger for better touch targets
- Adding subtle hover/focus states for better interaction

**Overall Layout:**

- Reduce card-to-card spacing from 20px to 16px (less scrolling)
- Increase internal card padding slightly for breathing room
- Add consistent 8px spacing between label and value pairs
- Use dividers within cards instead of creating separate cards for related info

### Visual Hierarchy Enhancements

- Primary info: 18px bold (section headers) ✅ already good
- Secondary info: 16px semibold (values) 
- Labels: 12px medium (field labels) ✅ already good
- Meta info: 12px regular (timestamps, percentages)

## 3. Implementation Files

**Files to modify:**

1. `lib/features/orders/presentation/widgets/order_card_widget.dart` - WhatsApp button in order card
2. `lib/features/orders/presentation/screens/orders/order_detail_screen.dart` - WhatsApp button + UX optimizations

### To-dos

- [ ] Add WhatsApp button to order card phone row with green styling and launch functionality
- [ ] Add WhatsApp button to order details customer info section
- [ ] Improve customer information section spacing and visual hierarchy
- [ ] Restructure payment section with better grid layout and spacing
- [ ] Enhance measurements section spacing and value container sizing
- [ ] Optimize overall card spacing and internal padding for better F-pattern reading