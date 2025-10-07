# DulhaHouse Order Management — Product Requirements Document (PRD)

**Version:** 1.0  
**Author:** Assistant for Ahsan  
**Date:** 2025-09-15

---

## 1. Executive summary

DulhaHouse Order Management (DH-OMS) is an offline-first, cross-platform Flutter application that lets a single admin create, track, print, and complete tailoring orders for a dulha house (bridal/groom tailoring shop). It stores all data locally on-device (desktop/mobile) for immediate responsiveness and reliability, and synchronizes with a Supabase backend when connectivity is available. The app produces two printable templates: a customer receipt (no measurements) and a tailor job-sheet (full measurements).

**Primary goals:**
- Enable immediate order capture and local persistence even when offline.
- Provide dependable printing workflows for both customers and tailors.
- Maintain eventual consistency with a Supabase backend (single admin account).
- Keep UI simple for fast shop-floor use (quick order entry, visible sync status, fast printing).

**Target platforms:** Android, iOS, Windows, macOS, Linux, tablets.

---

## 2. Scope (what's in / out)

### In scope (MVP)
- Single admin authentication via Supabase (email/password or magic link).
- Local SQLite database (Drift recommended) for orders, garments, attachments, and sync logs.
- Create / edit orders with customer info, multiple garments, measurements per garment, received/delivery dates, notes, and optional photos.
- Scrollable home view listing current (active) orders and quick actions (mark complete, print customer, print tailor sheet).
- Side panel / drawer with order history (search, filter), sync status, export (JSON/CSV), and settings.
- Offline-first operation with a robust sync queue and retry/backoff to Supabase.
- Printing to PDF and native print dialog (customer & tailor templates).
- Order numbering scheme local + server reconciliation.

### Out of scope (Phase 1)
- Multi-user roles or RBAC beyond single admin.
- SMS gateway integration or automated customer notifications.
- Multi-device real-time conflict resolution UI (basic LWW merge only).
- Thermal printer drivers and low-level ESC/POS tuning (optional later).

---

## 3. Personas & user needs

### Primary persona: Shop Admin (owner/operator)
- **Profile:** 25–55, runs a tailoring/dulha shop, uses phone/tablet/PC for order entry, values speed and reliability.
- **Needs:** Fast order entry, clear delivery dates, printable receipts for customers and job-sheets for tailors, reliable local storage (internet often unreliable), minimal configuration.

### Secondary persona: Tailor (informal)
- **Profile:** Works at the shop; receives printed job-sheets. Rarely uses the app directly in Phase 1.
- **Needs:** Clear measurements and order reference, minimal paper clutter.

---

## 4. Goals & success metrics

### Goals
1. Capture orders quickly and reliably, even offline.
2. Provide two printable templates matching shop workflows.
3. Ensure >99% local-save reliability and >95% eventual sync success under typical network conditions.
4. Make admin tasks (search, filter, print, mark-complete) accessible within 2 taps.

### Success metrics
- Time to save an order locally: &lt;500ms on typical devices.
- % of orders saved locally when offline: 100% (target).
- % of orders successfully synced within 24 hours of connectivity: ≥95%.
- User error rate on order creation (validation failures due to UI confusion): &lt;2% after first-week use.
- Print success (PDF generation & print dialog open): ≥98% across devices.

---

## 5. Detailed features & requirements

### 5.1 Authentication
- Single admin user.  
- Use Supabase Auth for sign-in. Store `uid` locally.  
- No role management in MVP.
- Requirements: login, logout, session persistence, timeout configurable in settings.

### 5.2 Home — Current Orders
- Scrollable list of active orders.
- Each order card shows: order number, customer name, phone, delivery date, badge for `sync_status` (pending/syncing/synced/failed), and quick actions (print customer, print tailor, mark complete).
- Search by name/phone/order number; filter by delivery date range and status.

### 5.3 Side Panel / Drawer
- Access to Order History (paginated), Filters, Export (JSON / CSV), Sync Diagnostics (retry queue view), Settings (sync frequency, backup), About.

