<!-- 1d0ae874-1f6a-4129-bfcb-01daa3b249c0 7fbb63a1-677c-41a6-8fb4-6f0381ba0845 -->
# Customizable PDF Header System

## Feature Requirements Document

### 1. Overview

Build a comprehensive header customization system allowing users to design custom headers for printed receipts/invoices with:

- Drag-and-drop grid-based layout (12-column responsive grid)
- Support for business fields (name, address, phone, NTN) and custom text fields
- Logo placement (SVG and PNG support)
- Live preview matching final PDF output
- Per-user account configuration synced to Supabase
- Support for multiple paper sizes (A4, A5, custom)

### 2. Data Model

#### HeaderTemplate Model (`lib/shared/models/header_template.dart`)

```dart
class HeaderTemplate {
  final String id;
  final String name;
  final bool isDefault;
  final List<HeaderCell> cells;
  final double heightMm; // header height in mm
  final DateTime createdAt;
  final DateTime updatedAt;
  final String syncStatus; // 'pending', 'synced', 'error'
  final String? remoteId; // Supabase ID
  final bool deleted;
}

class HeaderCell {
  final String id;
  final String templateId; // FK to HeaderTemplate
  final HeaderCellType type; // text, businessField, logo
  final double x; // X coordinate in mm (0-based from left)
  final double y; // Y coordinate in mm (0-based from top)
  final double width; // Width in mm
  final double height; // Height in mm
  final String? content; // for text/businessField (custom text or field key)
  final String? businessFieldKey; // 'businessName', 'businessAddress', etc.
  final String textAlign; // 'left', 'center', 'right'
  final double fontSize;
  final bool bold;
  final bool italic;
  final String? backgroundColor; // Hex color #RRGGBB
  final String? textColor; // Hex color #RRGGBB
  final String? borderColor; // Hex color #RRGGBB
  final double borderWidth;
  final bool borderTop;
  final bool borderRight;
  final bool borderBottom;
  final bool borderLeft;
  final VisibilityCondition? visibilityCondition;
  final DateTime createdAt;
  final DateTime updatedAt;
}

enum HeaderCellType { text, businessField, logo }

class VisibilityCondition {
  final String type; // 'orderStatus', 'paymentStatus', etc.
  final String operator; // 'equals', 'greaterThan', 'lessThan', 'exists'
  final String? value; // comparison value
}
```

#### Storage Architecture (Dual Persistence)

**Local Storage (Drift Database):**

- Create tables: `header_templates` and `header_cells`
- Store all templates and cells locally for offline access
- Primary source of truth for UI
- Full CRUD operations via DAO

**Remote Storage (Supabase):**

- Tables: `header_templates` (with owner FK to users) and `header_cells`
- Automatic sync on create/update/delete
- Conflict resolution: server wins on pull, local changes push with retry
- Sync status tracking per template

**Drift Tables** (`lib/features/orders/data/db/drift_tables.dart`):

```dart
@DataClassName('HeaderTemplateEntity')
class HeaderTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  RealColumn get heightMm => real()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  TextColumn get remoteId => text().nullable()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('HeaderCellEntity')
class HeaderCells extends Table {
  TextColumn get id => text()();
  TextColumn get templateId => text().references(HeaderTemplates, #id, onDelete: KeyAction.cascade)();
  TextColumn get type => text()(); // 'text', 'businessField', 'logo'
  RealColumn get x => real()();
  RealColumn get y => real()();
  RealColumn get width => real()();
  RealColumn get height => real()();
  TextColumn get content => text().nullable()();
  TextColumn get businessFieldKey => text().nullable()();
  TextColumn get textAlign => text().withDefault(const Constant('left'))();
  RealColumn get fontSize => real().withDefault(const Constant(14.0))();
  BoolColumn get bold => boolean().withDefault(const Constant(false))();
  BoolColumn get italic => boolean().withDefault(const Constant(false))();
  TextColumn get backgroundColor => text().nullable()();
  TextColumn get textColor => text().nullable()();
  TextColumn get borderColor => text().nullable()();
  RealColumn get borderWidth => real().withDefault(const Constant(0.0))();
  BoolColumn get borderTop => boolean().withDefault(const Constant(false))();
  BoolColumn get borderRight => boolean().withDefault(const Constant(false))();
  BoolColumn get borderBottom => boolean().withDefault(const Constant(false))();
  BoolColumn get borderLeft => boolean().withDefault(const Constant(false))();
  TextColumn get visibilityCondition => text().nullable()(); // JSON string
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  
  @override
  Set<Column> get primaryKey => {id};
}
```

