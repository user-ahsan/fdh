<!-- e5a88de2-9860-4fcd-ac82-3356daa8a218 73b90b54-c68a-4fe3-8ef7-29557d199bcf -->
# Job Sheet Layout Fixes

## Issues to Fix

1. Content leaking on right side of page
2. Font inconsistencies between info text and pills
3. Need 25% bottom space for handwritten notes
4. Remove "Created:" date but keep time
5. Remove "Customer Information" and "Delivery Information" headings

## Implementation

### File: `lib/features/printing/domain/printers/pdf_printer.dart`

**1. Fix right-side overflow (lines 177-178)**

- Increase right padding from 16 to 24 in the content Padding widget
- Change: `padding: const pw.EdgeInsets.only(left: 16, right: 16, top: 8)`
- To: `padding: const pw.EdgeInsets.only(left: 24, right: 24, top: 8)`

**2. Standardize font sizes to 11 (multiple sections)**

- Info sections (Order, Customer, Delivery): Change from fontSize 10 to 11
- Pills (Garments & Measurements): Keep fontSize at 10, change to 11
- Section headings: Keep at fontSize 12 bold

**3. Remove "Created:" date, keep time only (lines 558-561)**

- In `_buildOrderInfo()`, remove the "Created:" line completely
- Only show order number

**4. Remove "Customer Information" heading (lines 626-642)**

- In `_buildCustomerInfo()`, remove the heading and spacing
- Keep only the customer name and phone display without "Customer Information" title

**5. Remove "Delivery Information" heading (lines 645-660)**

- In `_buildDeliveryInfo()`, remove the heading and spacing  
- Keep only the delivery date display without "Delivery Information" title

**6. Add 25% bottom space for handwritten notes (lines 205-234)**

- Calculate 25% of page height: `final bottomNoteSpace = pageFormat.height * 0.25`
- Replace current Notes section with:
- Display order.notes if present (with "Notes:" label)
- Add `pw.SizedBox(height: bottomNoteSpace)` to reserve 25% space
- This creates blank space at bottom for handwritten notes after printing

**7. Reduce pill padding (lines 880-882, 945-947)**

- Change horizontal padding from 10 to 8
- Change vertical padding from 6 to 5
- This prevents pills from being too large compared to text

## Expected Results

- Content fits within page margins (no right-side overflow)
- Consistent 11pt font size across info text and pills
- Order info shows only order number (no created date/time)
- Clean layout without redundant section headings
- 25% bottom space reserved for handwritten notes after printing
- Order notes displayed in dedicated section above the blank space

### To-dos

- [ ] Increase right padding from 16 to 24 to prevent content overflow
- [ ] Change all info text and pills to fontSize 11 for consistency
- [ ] Remove 'Created:' line from order info section
- [ ] Remove 'Customer Information' and 'Delivery Information' headings
- [ ] Replace notes section with order notes display and 25% blank space for handwriting
- [ ] Reduce pill padding (horizontal 10→8, vertical 6→5)