### 5.4 Order Create / Edit flow
**Fields:**
- Customer name (required)  
- Phone (required, validated)  
- Address (optional)  
- Garments: selectable list (sherwani, waistcoat, shirt, trouser, coat, other). Can choose multiple; each garment is a row with quantity and a measurement block.  
- Measurements per garment follow structured fields (see Data Model).  
- Order received date (default = today/time)  
- Delivery date (required)  
- Notes (optional)  
- Attach images (optional) — photos saved locally; uploaded on sync.

**Actions:** Save; Save & Print (Customer); Save & Print (Tailor); Save & Print Both.

**Validation rules:**
- Name & phone required. Phone regex validated.
- Delivery date must be ≥ order_received_date.
- At least one garment selected.

### 5.5 Printing
**Customer Receipt** (compact): shop name/logo, order number, customer name, phone, address (if provided), delivery date, optional note. *Do not include measurements.*

**Tailor Job-sheet** (detailed): order number, customer name, phone, address, garment list with full measurements per garment, quantity, notes. Include space for tailor initials/signature.

**Implementation:** generate PDF with `package:pdf`, show print preview (optional), then open native print dialog via `printing` package. Provide option to save PDF locally.

### 5.6 Order numbering
- Format: `DHH-YYYYMMDD-XXX` (XXX — per-day 3-digit sequential number). Example: `DHH-20250915-001`.
- Local per-day counter stored persistently; server reconciles duplicates by appending remote suffix if needed.

### 5.7 Offline-first & Sync
- All writes are local-first; UI must appear instant.  
- `sync_status` states: `pending`, `syncing`, `synced`, `failed`.
- Background sync worker polls pending items and uploads to Supabase with exponential backoff on failure.  
- Attachments upload after order is synced; maintain per-attachment `uploaded` flag.
- Conflict resolution: Last-write-wins based on `updated_at` timestamp.
- Provide manual Retry/Force-Sync button per-order and global Retry for queue.

### 5.8 Local export / backup
- Export all orders as JSON or CSV.  
- Manual import (JSON) for restore.  
- Option to backup local DB to file (user-initiated) and share via `share_plus`.

### 5.9 Settings
- Supabase connection info (read-only for admin), sync interval, retry policy thresholds, theme (light/dark), data export/import, clear local DB (danger action), app version.

---

## 6. User stories & acceptance criteria

### US-01: Save order offline
**As** a shop admin, **I want** to create and save an order with at least one garment when offline, **so that** I don’t lose orders during network outage.

- **AC-01:** Save action returns success instantly and adds order to the `Current Orders` list with `sync_status = pending`.
- **AC-02:** Order visible when app restarts (persisted locally).

### US-02: Print customer receipt
**As** admin, **I want** to print a customer receipt that omits measurements, **so that** customers don't see measurement details.

- **AC-01:** PDF generated contains only allowed fields (name, phone, address, delivery date, order number).
- **AC-02:** Native print dialog opens and PDF can be printed or saved.

### US-03: Print tailor job-sheet
**As** admin, **I want** to print a job-sheet containing measurements and notes for the tailor.

- **AC-01:** PDF includes all garment measurements, customer contact, order number.
- **AC-02:** Print succeeds via native dialog.

### US-04: Order synchronization
**As** admin, **I want** the app to sync pending orders automatically when online, **so that** a backup exists on Supabase.

- **AC-01:** Orders created offline are uploaded to Supabase within expected retry/backoff window once network is available.
- **AC-02:** `sync_status` toggles from `pending` → `syncing` → `synced` (or `failed`) and user-visible statuses are accurate.

### US-05: Mark order complete
**As** admin, **I want** to mark an order as completed, **so that** it no longer appears in Current Orders.

- **AC-01:** Completed orders are removed from active list and appear in Order History with `status = completed`.
- **AC-02:** Completion event is queued for sync with server.

---

## 7. UX & UI notes (wireframes / layout)

### Layout principles
- Fast-access main screen: only active orders, large tap targets, visible print button.
- Minimal typing: prefill common fields where possible, use dropdowns for garments.
- Measurement forms are compact: group by garment and allow toggling between garments.

### Key screens (short descriptions)
1. **Login** — email + magic link or password. Minimal onboarding hint.
2. **Home (Current Orders)** — top search/filter, list of order cards, floating action button (new order).
3. **Order Form** — stepper or single-scroll form: customer block → garments → dates → notes → actions.
4. **Order Detail** — full view with print and complete actions and sync log.
5. **History (side panel)** — filters and export.