### 3. Header Editor Screen

#### Location: `lib/features/orders/presentation/screens/settings/header_editor_screen.dart`

**Features:**

- **Template Manager**: List, create, duplicate, delete, set default templates
- **Canvas Area**: Visual coordinate-based layout with drag-drop cells
- **Toolbar**: Comprehensive tools for adding and styling elements
- **Cell Palette**: Quick-add buttons (Business Field, Custom Text, Logo, Line, Shape)
- **Live Preview**: Side-by-side real-time PDF rendering (horizontal orientation)
- **Paper Size Selector**: A4 / A5 / Thermal (80mm) / Custom dimensions
- **Properties Panel**: Detailed cell editing (position, size, style, conditions)
- **Grid Overlay**: Toggle grid, snap-to-grid, rulers with measurements
- **Zoom Controls**: Zoom in/out canvas (50%-200%)
- **Undo/Redo**: Full history stack for changes
- **Template Format Presets**: Professional, Minimal, Classic, Modern
- **Mobile & Desktop**: Responsive layout optimized for desktop, functional on mobile

**Desktop Layout (Horizontal Orientation):**

```
┌────────────────────────────────────────────────────────────────────┐
│ ☰ [Templates ▼: My Template]  [Duplicate] [Delete]  [Save] [×]   │
├────────────────────────────────────────────────────────────────────┤
│ 🎨 Toolbar                                                         │
│ [+ Text] [+ Field] [+ Logo] [+ Line] | Paper: [A4 ▼] Zoom: [100%] │
│ [Grid] [Snap] [Rulers] | [Undo] [Redo] | Preset: [Professional ▼]│
├──────────────────────────────────┬─────────────────────────────────┤
│                                  │                                 │
│          Canvas Editor           │       Live Preview              │
│   (Horizontal A4 Orientation)    │   (Horizontal PDF Render)       │
│   ┌──────────────────────────┐   │   ┌─────────────────────────┐   │
│   │  [Logo]      Business    │   │   │  [Actual Logo]          │   │
│   │              Name        │   │   │  DulhaHouse             │   │
│   │  Phone: xxx  Address:    │   │   │  Phone: +92-xxx...      │   │
│   │              xxxx        │   │   │  Address: Street...     │   │
│   │                          │   │   │                         │   │
│   │  X: 0mm, Y: 0mm          │   │   │  (Real-time preview)    │   │
│   └──────────────────────────┘   │   └─────────────────────────┘   │
│   Drag cells freely               │   Updates as you edit           │
│   Resize with handles             │   Shows actual PDF output       │
│                                  │                                 │
├──────────────────────────────────┴─────────────────────────────────┤
│ 📝 Properties Panel (Selected Cell)                                │
│ ┌──────────────────────────────────────────────────────────────┐   │
│ │ Type: [Business Field ▼]  Field: [Business Name ▼]          │   │
│ │ Position: X [20]mm Y [10]mm  |  Size: W [80]mm H [15]mm     │   │
│ │ Font: [Roboto ▼] Size: [16]pt  [B] [I] [U]                  │   │
│ │ Align: [◧Left] [▭Center] [Right◨]  |  V-Align: [Top▴▭Bot▾] │   │
│ │ Text Color: [⬛ #000000]  BG: [⬜ #FFFFFF]  Border: [⬛ #000]  │   │
│ │ Border: [☑Top] [☑Right] [☑Bottom] [☑Left]  Width: [1]pt     │   │
│ │ Padding: T[2] R[4] B[2] L[4]mm  |  Opacity: [100]%           │   │
│ │ Conditional: [☐ Show only if...] ▼                           │   │
│ │ Z-Index (Layer): [1] ▲▼  |  [Duplicate Cell] [Delete Cell]  │   │
│ └──────────────────────────────────────────────────────────────┘   │
└────────────────────────────────────────────────────────────────────┘
```

**Mobile Layout (Simplified):**

