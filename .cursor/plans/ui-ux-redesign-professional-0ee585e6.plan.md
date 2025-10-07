<!-- 0ee585e6-5850-4d07-835b-c91df380479f 263c93c3-86a1-4482-8529-2b995f8a3120 -->
# Professional UI/UX Redesign for Order Screens

## Design Principles

- Professional & Business-focused aesthetic
- Perfect symmetry and alignment
- Enhanced visual hierarchy with proper spacing
- Modern card-based layouts with subtle depth
- Consistent color scheme (blue primary, avoiding purple)
- Production-level polish with attention to detail

## Implementation Plan

### 1. Create Enhanced Theme Constants

**File**: `lib/shared/constants/ui_constants.dart` (NEW)

- Define consistent spacing, padding, border radius values
- Typography scales and weights
- Color utilities and semantic colors
- Shadow and elevation definitions
- Animation durations

### 2. Redesign Customer Info Section

**File**: `lib/features/orders/presentation/widgets/customer_info_section.dart`

- Wrap in elegant Card with subtle elevation
- Add icon prefixes to fields (person, phone)
- Enhanced label styling with better contrast
- Improved field padding and touch targets
- Add subtle divider between fields in wide layout

### 3. Redesign Payment Info Section

**File**: `lib/features/orders/presentation/widgets/payment_info_section.dart`

- Wrap in professional Card container
- Add currency icon prefix
- Enhanced remaining amount display with gradient background
- Use larger, bolder typography for amounts
- Add payment status indicator (Paid/Pending/Partial)
- Improve visual feedback for payment state

### 4. Redesign Garment Selection Section

**File**: `lib/features/orders/presentation/widgets/garment_selection_section.dart`

- Wrap in Card with better visual structure
- Enhanced FilterChips with better colors and spacing
- Redesign quantity fields with increment/decrement buttons
- Add selected garments summary badge
- Improve Sherwani accessories presentation

### 5. Enhance Delivery Date Selector

**File**: `lib/shared/widgets/delivery_date_selector.dart`

- Add Card wrapper with better elevation
- Enhance date pills with better shadows
- Add calendar icon and visual separators
- Improve selected state indication
- Add urgency indicator (overdue/due soon)

### 6. Redesign Order Measurements Editor

**File**: `lib/shared/widgets/order_measurements_editor.dart`

- Wrap in Card with professional header
- Improve field grid layout with better spacing
- Add measurement icons where appropriate
- Enhanced collapse/expand animation
- Better empty state

### 7. Enhance Order Notes Field

**File**: `lib/features/orders/presentation/widgets/order_notes_field.dart`

- Wrap in Card container
- Add notes icon header
- Improve multiline field styling
- Add character count indicator
- Better placeholder text

### 8. Redesign Custom Order Number Field

**File**: `lib/features/orders/presentation/widgets/custom_order_number_field.dart`

- Wrap in Card with info badge
- Add number prefix icon
- Improve helper text styling
- Better visual hierarchy

### 9. Update Create/Update Order Screen Layout

**File**: `lib/features/orders/presentation/screens/orders/create_order_screen.dart`

- Add gradient background or subtle texture
- Improve section spacing with consistent gaps
- Enhanced AppBar with better actions styling
- Redesigned action buttons (larger, more prominent)
- Add progress indicator for sections
- Better scroll behavior with sticky elements
- Add subtle section separators

### 10. Redesign Order Detail Screen

**File**: `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`

- Hero header with order number and status
- Redesign information cards with better layouts
- Enhanced status chips with gradients
- Improved customer info presentation
- Better payment summary card with visual balance indicator
- Redesigned garments list with icons
- Enhanced measurements display in grid
- Better attachments gallery with hover effects
- Improved sync status with detailed info
- Redesigned action buttons with icons

### 11. Enhance Order Card Widget

**File**: `lib/features/orders/presentation/widgets/order_card_widget.dart`

- Add subtle gradient background
- Enhanced typography with better hierarchy
- Improve sync status badges
- Add payment status indicator
- Better overdue visual treatment
- Add subtle hover/press animations
- Improve spacing and alignment

### 12. Update Theme Configuration

**File**: `lib/shared/providers/providers.dart`

- Enhance light theme with better colors
- Improve dark theme contrast
- Better Card theme with optimal elevation
- Enhanced InputDecoration theme
- Improved button themes
- Better chip theme
- Enhanced AppBar theme

## Visual Enhancements

- Consistent 16dp base spacing unit
- Card elevation: 1-4dp based on hierarchy
- Border radius: 12dp for cards, 8dp for fields
- Icon size: 24dp standard, 20dp small
- Minimum touch target: 48x48dp
- Typography: Title Large (22sp), Body Large (16sp), Body Medium (14sp)
- Primary blue: #1976D2
- Success green: #4CAF50
- Warning orange: #FF9800
- Error red: #F44336
- Subtle shadows for depth
- Smooth transitions (200ms standard)

## Expected Outcome

Professional, symmetrical, beautiful UI that feels polished and production-ready while maintaining excellent usability and information density.

### To-dos

- [ ] Create UI constants file with spacing, colors, typography scales
- [ ] Redesign Customer Info Section with cards and icons
- [ ] Redesign Payment Info Section with enhanced visuals
- [ ] Redesign Garment Selection with better chips and quantity controls
- [ ] Enhance Delivery Date Selector with cards and icons
- [ ] Redesign Order Measurements Editor with grid layout
- [ ] Enhance Order Notes Field with card wrapper
- [ ] Redesign Custom Order Number Field
- [ ] Update Create/Update Order Screen with enhanced layout
- [ ] Redesign Order Detail Screen with hero header and information cards
- [ ] Enhance Order Card Widget with gradients and better status
- [ ] Update theme configuration with enhanced colors and styles