(Designer-friendly wireframe sketches can be provided as next step.)

---

## 8. Data model (canonical)

### Orders (example fields)
- `id` (uuid local)  
- `order_number` (string)  
- `customer_name`, `phone`, `address`  
- `order_received_at`, `delivery_date`  
- `status` (active/completed/cancelled)  
- `garments` (list of garment records)  
- `notes`, `attachments`  
- `created_at`, `updated_at`  
- `sync_status` (pending/syncing/synced/failed)  
- `remote_id` (server uuid)

### Garment record
- `id` (uuid), `order_id`, `type`, `quantity`, `measurements` (JSON), `notes`

### Measurements (examples)
**Shirt/Sherwani/Coat**: chest, waist, shoulder, arm_length, neck, length, etc.  
**Trouser**: waist, thigh, length, bottom_round, knee_width, etc.

(JSON measurement objects provide schema flexibility and extensibility.)

---

## 9. API / Supabase contract (server side)

**Table `orders`** (Postgres / Supabase) — columns mirror local model: `id` (uuid primary), `local_id` (text), `order_number`, `customer_name`, `phone`, `address`, `garments` (jsonb), `order_received_at`, `delivery_date`, `status`, `notes`, `attachments` (jsonb), `created_at`, `updated_at`, `owner` (uid/email).

**Key endpoints / RPCs**
- `POST /orders` — create order (payload includes `local_id`).  
- `PUT /orders/:id` — update order (server-side timestamp used for merging).  
- `GET /orders?local_id=...` — query by local id for id mapping.  
- `POST /attachments/upload` — signed upload URLs or direct file upload if needed.

**Security**: Use RLS policies so only the admin user (by uid) can insert/update their rows. Use `local_id` deduplication logic server-side.

---

## 10. Technical architecture & stack

- **Frontend:** Flutter (single codebase for mobile & desktop).  
- **State management:** Riverpod (recommended) or Bloc.  
- **Local DB:** Drift (SQLite) — provides strong typing and migrations.  
- **Backend:** Supabase (Postgres + Auth + Storage).  
- **Printing/PDF:** `package:pdf`, `printing`.  
- **Connectivity & Background:** `connectivity_plus`, `workmanager` (Android) / appropriate iOS background patterns, desktop scheduling approaches.  
- **Auth & network:** `supabase_flutter`.  
- **Other packages:** `uuid`, `path_provider`, `image_picker` / `file_picker`, `share_plus`.

---

## 11. Non-functional requirements (NFRs)

- **Performance:** Save latencies &lt;500ms on mid-range devices.  
- **Availability:** Local app should function 100% offline for reads/writes.  
- **Reliability:** Sync retry logic with exponential backoff; retain local changes until confirmed.  
- **Security:** TLS for remote connections; RLS on server; avoid storing full keys in the client (use anon key with RLS).  
- **Privacy:** Measurements treated as sensitive; tailor job-sheets printed only on admin action.

---

## 12. Deployment & distribution

- Mobile: Publish to Google Play & Apple App Store (optional for shop). For internal use, use app bundles or TestFlight as needed.  
- Desktop: Provide platform builds (Windows MSI / EXE, macOS DMG / PKG, Linux AppImage / DEB). Consider distribution via GitHub Releases or internal share.

---

## 13. Testing & QA

- Unit tests for validation, order-number generator, sync logic.  
- Integration tests for local DB + sync (simulate offline/online).  
- Manual QA scenarios: save offline, save & print, attachments upload, sync failures & retries, order conflicts.  
- Cross-device print tests (Android/iOS/Windows/macOS) for PDF rendering.

---

## 14. Launch checklist (MVP)

1. Local DB CRUD — validated.  
2. Order create form with validation.  
3. PDF templates (customer & tailor) generated and print tested.  
4. Supabase: Auth + Orders table + RLS policies set.  
5. Sync worker implemented with retry/backoff.  
6. Export/import implemented for backups.  
7. Basic analytics (orders/day) dashboard / metrics integration (optional).  
8. End-to-end manual QA completed.

---

## 15. Roadmap & milestones (suggested)