```
┌─────────────────────────────────┐
│ [< Back]  My Template    [Save] │
├─────────────────────────────────┤
│ [+ Add Cell ▼] [Grid] [Preview] │
├─────────────────────────────────┤
│                                 │
│    Canvas (Full Width)          │
│    Scrollable Horizontal        │
│    ┌───────────────────────┐    │
│    │ [Logo]   Business     │    │
│    │          Name         │    │
│    │ Touch & Drag cells    │    │
│    └───────────────────────┘    │
│                                 │
├─────────────────────────────────┤
│ [Tap cell to edit properties]  │
└─────────────────────────────────┘
```

**Template Management Screen:**

Location: `lib/features/orders/presentation/screens/settings/header_templates_screen.dart`

```
┌─────────────────────────────────────┐
│ [< Back]  Header Templates  [+ New] │
├─────────────────────────────────────┤
│ Default Template:                   │
│ ┌─────────────────────────────────┐ │
│ │ ✓ Professional Invoice          │ │
│ │   Preview: [thumbnail]          │ │
│ │   Modified: 2 days ago          │ │
│ │   [Edit] [Duplicate] [Set Default]│
│ └─────────────────────────────────┘ │
│                                     │
│ Other Templates:                    │
│ ┌─────────────────────────────────┐ │
│ │ ○ Minimal Receipt               │ │
│ │   Preview: [thumbnail]          │ │
│ │   [Edit] [Duplicate] [Delete]   │ │
│ └─────────────────────────────────┘ │
│ ┌─────────────────────────────────┐ │
│ │ ○ Customer Copy                 │ │
│ │   Preview: [thumbnail]          │ │
│ │   [Edit] [Duplicate] [Delete]   │ │
│ └─────────────────────────────────┘ │
│                                     │
│ Format Presets (Quick Start):      │
│ [Professional] [Minimal] [Classic]  │
│ [Modern] [Elegant] [Bold]           │
└─────────────────────────────────────┘
```

### 4. Canvas Implementation

#### Grid System

- 12-column grid (like Bootstrap)
- Each cell occupies `gridColumn` to `gridColumn + columnSpan`
- Rows auto-generated based on cell positions
- Cells snap to grid on drag/drop
- Responsive: scale down on mobile, full width on desktop

#### Drag & Drop (`lib/features/orders/presentation/widgets/header_canvas_widget.dart`)

- Use Flutter's `Draggable` and `DragTarget`
- Visual feedback during drag (ghost cell, drop zones highlighted)
- Prevent overlapping cells (detect collision before drop)
- Resize handles on selected cell (adjust columnSpan/rowSpan)

#### Cell Widgets

- `HeaderCellWidget`: Renders individual cell in canvas
- `HeaderCellEditor`: Dialog/bottom sheet for editing cell properties
- `BusinessFieldPicker`: Dropdown to select business field
- `LogoUploadWidget`: Upload and preview logo

### 5. PDF Integration

#### Modify `pdf_printer.dart`

- Replace hardcoded `_buildHeader()` with `_buildCustomHeader(HeaderConfiguration config)`
- Convert grid coordinates to PDF points
- Render each cell based on type:
  - **Text/BusinessField**: Use `pw.Text()` with alignment, font size
  - **Logo**: Load image (SVG with `pw.SvgImage.asset()`, PNG with `pw.MemoryImage()`)
- Handle different paper sizes dynamically
- Fallback to default header if no config exists

#### Logo Handling

- **Local**: Load from file path (existing `businessLogo` in SettingsService)
- **Remote**: Upload to Supabase Storage bucket `header-logos/`
- **Format Detection**: Check extension (.svg, .png, .jpg)
- **SVG**: Convert using `flutter_svg` or embed as asset
- **PNG/JPG**: Load as `Uint8List`, use `pw.MemoryImage()`

### 6. Live Preview Rendering

#### `HeaderPreviewWidget` (`lib/features/orders/presentation/widgets/header_preview_widget.dart`)

- Mirror PDF rendering logic in Flutter widgets
- Use `CustomPaint` or `Container` grid to show exact layout
- Display placeholder text for business fields
- Show actual logo image
- Update in real-time as cells are edited

### 7. Logo Upload & Storage

#### Upload Flow

1. User taps "Add Logo" in canvas
2. Pick image using `image_picker` package (already in pubspec)
3. Validate format (SVG/PNG/JPG)
4. Upload to Supabase Storage: `header-logos/{userId}/{filename}`
5. Store public URL in `HeaderCell.content`
6. Fallback to local path if upload fails

#### Storage Service Enhancement

- Add `uploadHeaderLogo(File file)` method to existing storage service
- Handle SVG and raster images separately
- Generate thumbnail for large images

