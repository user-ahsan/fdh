# FDH UI Visual Audit (section 14)

Rule: no element is added, removed, or reordered on any screen, except
where the user explicitly ordered it (WhatsApp button right of the name,
Add to Contacts in Order Details, reminder pills, language switch). The
work here only unifies the visual system around the same elements in
the same order: one colour system, one font system, spacing, and
hierarchy.

Screenshots: none could be taken in this environment. There is no
Android device and no live browser in this worker, and `flutter build
web` fails on the pre-existing drift `dart:ffi` issue, so no running
app could be screenshotted. This audit is a code level element
inventory, verified against `git diff` from base `bafed2a`: every
screen below lists its elements in order, and the diff was checked to
confirm that order did not change.

## The one colour system (also in lib/shared/constants/app_theme.dart)

| Token | Value | Used for |
|---|---|---|
| background | #F4F6F5 (light) / #141A1B (dark) | Every screen background |
| headerBackground | #FFFFFF / #1C2426 | Every AppBar, elevation 0, hairline divider |
| card | #FFFFFF / #232D2F | Every card |
| innerContainer | #E8EEEC / #2E3A3D | Every tinted panel, chip background, icon backdrop inside a card |
| primary (one accent) | #3E6D7E / #7FA8B8 dark | Buttons, links, selected states |
| success | #4E7D5B | Completed, paid |
| warning | #9A7422 | Due soon, pending |
| error | #9C4A44 | Overdue, failures |
| heading | #1E2A2E / #EDF2F2 dark | All headings |
| body | #33474C / #C3D0D3 dark | All body text |
| muted | #6B7F85 / #8FA3A8 dark | Secondary text |
| chartShades | #3E6D7E, #5E8A99, #82A7B4, #A7C2CC, #C9D9DE | All charts, one hue family, never a rainbow |
| whatsApp | #25D366 | WhatsApp glyph and button only, never a general accent |

Before: seed blue #1976D2 in ThemeData, bright green #4CAF50, orange
#FF9800, red #F44336 in UIConstants, rainbow chart colours (blue,
green, orange, purple, indigo, amber, teal, red) in the dashboards,
grey heading text on some screens, coloured headings on others, and ad
hoc font sizes. After: every screen resolves to the tokens above.

## The one font system (also in lib/shared/constants/app_theme.dart)

| Role | Size | Weight |
|---|---|---|
| display | 32 | w700 |
| headline | 24 | w700 |
| title | 20 | w700 |
| sectionHeading | 19 | w700 |
| bodyLarge | 17 | w400 |
| body | 15 | w400 |
| bodySmall | 13 | w400 |
| caption | 12 | w400 |
| dashboardNumber | 30 | w700 |

Latin text uses Roboto (system default). Urdu text uses Noto Nastaliq
Urdu, bundled at assets/fonts/NotoNastaliqUrdu.ttf and declared in
pubspec.yaml. Hint and placeholder text uses opacity 0.45, so
placeholders such as Advanced Amount read lighter than body text.

## Per screen element order (unchanged)

### Create Order (SharedOrderScreen, create mode)
Order: custom order number field, customer info, delivery date
selector, reminder toggle with pills, garment selection, measurements
(includes the new suit diagram inside the measurements card, above the
fields, as ordered in section 5), notes, attachments, payment, action
buttons. The custom order number field is kept exactly as it is. Its
removal is BLOCKED under section 14 until the user confirms which
instruction wins. Only colours, hint opacity, icon treatment, and type
changed.

### Edit Order (SharedOrderScreen, edit mode)
Same elements in the same order as Create Order, prefilled from the
order. Title changes to Edit Order, delete action in the AppBar.

### View Order (SharedOrderScreen, view mode)
Same elements in the same order, read-only. Save and Cancel are
replaced by one Edit Order button in the same place at the bottom,
which opens the same screen in edit mode.

### Order Details
Order: header, customer information, delivery date, reminder, garments,
measurements, notes, payment, attachments, sync status, print buttons.
Unchanged. Added where ordered, without moving anything: the WhatsApp
staged button and the Add to Contacts button in a row appended after
the phone field inside the customer card, and the WhatsApp icon in the
phone row now shows a menu instead of launching directly. The emoji
chat bubble is replaced by the drawn WhatsApp glyph in the same spot.

### Order History / Home tabs
Element order unchanged. Pull to refresh now shows a top centre pill
instead of a bottom SnackBar. No bottom sheet is shown.

### Analytics dashboard (both dashboard screens)
Element order unchanged. Rainbow colours replaced by the chart shades
and the semantic tokens, numbers enlarged to 30, small 11pt text raised
to 13pt. One pre-existing compile error was fixed in the orders
dashboard: `_buildPerformanceMetrics` was defined in
`_OrderStatisticsWidget` but called from `AnalyticsDashboardScreen`.
It now lives in `AnalyticsDashboardScreen` with its helpers, same
content, same position on screen.

### Settings
Existing sections unchanged in order: Account, Appearance, Date and
Time, Sync. Added where ordered: a Language section (English / Urdu
segmented switch) and a Reminders section (enable switch, 1d/3d/5d/7d
day chips, reminder time picker, test notification with health text).
Section headers now use the one heading colour instead of ad hoc blue.

### Measurements entry
Field order unchanged (Shirt fields then Pant/Trouser fields). The suit
diagram sits inside the measurements card above the fields and
highlights the part matching the focused field.

## Icon treatment (section 11)
Decorative containers around icons were removed in the owned files
(12 containers in the order screens and widgets, plus the notification
item circle), and the icons themselves are now 28pt instead of 20pt.
Functional button backgrounds (call button, dock centre button, swipe
backgrounds) were kept as buttons, with the icon enlarged inside them.

## Blocked under section 14
- Removing the custom order number field from Create Order: BLOCKED,
  it removes an element outright. Left exactly as it is.
- Making OrderDetailScreen delegate wholesale to SharedOrderScreen
  view mode: NOT DONE, it would remove the detail screen elements
  (print actions, status, sync card) and reorder the screen. View mode
  exists in SharedOrderScreen and is the canonical read-only order
  form; OrderDetailScreen keeps its own layout and its Edit action
  opens SharedOrderScreen in edit mode.