**Phase 1 — 4 weeks (MVP)**
- Week 1: Project bootstrapping (Flutter app skeleton, Supabase schema, auth).  
- Week 2: Local DB + Order create/edit UI + order list UI.  
- Week 3: PDF templates & print flow + order numbering.  
- Week 4: Sync service + connectivity handling + export/import + QA.

**Phase 2 — 2–4 weeks**
- Background sync reliability, attachments upload, manual sync UI, improved conflict handling.

**Phase 3 — 2–4 weeks**
- Thermal printer support, SMS reminders, simple analytics, multi-device UX.

---

## 16. Risks & mitigations

- **Risk:** Network flakiness causing long sync delays.  
  **Mitigation:** Robust retry/backoff, visible sync status, manual retry.

- **Risk:** Order number collisions after multi-device usage.  
  **Mitigation:** Local per-day sequences + server reconciliation and suffixing.

- **Risk:** Printing inconsistencies on different OS/printers.  
  **Mitigation:** Use PDF generation for deterministic output; test on target printers.

- **Risk:** Data loss due to device failure.  
  **Mitigation:** Encourage regular backups/export; prompt manual backups and automatic periodic reminders.

---

## 17. Acceptance criteria & sign-off

The product will be accepted when:
1. Admin can create/edit an order locally while offline and the order persists after app restart.  
2. Admin can generate and print a customer receipt (without measurements) and a tailor job-sheet (with measurements).  
3. Orders sync to Supabase with remapping of `local_id` to `remote_id` and `sync_status` updates.  
4. Order list UI correctly filters active/completed orders.  
5. Export and import functions succeed for a dataset of at least 10,000 orders (performance test optional later).

---

## 18. Appendix

### Example order JSON (for API payload)
```
{
  "local_id": "c8f8f2b6-1234-4d1a-8c9a-abc123",
  "order_number": "DHH-20250915-001",
  "customer_name": "Ali Khan",
  "phone": "+92321xxxxxxx",
  "address": "Model Town, Lahore",
  "order_received_at": "2025-09-15T10:00:00Z",
  "delivery_date": "2025-09-25",
  "garments": [
    {
      "type": "sherwani",
      "quantity": 1,
      "measurements": {"chest": 44, "waist": 38, "arm_length": 25, "shoulder": 19, "length": 42}
    },
    {
      "type": "trouser",
      "quantity": 1,
      "measurements": {"waist": 36, "thigh": 24, "length": 42, "bottom_round": 16}
    }
  ],
  "notes": "Use maroon fabric, stitched pleats.",
  "created_at": "2025-09-15T10:01:00Z",
  "updated_at": "2025-09-15T10:01:00Z"
}
```

---

### Next recommended deliverables (selectable)
- Production-ready Drift table definitions + DAOs.  
- Riverpod providers + complete Create Order screen (Flutter code).  
- PDF template code for customer & tailor receipts.  
- Sync service pseudocode + Supabase example schema & RLS policies.

---


---

## 19. Production-ready artifacts (Appendix continuation)

Below are implementation-ready artifacts you can copy into your codebase. They're concise but meant to be plugged directly into a Flutter + Drift + Riverpod project.

### A — Drift (SQLite) table definitions & DAOs

Create `drift_tables.dart` and `orders_dao.dart`.

**drift_tables.dart**

```dart
import 'package:drift/drift.dart';

class Orders extends Table {
  TextColumn get id => text()(); // UUID
  TextColumn get orderNumber => text().named('order_number')();
  TextColumn get customerName => text().named('customer_name')();
  TextColumn get phone => text()();
  TextColumn get address => text().nullable()();
  DateTimeColumn get orderReceivedAt => dateTime().named('order_received_at')();
  DateTimeColumn get deliveryDate => dateTime().named('delivery_date')();
  TextColumn get status => text().withDefault(Constant('active'))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime().named('created_at')();
  DateTimeColumn get updatedAt => dateTime().named('updated_at')();
  TextColumn get syncStatus => text().named('sync_status').withDefault(Constant('pending'))();
  TextColumn get remoteId => text().named('remote_id').nullable()();
  BoolColumn get deleted => boolean().withDefault(Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class Garments extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().customConstraint('REFERENCES orders(id) ON DELETE CASCADE')();
  TextColumn get type => text()();
  IntColumn get quantity => integer().withDefault(Constant(1))();
  TextColumn get measurements => text().map(const JsonConverter())();
  TextColumn get notes => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// Simple JsonConverter for storing JSON strings in SQLite
class JsonConverter extends TypeConverter<Map<String, dynamic>, String> {
  const JsonConverter();
  @override
  Map<String, dynamic>? mapToDart(String? fromDb) {
    if (fromDb == null) return null;
    return Map<String, dynamic>.from(jsonDecode(fromDb) as Map);
  }

  @override
  String? mapToSql(Map<String, dynamic>? value) {
    if (value == null) return null;
    return jsonEncode(value);
  }
}
```