### 8. Settings Integration

#### Add to Settings Screen

- New tile: "Customize Receipt Header"
- Navigates to `HeaderEditorScreen`
- Show preview thumbnail of current header

### 9. Paper Size Support

#### Paper Size Model

```dart
enum PaperSize { a4, a5, custom }

class CustomPaperSize {
  final double widthMm;
  final double heightMm;
}
```

#### Canvas Scaling

- Scale canvas to match paper aspect ratio
- A4: 210mm × 297mm
- A5: 148mm × 210mm  
- Custom: User-defined
- Header height adjusts automatically based on cell positions

### 10. Implementation Files

**New Files to Create:**

1. `lib/shared/models/header_configuration.dart` - Data models
2. `lib/features/orders/presentation/screens/settings/header_editor_screen.dart` - Main editor
3. `lib/features/orders/presentation/widgets/header_canvas_widget.dart` - Drag-drop canvas
4. `lib/features/orders/presentation/widgets/header_cell_widget.dart` - Cell rendering
5. `lib/features/orders/presentation/widgets/header_preview_widget.dart` - Live preview
6. `lib/features/orders/presentation/widgets/header_cell_editor.dart` - Cell properties editor
7. `lib/shared/services/header_service.dart` - Business logic for header management

**Files to Modify:**

1. `lib/shared/services/core/settings_service.dart` - Add header config storage
2. `lib/features/printing/domain/printers/pdf_printer.dart` - Use custom header
3. `lib/features/orders/presentation/screens/settings/settings_screen.dart` - Add navigation

### 11. Key Technical Decisions

**Grid System:**

- 12-column grid provides flexibility while remaining simple
- Each column = (canvas width / 12)
- Row height = configurable (default 30px in editor, 8mm in PDF)

**Collision Detection:**

- Before dropping cell, check if target area overlaps existing cells
- Show visual feedback (red overlay) if collision detected
- Auto-suggest nearest free position

**Mobile UX:**

- Large touch targets (min 48px)
- Bottom sheet for cell editing (easier than dialog on mobile)
- Pinch-to-zoom canvas (optional enhancement)
- Scrollable canvas if content exceeds screen

**Desktop UX:**

- Mouse hover effects on cells
- Right-click context menu (delete, duplicate, edit)
- Keyboard shortcuts (Delete key, Cmd+C/V for copy/paste)

**SVG Support:**

- Use `flutter_svg` for app rendering
- For PDF: convert SVG to raster or use pdf package's SVG support
- Fallback: pre-convert SVG to PNG if pdf package doesn't support it

**Data Validation:**

- Ensure cells don't exceed 12 columns
- Prevent negative positions
- Validate font size (8-72pt)
- Check logo file size (max 5MB)

### 12. User Flow

1. User navigates to Settings → "Customize Receipt Header"
2. Opens Header Editor with default/existing configuration
3. Taps "+ Add Cell" → Selects type (Business Field / Custom Text / Logo)
4. Cell appears in canvas at default position
5. User drags cell to desired position (snaps to grid)
6. User taps cell → Edit properties (content, size, alignment, styling)
7. Live preview updates in real-time
8. User taps "Save" → Configuration saved and synced
9. Next time user prints receipt → Custom header appears

### 13. Edge Cases & Error Handling

- **No header configured**: Use fallback default header
- **Logo missing**: Show placeholder or skip logo cell
- **Invalid grid positions**: Auto-correct on load
- **Sync failure**: Save locally, retry on next sync
- **Large headers**: Warn if header exceeds 30% of page height
- **Empty cells**: Allow but show dotted border in editor
- **Overlapping cells**: Prevent during drag, fix on load if data corrupted

### 14. Multiple Templates Support

**Template Management:**

- User can create multiple header templates per account
- Each template has: name, isDefault flag, list of cells
- Settings shows template list with preview thumbnails
- User selects active template before printing

**Template Selector in Print Dialog:**

- Dropdown to choose header template when printing
- Preview selected template
- Option to set as default

**Data Model Extension:**

```dart
class HeaderTemplate {
  final String id;
  final String name;
  final bool isDefault;
  final List<HeaderCell> cells;
  final double height;
  final DateTime createdAt;
  final DateTime updatedAt;
}
```

**Storage:**

- Store as array in SettingsService: `List<HeaderTemplate>`
- Sync to Supabase `user_settings.header_templates` jsonb array column

