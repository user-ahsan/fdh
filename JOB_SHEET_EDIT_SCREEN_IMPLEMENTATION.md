# Job Sheet Edit Screen Implementation

## Overview
Created a new dedicated Job Sheet Edit Screen that allows users to review and edit job sheet information before printing, separate from the pricing-focused print preview.

## Implementation Details

### New File Created
- **Location**: `lib/features/orders/presentation/screens/orders/job_sheet_edit_screen.dart`
- **Purpose**: Pre-print editing screen specifically for tailor job sheets

### Key Features

#### 1. **Auto-Fitted Header**
- Displays custom PDF header if configured in settings
- Falls back to default business info header
- Maintains aspect ratio and fits within container
- Max height constraint of 200px

#### 2. **Order Information Section**
- **Customer Name**: Read-only field
- **Order Number**: Read-only field  
- **Delivery Date**: Editable with date picker, auto-focused on screen load

#### 3. **Garments Section**
- Lists all garments with their quantities
- Displays quantity in a badge-style container
- Shows garment display names
- Clean, simple list format

#### 4. **Measurements Section**
- Aggregates all measurements from all garments
- Displays in a wrapped chip layout
- Automatically adds `"` suffix to numeric values
- Easy to scan and verify

#### 5. **Notes Section**
- Dedicated text field for job sheet-specific notes
- Takes approximately 25% of screen height
- **Important**: These notes are NOT saved to the order
- Clear disclaimer text explaining temporary nature
- Minimum 5 lines for adequate space

#### 6. **Print Functionality**
- Floating action button for quick access
- Also available in app bar
- Generates PDF with updated delivery date and notes
- Uses existing `PdfPrinter.generateTailorPdf()` method

### Layout Structure

```
┌─────────────────────────────────┐
│      HEADER (Auto-fitted)       │
│         (max 200px)             │
├─────────────────────────────────┤
│   Customer Name (read-only)     │
│   Order Number (read-only)      │
│   Delivery Date (editable)      │
├─────────────────────────────────┤
│   Garments:                     │
│   [Qty Badge] Garment Name      │
│   [Qty Badge] Garment Name      │
├─────────────────────────────────┤
│   Measurements:                 │
│   [Chip] [Chip] [Chip]         │
│   [Chip] [Chip]                │
├─────────────────────────────────┤
│   Notes: (25% of screen)        │
│   ┌─────────────────────────┐  │
│   │                         │  │
│   │  Multi-line text input  │  │
│   │                         │  │
│   └─────────────────────────┘  │
│   (Not saved to order)          │
└─────────────────────────────────┘
       [Print FAB]
```

### Integration

#### Updated Files
1. **`order_detail_screen.dart`**
   - Modified `_printJobSheet()` method
   - Now navigates to `JobSheetEditScreen` instead of editable print preview
   - Prepares `OrderDetail` with all necessary data

### User Flow

1. User taps "Print Job Sheet" from order detail screen
2. `JobSheetEditScreen` opens with:
   - Header displayed at top
   - Order info pre-filled
   - Delivery date field auto-focused and ready to edit
   - All garments listed with quantities
   - All measurements displayed
   - Empty notes field (25% height)
3. User can:
   - Edit delivery date via date picker
   - Review garments and measurements
   - Add temporary job sheet notes
4. User taps Print button (FAB or app bar)
5. PDF generates with updated info
6. Job sheet sent to printer
7. Notes are discarded (not saved to database)

### Key Design Decisions

#### Why Separate Screen?
- **Different Focus**: Job sheet needs measurement review, not pricing
- **Temporary Data**: Job sheet notes shouldn't persist in order
- **Cleaner UX**: Dedicated flow for tailor-specific information
- **Auto-focus**: Delivery date is most common edit needed

#### Why Not Save Notes?
- Job sheet notes are contextual and temporary
- Different from order notes (which are for customer/business use)
- Prevents database clutter
- User can add them fresh each time if needed

#### Layout Rationale
- **25% Notes Area**: Provides adequate space without dominating screen
- **Read-only Fields**: Prevents accidental changes to critical data
- **Chip Layout for Measurements**: Easy to scan visually
- **Badge for Quantities**: Quick visual identifier

### Technical Implementation

#### State Management
- Uses `useState` hooks for delivery date and notes
- `useTextEditingController` for text fields
- `useFocusNode` for auto-focus behavior

#### Auto-Focus Implementation
```dart
useEffect(() {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    focusNode.requestFocus();
  });
  return null;
}, []);
```

#### Responsive Notes Height
```dart
LayoutBuilder(
  builder: (context, constraints) {
    final notesHeight = constraints.maxHeight * 0.25;
    // Use notesHeight for notes section
  }
)
```

#### Date Picker Integration
- Both tap and suffix icon trigger date picker
- Updates controller and state simultaneously
- Uses `SettingsService.formatDate()` for consistency

### Benefits

1. **Focused Workflow**: Tailor sees only relevant information
2. **Quick Edits**: Auto-focus on delivery date for fast updates
3. **Clear Separation**: Distinct from customer receipt flow
4. **No Data Pollution**: Temporary notes don't clutter database
5. **Professional Layout**: Mimics paper job sheet format

### Future Enhancements (If Needed)

- Add ability to edit measurements inline
- Include garment-specific notes
- Preview PDF before printing
- Save/load note templates
- Print multiple copies option

## Testing Checklist

- [ ] Header displays correctly (custom and default)
- [ ] Delivery date auto-focuses on screen load
- [ ] Date picker updates both controller and display
- [ ] Garments list shows all items with quantities
- [ ] Measurements display correctly with proper formatting
- [ ] Notes field takes ~25% of screen height
- [ ] Print button generates correct PDF
- [ ] Notes are NOT saved to database after printing
- [ ] Navigation from order detail works correctly
- [ ] Screen handles orders with no measurements gracefully

## Files Modified

### New Files
- `lib/features/orders/presentation/screens/orders/job_sheet_edit_screen.dart`

### Modified Files
- `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`
  - Added import for `JobSheetEditScreen`
  - Updated `_printJobSheet()` method to navigate to new screen

## Dependencies Used

All existing dependencies from `pubspec.yaml`:
- `flutter_hooks` - For state management hooks
- `hooks_riverpod` - For provider access
- Existing models and services

No new dependencies required.

---

**Implementation Date**: 2025-10-10
**Status**: ✅ Complete
**Tested**: Ready for user testing