**orders_dao.dart**

```dart
import 'package:drift/drift.dart';
import 'drift_tables.dart';

part 'orders_dao.g.dart';

@DriftAccessor(tables: [Orders, Garments])
class OrdersDao extends DatabaseAccessor<AppDatabase> with _$OrdersDaoMixin {
  OrdersDao(AppDatabase db) : super(db);

  Future<void> insertOrder(Insertable<Order> order, List<Insertable<Garment>> garments) async {
    await transaction(() async {
      await into(orders).insert(order);
      for (final g in garments) {
        await into(garmentsTable).insert(g);
      }
    });
  }

  Stream<List<Order>> watchActiveOrders() {
    return (select(orders)..where((o) => o.status.equals('active'))..orderBy([(t) => OrderingTerm(expression: t.deliveryDate)])).watch();
  }

  Future<List<Order>> getPendingSyncOrders() => (select(orders)..where((o) => o.syncStatus.isNotIn(['synced']))).get();

  Future<void> markSynced(String id, String remoteId, DateTime updatedAt) async {
    await (update(orders)..where((o) => o.id.equals(id))).write(OrdersCompanion(
      syncStatus: Value('synced'),
      remoteId: Value(remoteId),
      updatedAt: Value(updatedAt),
    ));
  }
}
```

> Note: Adjust imports, class names and generated parts per your project structure. Use `drift_dev` to generate `.g.dart` files.

---

### B — Riverpod providers (state layer)

Create `providers.dart` for Riverpod providers.

```dart
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'services/sync_service.dart';
import 'db/app_database.dart';

final dbProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

final ordersDaoProvider = Provider((ref) => ref.read(dbProvider).ordersDao);

final activeOrdersStreamProvider = StreamProvider.autoDispose((ref) {
  final dao = ref.read(ordersDaoProvider);
  return dao.watchActiveOrders();
});

final syncServiceProvider = Provider((ref) => SyncService(ref.read));
```

These let your UI consume `activeOrdersStreamProvider` to build the home list reactively.

---

### C — Create Order screen (Flutter UI, production-ready sketch)

Below is a functional, minimal `CreateOrderScreen` using Riverpod and form validation. It's a scaffold you can extend.