### 15. Conditional Fields

**Visibility Rules:**

- Each cell has optional `visibilityCondition` property
- Conditions based on order data: status, payment status, garment count
- Examples:
  - Show "PAID" stamp only if order fully paid
  - Show urgency indicator if delivery within 3 days
  - Show note section only if notes exist

**Condition Types:**

```dart
class VisibilityCondition {
  final ConditionType type; // orderStatus, paymentStatus, dateRange, hasNotes
  final String? value; // comparison value
  final ConditionOperator operator; // equals, greaterThan, lessThan, exists
}

enum ConditionType { orderStatus, paymentStatus, deliveryDateRange, hasNotes, garmentCount }
enum ConditionOperator { equals, notEquals, greaterThan, lessThan, exists, notExists }
```

**Editor UI:**

- "Conditional Display" toggle in cell editor
- Simple rule builder: "Show this cell when [condition]"
- Preview mode to test different order scenarios

### 16. Cell Styling (Colors & Borders)

**Style Properties in HeaderCell:**

```dart
class HeaderCell {
  // ... existing properties
  final Color? backgroundColor;
  final Color? textColor;
  final BorderStyle borderStyle;
  final Color? borderColor;
  final double borderWidth;
}

class BorderStyle {
  final bool top;
  final bool right;
  final bool bottom;
  final bool left;
}
```

**Style Editor:**

- Color pickers for background and text
- Border toggle buttons (top/right/bottom/left)
- Border width slider
- Live preview updates

**PDF Rendering:**

- Use `pw.Container` with decoration for background/borders
- Apply colors using PdfColor conversions

### 17. Future Enhancements (Out of Scope)

- QR code cell type
- Import/export header configurations
- Header marketplace (share templates)
- Advanced gradients and shadows

---

## Implementation Plan

### Phase 1: Data Model & Storage (Foundation)

- Create `HeaderConfiguration` and `HeaderCell` models
- Add storage methods to `SettingsService`
- Add Supabase sync for header config
- Write serialization/deserialization logic

### Phase 2: PDF Integration (Core Feature)

- Modify `pdf_printer.dart` to accept header config
- Implement grid-to-PDF coordinate conversion
- Add logo loading (SVG and PNG)
- Test with different paper sizes

### Phase 3: Header Editor Screen (UI Foundation)

- Create basic `HeaderEditorScreen` scaffold
- Implement grid layout system
- Add paper size selector
- Create "Add Cell" functionality

### Phase 4: Drag & Drop Canvas (Interactive)

- Implement `HeaderCanvasWidget` with draggable cells
- Add grid snapping logic
- Implement collision detection
- Add resize handles

### Phase 5: Cell Editing (Content Management)

- Create `HeaderCellEditor` dialog
- Implement business field picker
- Add text input for custom fields
- Add styling controls (font size, alignment, bold)

### Phase 6: Live Preview (Feedback)

- Build `HeaderPreviewWidget`
- Mirror PDF rendering in Flutter
- Connect to canvas state (real-time updates)

### Phase 7: Logo Upload (Media)

- Add logo upload button
- Implement Supabase Storage upload
- Handle SVG/PNG detection
- Show logo in canvas and preview

### Phase 8: Settings Integration (Navigation)

- Add header editor tile to Settings screen
- Show header preview thumbnail
- Add navigation route

### Phase 9: Polish & Testing (Quality)

- Mobile responsive testing
- Desktop testing
- Edge case handling
- Error messages and validation
- Performance optimization

### To-dos

- [ ] Create HeaderConfiguration and HeaderCell data models with JSON serialization
- [ ] Extend SettingsService to store and sync header configuration
- [ ] Modify pdf_printer.dart to render custom headers with grid-based layout
- [ ] Implement SVG and PNG logo loading in PDF generation
- [ ] Create HeaderEditorScreen with basic layout and paper size selector
- [ ] Build HeaderCanvasWidget with 12-column grid and drag-drop functionality
- [ ] Implement HeaderCellWidget with resize handles and selection states
- [ ] Create HeaderCellEditor for editing cell properties and content
- [ ] Build HeaderPreviewWidget showing real-time PDF render preview
- [ ] Implement logo upload to Supabase Storage with SVG/PNG support
- [ ] Add header customization navigation to Settings screen
- [ ] Test on mobile and desktop, handle edge cases, add validation