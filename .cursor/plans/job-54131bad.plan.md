<!-- 54131bad-2033-4b78-9ac2-73e2be0aabc6 911e2ef0-10f5-41b7-8723-0d12a2246ec0 -->
# Job Sheet PDF – Logic and Layout Fix Plan

#### What’s wrong now

- Fixed header height is used for calculations even when the actual custom header is shorter/taller, skewing available space and scaling.
```53:57:lib/features/printing/domain/printers/job_sheet_printer.dart
final availableHeight =
    pageFormat.height - pageFormat.marginTop - pageFormat.marginBottom;
final headerHeight = _headerHeight(pageFormat);
final bodyHeight = availableHeight - headerHeight;
```

- Custom header computes a different height internally, causing the mismatch.
```218:239:lib/features/printing/domain/printers/job_sheet_printer.dart
final bytes = file.readAsBytesSync();
final image = img.decodeImage(bytes);
if (image != null) {
  final aspectRatio = image.width / image.height;
  final maxHeaderHeight = pageFormat.height * _pdfHeaderHeightPercent;
  final calculatedHeight = pageFormat.width / aspectRatio;
  final headerHeight = calculatedHeight > maxHeaderHeight
      ? maxHeaderHeight
      : calculatedHeight;
  return pw.SizedBox(
    width: pageFormat.width,
    height: headerHeight,
    child: pw.Center(
      child: pw.Image(
        pw.MemoryImage(bytes),
        fit: pw.BoxFit.contain,
        width: pageFormat.width,
        height: headerHeight,
      ),
    ),
  );
}
```

- Scaling relies on rough constants that don’t incorporate scale during estimation, so content can under/overflow.
```72:87:lib/features/printing/domain/printers/job_sheet_printer.dart
const double topInfoBase = 80;
final garmentsEstimate = _estimatePillsHeight(
  itemCount: order.garments.length,
  availableWidth: availableWrapWidth,
);
final measurementsEstimate = _estimatePillsHeight(
  itemCount: allMeasurements.length,
  availableWidth: availableWrapWidth,
);
const double gapsBetweenSections = 16 + 16;
final estimatedContent =
    topInfoBase +
    gapsBetweenSections +
    garmentsEstimate +
    measurementsEstimate;
```

- Watermark is placed in a zero-height container; it’s effectively a no-op and adds confusion.
```158:166:lib/features/printing/domain/printers/job_sheet_printer.dart
return pw.Container(
  alignment: pw.Alignment.center,
  height: 0,
  child: pw.Stack(
    children: [
      pw.Positioned(
        left: 0,
        right: 0,
```


#### Targeted fixes

1) Compute actual header height before layout and use it consistently

- Add a private helper that resolves the header widget and exact height: for SVG use max 20%, for raster compute width/aspect and clamp, for default header use 20%.
- Use that exact height both for `bodyHeight` math and when building the header widget.

2) Deterministic two-pass scale estimator

- Start with scale=1.0; estimate heights for top info, garments pills, and measurements pills where pill width/height and run spacing are multiplied by the current scale.
- Compute `desiredScale = clamp(maxContentHeight / estimatedHeight, minScale, 1)`; iterate once more using the new scale to converge. This makes estimation match actual rendering closely.
- Replace magic `topInfoBase` with a simple function that estimates from scaled text line heights and gaps (roughly 3 text lines plus labels and spacing).

3) Simplify constants and spacing

- Define `horizontalPadding = 24.0`, derive all wrap widths from it; derive gaps from scale (`s4/s6/s12/s16`).
- Keep `minNotesHeight = max(96, bodyHeight * 0.20)`.

4) Watermark cleanup

- Remove the zero-height watermark from the content flow for now (or render as a faint background later if needed). This avoids invisible-but-confusing layout effects.

#### Implementation outline

- Refactor `generate()` to:
  - Resolve header: `(widget, headerHeight)`.
  - Compute `availableWrapWidth` using the known padding.
  - Run two-pass estimator that respects scale, producing `scale` and `notesMin`.
  - Build the page using the resolved header and the final `scale`.
- Adjust `_buildPdfHeader` and `_buildShopHeader` to accept a `height` parameter (or build via the header resolver) so the visual height equals the computed one.
- Keep all logic inside `lib/features/printing/domain/printers/job_sheet_printer.dart`; no new dependencies.

#### Acceptance

- Header visual height equals reserved height (no extra whitespace, no unexpected shrink).
- Content never overflows; if content is heavy, font/spacing shrink uniformly down to the min scale (0.6) and notes still keep their minimum height.
- Garment and measurement pills wrap predictably; estimates match rendering within a few pixels on A4 and thermal.

### To-dos

- [ ] Introduce header resolver returning widget and exact height
- [ ] Use resolved height for bodyHeight and header build
- [ ] Implement two-pass, scale-aware content height estimator
- [ ] Centralize paddings/gaps; remove magic constants
- [ ] Remove zero-height watermark from layout