```dart
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class CreateOrderScreen extends ConsumerStatefulWidget {
  const CreateOrderScreen({Key? key}) : super(key: key);

  @override
  CreateOrderScreenState createState() => CreateOrderScreenState();
}

class CreateOrderScreenState extends ConsumerState<CreateOrderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  DateTime? _deliveryDate;
  // garments state example
  final List<Map<String, dynamic>> _garments = [];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  void _save({bool printCustomer = false, bool printTailor = false}) async {
    if (!_formKey.currentState!.validate()) return;
    if (_garments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please add at least one garment.')));
      return;
    }

    // Build order model
    final orderId = const Uuid().v4();
    final now = DateTime.now().toUtc();
    final order = OrdersCompanion(
      id: Value(orderId),
      orderNumber: Value(await OrderNumberGenerator.next()),
      customerName: Value(_nameCtrl.text.trim()),
      phone: Value(_phoneCtrl.text.trim()),
      address: Value(_addressCtrl.text.trim().isEmpty ? null : _addressCtrl.text.trim()),
      orderReceivedAt: Value(now),
      deliveryDate: Value(_deliveryDate ?? now.add(const Duration(days: 7))),
      createdAt: Value(now),
      updatedAt: Value(now),
      syncStatus: Value('pending'),
    );

    // Convert garments to DAO objects, insert locally
    final garmentsInsert = _garments.map((g) => GarmentsCompanion(
      id: Value(const Uuid().v4()),
      orderId: Value(orderId),
      type: Value(g['type']),
      quantity: Value(g['quantity']),
      measurements: Value(g['measurements']),
    )).toList();

    await ref.read(ordersDaoProvider).insertOrder(order, garmentsInsert);

    // Optionally print
    if (printCustomer) await ref.read(printServiceProvider).printCustomerReceipt(orderId);
    if (printTailor) await ref.read(printServiceProvider).printTailorSheet(orderId);

    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New Order')),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            TextFormField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Customer Name'), validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
            TextFormField(controller: _phoneCtrl, decoration: const InputDecoration(labelText: 'Phone'), keyboardType: TextInputType.phone, validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
            TextFormField(controller: _addressCtrl, decoration: const InputDecoration(labelText: 'Address (optional)')),
            const SizedBox(height: 12),
            // delivery date picker
            ListTile(
              title: Text(_deliveryDate == null ? 'Select delivery date' : 'Delivery: ${_deliveryDate!.toLocal().toIso8601String().split("T").first}'),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final picked = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now().subtract(const Duration(days: 365)), lastDate: DateTime.now().add(const Duration(days: 3650)));
                if (picked != null) setState(() => _deliveryDate = picked);
              },
            ),
            const SizedBox(height: 12),
            // Garments summary + add button (minimal)
            ..._garments.map((g) => ListTile(title: Text('${g['type']} x${g['quantity']}'))),
            ElevatedButton.icon(onPressed: _addGarment, icon: const Icon(Icons.add), label: const Text('Add Garment')),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: ElevatedButton(onPressed: () => _save(printCustomer: false, printTailor: false), child: const Text('Save'))),
              const SizedBox(width: 8),
              Expanded(child: ElevatedButton(onPressed: () => _save(printCustomer: true, printTailor: false), child: const Text('Save & Print Customer'))),
            ])
          ]),
        ),
      ),
    );
  }

  void _addGarment() {
    // Show dialog to add garment type and measurements. Keep simple for MVP.
    showModalBottomSheet(context: context, builder: (_) => const SizedBox(height: 200, child: Center(child: Text('Garment form to be implemented'))));
  }
}
```

> This screen is intentionally modular: extract the garment form into its own component and reuse.

---

### D — PDF templates (customer and tailor) using `package:pdf`

**print_service.dart (core snippets)**

```dart
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

Future<void> printCustomerReceipt(OrderDetail order) async {
  final pdf = pw.Document();
  pdf.addPage(pw.Page(pageFormat: PdfPageFormat.a4, build: (pw.Context ctx) {
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('DulhaHouse', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      pw.Text('Order: ${order.orderNumber}'),
      pw.Text('Name: ${order.customerName}'),
      pw.Text('Phone: ${order.phone}'),
      if (order.address != null) pw.Text('Address: ${order.address}'),
      pw.Text('Delivery Date: ${order.deliveryDate.toLocal().toIso8601String().split("T").first}'),
      pw.Spacer(),
      pw.Text('Please keep this receipt for pickup.')
    ]);
  }));

  await Printing.layoutPdf(onLayout: (format) async => pdf.save());
}

Future<void> printTailorSheet(OrderDetail order) async {
  final pdf = pw.Document();
  pdf.addPage(pw.MultiPage(build: (ctx) {
    return [
      pw.Header(level: 0, child: pw.Text('Tailor Job-sheet — ${order.orderNumber}')),
      pw.Text('Customer: ${order.customerName} — ${order.phone}'),
      pw.SizedBox(height: 8),
      ...order.garments.map((g) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('${g.type.toUpperCase()} (x${g.quantity})', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.Bullet(text: 'Measurements:'),
        pw.Padding(padding: const pw.EdgeInsets.only(left: 12), child: pw.Column(children: g.measurements.entries.map((e) => pw.Text('${e.key}: ${e.value}')).toList())),
        pw.SizedBox(height: 6)
      ])).toList(),
      pw.SizedBox(height: 12),
      pw.Text('Notes: ${order.notes ?? '—'}'),
      pw.SizedBox(height: 20),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('Tailor Signature: ____________________'), pw.Text('Date: __________')])
    ];
  }));
  await Printing.layoutPdf(onLayout: (format) async => pdf.save());
}
```

