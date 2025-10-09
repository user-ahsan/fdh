<!-- 57db728f-7358-4856-be1c-a7e48734e723 bd2c801e-3919-4fd5-8b2c-61675bc80151 -->
# Fix Label Alignment in Editable Print Preview

## Problem

The table headers (QTY, ITEM NAME, RATE, SUBTOTAL) are misaligned with their corresponding data columns due to inconsistent padding structure between the header container and data row containers.

## Root Cause

Both header and rows have 16px horizontal padding, but applied to different container levels:

- Header: Padding on outer Container, outside SingleChildScrollView
- Rows: Padding on outer Container, outside SingleChildScrollView
- This creates a visual offset despite identical padding values

## Solution

### File: `lib/features/printing/presentation/editable_print_preview_screen.dart`

#### Change 1: Remove padding from header Container (line 261)

Replace:

```dart
return Container(
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  decoration: BoxDecoration(
```

With:

```dart
return Container(
  padding: const EdgeInsets.symmetric(vertical: 12),
  decoration: BoxDecoration(
```

#### Change 2: Add padding to header Row (after line 273)

Replace:

```dart
child: SizedBox(
  width: _getTableWidth(),
  child: Row(
    children: [
```

With:

```dart
child: Padding(
  padding: const EdgeInsets.symmetric(horizontal: 16),
  child: SizedBox(
    width: _getTableWidth(),
    child: Row(
      children: [
```

Add closing parenthesis for Padding widget before line 327.

#### Change 3: Remove padding from row Container (line 396)

Replace:

```dart
return Container(
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  decoration: BoxDecoration(
```

With:

```dart
return Container(
  padding: const EdgeInsets.symmetric(vertical: 8),
  decoration: BoxDecoration(
```

#### Change 4: Add padding to row Row (after line 406)

Replace:

```dart
child: SizedBox(
  width: _getTableWidth(),
  child: Row(
    children: [
```

With:

```dart
child: Padding(
  padding: const EdgeInsets.symmetric(horizontal: 16),
  child: SizedBox(
    width: _getTableWidth(),
    child: Row(
      children: [
```

Add closing parenthesis for Padding widget before line 551.

## Expected Outcome

- Perfect pixel-level alignment between headers and data columns
- RATE and SUBTOTAL headers will align precisely with their respective input fields
- Consistent visual structure across all table rows

### To-dos

- [ ] Update navigation from order screens to use EditablePrintPreviewScreen
- [ ] Make quantity editable and initialize advanced from order.paid
- [ ] Add editable quantity, move buttons to bottom, add Preview PDF navigation
- [ ] Implement PDF-to-image conversion and scaling for custom headers
- [ ] Use Consumer widgets and targeted state updates
- [ ] Add input validation and error handling