> Keep fonts standard for cross-platform printing; embed fonts only if necessary for branding.

---

### E — Sync service pseudocode & Flutter skeleton

**Principles:**
- Read pending orders from local DB.  
- For each order: mark `sync_status='syncing'`, upload payload to Supabase (orders + attachments).  
- On success: update `remote_id`, `sync_status='synced'`, updatedAt from server.  
- On failure: set `sync_status='failed'` and record attempt in `sync_log`.  
- Implement exponential backoff and respect connectivity changes.

**sync_service.dart (skeleton)**

```dart
class SyncService {
  final Reader read;
  SyncService(this.read);

  Future<void> runSyncCycle() async {
    final dao = read(ordersDaoProvider);
    final pending = await dao.getPendingSyncOrders();
    for (final order in pending) {
      try {
        await dao.setSyncStatus(order.id, 'syncing');
        final payload = _serializeOrder(order);
        final resp = await supabaseClient.from('orders').insert(payload).execute();
        if (resp.error == null) {
          final remote = resp.data[0];
          await dao.markSynced(order.id, remote['id'], DateTime.parse(remote['updated_at']));
        } else {
          await dao.setSyncStatus(order.id, 'failed');
          await _logFailure(order.id, resp.error.message);
        }
      } catch (e) {
        await dao.setSyncStatus(order.id, 'failed');
        await _logFailure(order.id, e.toString());
      }
    }
  }
}
```

**Background scheduling**
- Use `workmanager` to register periodic task on Android. On iOS use background fetch patterns or rely on app resume triggers. Desktop: run sync on app start and when connectivity changes.

---

### F — Supabase schema & RLS policies

**SQL for `orders` table (Supabase)**

```sql
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  local_id text,
  order_number text,
  customer_name text,
  phone text,
  address text,
  garments jsonb,
  order_received_at timestamptz,
  delivery_date date,
  status text,
  notes text,
  attachments jsonb,
  created_at timestamptz default now(),
  updated_at timestamptz default now(),
  owner uuid references auth.users(id)
);
```

**RLS policies (basic owner-only access)**

```sql
-- Enable RLS
alter table public.orders enable row level security;

-- Allow inserts only if owner matches current_user
create policy "Insert own orders" on public.orders
  for insert using (true)
  with check (owner = auth.uid());

create policy "Select own orders" on public.orders
  for select using (owner = auth.uid());

create policy "Update own orders" on public.orders
  for update using (owner = auth.uid()) with check (owner = auth.uid());

create policy "Delete own orders" on public.orders
  for delete using (owner = auth.uid());
```

**Deduplication RPC suggestion**
- Create an RPC to accept a payload with `local_id` and return existing row if present, else insert; this avoids duplicates if client retries.

```sql
create or replace function public.upsert_order(payload jsonb)
returns table(id uuid, updated_at timestamptz) as $$
declare
  l_id text := payload->>'local_id';
begin
  return query
  insert into public.orders (local_id, order_number, customer_name, phone, address, garments, order_received_at, delivery_date, status, notes, attachments, owner)
  values (payload->>'local_id', payload->>'order_number', payload->>'customer_name', payload->>'phone', payload->>'address', payload->'garments', (payload->>'order_received_at')::timestamptz, (payload->>'delivery_date')::date, payload->>'status', payload->>'notes', payload->'attachments', auth.uid())
  on conflict (local_id) do update set
    customer_name = excluded.customer_name,
    phone = excluded.phone,
    address = excluded.address,
    garments = excluded.garments,
    updated_at = now()
  returning id, updated_at;
end; $$ language plpgsql security definer;
```

> The RPC uses `local_id` as dedupe key and performs an upsert; returns canonical `id` for the client to set `remote_id` locally.

---

## 20. Next steps & deliverable selection

I can produce any of the following next (choose one or multiple):
1. Full Drift `AppDatabase` file and generated DAOs (ready to paste).  
2. Completed `GarmentForm` widget + state handling for measurements.  
3. Full `SyncService` including exponential backoff, attachment uploads, and Workmanager integration.  
4. End-to-end sample: create order → save locally → PDF generation → sync to Supabase (includes minimal CI runbook).  

Tell me which deliverable to output first and I will generate ready-to-run code and files accordingly.

---

*End of PRD.*


