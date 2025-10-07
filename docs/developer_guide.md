# DulhaHouse — Developer Guide

**Version:** 1.0  
**Author:** Assistant for Ahsan  
**Date:** 2025-09-15

---

## Purpose
This developer guide explains how to implement, test, deploy, and maintain the DulhaHouse Order Management System (DH-OMS). It translates the PRD into concrete steps, patterns, and best practices so a developer or small team can deliver a production-ready Flutter app with Supabase backend and an offline-first sync model.

This document assumes familiarity with Flutter, Dart, Supabase/Postgres, and standard CI/CD concepts.

---

## High-level architecture

- **Client:** Flutter app (mobile + desktop). Uses Riverpod for state, Drift (SQLite) as local DB, `pdf` and `printing` for PDF generation and printing, `supabase_flutter` for auth & server sync.
- **Backend:** Supabase (Postgres) hosting `orders` table, `attachments` storage bucket, and RPC `upsert_order`. RLS enforces security per admin user.
- **Sync:** Offline-first local writes, background sync worker uploads pending orders and attachments to Supabase using an upsert RPC. Exponential backoff and manual retry UX for failures.

---

## Repo & branching strategy

**Repository structure (recommended)**
```
/ (root)
  .github/                # CI workflows
  assets/                 # logos, icons, fonts
  lib/
    src/
      models/
      services/
      ui/
      state/
      db/
  migrations/             # SQL migrations for Supabase (server)
  sql/                    # local SQL helpers / drift migration scripts
  docs/                   # architecture diagrams, wireframes
  scripts/                # helper scripts (seed data, build helpers)
  test/
  pubspec.yaml
  README.md
```

**Branching model**
- `main` — production-ready releases (tagged).  
- `develop` — integration branch for completed features.  
- `feature/*` — feature branches.  
- `hotfix/*` — urgent fixes to be merged into `main` and `develop`.

Pull requests must include: change summary, migration SQL (if DB changes), testing notes, and screenshots (for UI changes).

---

## Prerequisites (local dev)

- Install Flutter (>= stable channel matching your organization).  
- Dart SDK (bundled with Flutter).  
- Supabase CLI (optional but recommended) for local testing and migrations.  
- Node.js & npm/yarn for any build helpers.  
- Android Studio/Xcode (for mobile emulators) if doing mobile builds.  
- A code editor like VS Code with Dart & Flutter plugins.  
- Git, and GitHub account for repository & Actions.

---

## Environment & configuration

Store sensitive configuration outside of source control. Use a `.env` file for local dev (not committed) and CI secrets for pipeline.

**Recommended env variables**
```
# Supabase
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=public-anon-key-for-client
# DO NOT store service_role_key in client
# Flutter
FLUTTER_ENV=development
# App
SHOP_CODE=DHH
# Optional (for local dev sync debug)
SYNC_POLL_INTERVAL_SECONDS=30
```

**Notes**
- In production, use per-environment Supabase projects or at least separate schemas and different anon keys.
- Never embed `service_role_key` in the client. Use it only in server-side functions or admin scripts.

---

## Supabase setup (server)

1. Create Supabase project.  
2. Create `orders` table (use SQL in `migrations/`): columns described in PRD (id, local_id, order_number, customer_name, phone, address, garments jsonb, order_received_at, delivery_date, status, notes, attachments jsonb, created_at, updated_at, owner).  
3. Create `attachments` storage bucket for photos. Configure public/private according to your security policy.  
4. Enable Row Level Security and add policies allowing authenticated user (`auth.uid()`) to manage their rows.  
5. Add RPC `upsert_order` that accepts JSON payload, uses `local_id` to deduplicate and returns canonical `id` + `updated_at`.  
6. Create necessary indices (e.g., on `owner`, `order_number`, `local_id`) for query performance.

**Migrations**
- Keep SQL files in `migrations/` and use Supabase CLI or `psql` to apply in order. Tag versions clearly.
- Add a `migrations/README.md` documenting how to apply and rollback migrations.

---

## Local DB (Drift) and schema migration

**Why Drift**
- Strong typing, compile-time query safety, and cross-platform support for SQLite make Drift a good choice.

**Local schema management**
- Keep local table definitions in `lib/src/db/drift_tables.dart`.  
- Use `drift_dev` for code generation. Add `build_runner` script in `pubspec.yaml`.
- For schema changes, increment Drift migrations and include a post-deploy hook to migrate users' local DB gracefully.

**Drift migration approach**
- Use `migrations/` directory for database migrations (for Supabase) and `lib/src/db/migrations.dart` for Drift migration steps.  
- Always write forward and backward migration notes for data conversion when changing measurement JSON shape.

---

## API contract & RPC usage

**Primary flow**: client calls `upsert_order(payload)` RPC with full order payload JSON containing `local_id`. The RPC inserts or updates and returns `id` and `updated_at`.

**Client behavior**
1. If order is new: call RPC, store returned `id` as `remote_id` and set `sync_status='synced'`.
2. If order failed previously, re-call RPC with same `local_id`. RPC upsert ensures idempotency.

**Attachments**
- Upload attachments after the order is successfully created on server. Use signed URLs or Supabase Storage client to upload files; update `attachments` JSON with remote URLs.

**Error handling**
- On network or server errors, mark order `sync_status='failed'` and record error message in `sync_log`. User can retry.

---

## Sync strategy — implementation details

**Core principles**
- Local-first writes: saving an order always writes to local DB immediately.  
- Idempotent server upserts: uses `local_id` for dedupe.  
- Per-order state tracking (`sync_status`).  
- Background worker handles queue and attachments.

**Sync worker algorithm**
1. Periodically (configurable interval) or on connectivity change, query local DB for `sync_status in ('pending','failed')`.  
2. For each item, set `sync_status='syncing'`.  
3. Call `upsert_order(payload)` RPC.  
   - If success: update `remote_id`, set `sync_status='synced'`, persist server `updated_at`.  
   - If error: increment retry counter, set `sync_status='failed'` and schedule next retry with backoff.  
4. After order is `synced`, upload attachments and update attachment flags.  

**Backoff policy**
- Use exponential backoff: `delay = min(base * 2^attempts, maxDelay)`; base = 2s, maxDelay = 3600s (1h).  
- Keep attempt count in `sync_log` and avoid infinite retries — show manual retry after e.g., 10 attempts.

**Conflict policy**
- Default: Last-Write-Wins using `updated_at`.  
- If needed later: implement server-side merge or present conflict resolution UI where a user chooses which version to keep.

**Edge Cases**
- Partial success (order synced but attachments failed): mark order `synced` and attachments `pending_upload`. Retry attachments separately.  
- Time skew: use UTC timestamps everywhere; prefer server timestamps for authoritative `updated_at`.

---

## Printing & PDF generation

**PDF design**
- Use `package:pdf` for deterministic layout. Avoid platform-specific print templates.  
- Keep Customer receipt minimal (no measurements) and Tailor sheet detailed.  

**Printing flow**
1. Generate PDF document in memory.  
2. Show print preview (optional) using `pdf` preview or directly call `Printing.layoutPdf`.  
3. Invoke native print dialog (`Printing.layoutPdf`).  

**Testing**
- Test PDF generation on all target platforms and print to virtual PDF printers to ensure layout consistency.  
- For thermal printers, consider a separate ESC/POS rendering path using `esc_pos_printer` or similar package — keep this behind a feature flag.

---

## Flutter code patterns & best practices

**State management**
- Use Riverpod for providers and dependency injection.  
- Keep business logic (sync, DAO access, printing) in `services/` and expose via providers.

**UI**
- Keep UI declarative and stateless where possible; isolate side effects in controllers/providers.  
- Use `Form` + `TextFormField` with validators; encapsulate garment measurement form as reusable widget.

**Error handling**
- Surface friendly errors for users (e.g., "Sync failed: network unreachable"). Log detailed errors to console and to remote error tracker.

**Testing**
- Unit tests: model validation, order-number generator, measurement conversions.  
- Integration tests: local DB + DAO + SyncService (mock Supabase).  
- Widget tests for CreateOrderScreen flows (form validation, save action).

---

## CI/CD (suggested GitHub Actions pipeline)

**Goals**: run tests, build artifacts, and optionally publish nightly builds.

**Workflow (example)**
- `on: push` to `develop` and `main`.
- Jobs: `flutter_analyze`, `flutter_test`, `build` (apk/ipa, desktop).  
- Artifacts: test reports, build bundles for QA.  

**Sample job snippet** (high-level)
```yaml
name: CI
on: [push, pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: 'stable'
      - run: flutter pub get
      - run: flutter analyze
      - run: flutter test --coverage
  build:
    runs-on: macos-latest
    needs: test
    steps:
      - uses: actions/checkout@v3
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: 'stable'
      - run: flutter pub get
      - run: flutter build apk --release
      - run: flutter build macos --release
      - uses: actions/upload-artifact@v3
        with:
          name: app-artifacts
          path: build/
```

**Secrets**
- Put Supabase `SUPABASE_URL` and `SUPABASE_ANON_KEY` in GitHub Secrets if the pipeline needs them. Never put service keys in the pipeline unless running server-side admin tasks.

---

## Testing strategy & QA checklist

**Automated tests**
- Unit tests for sync logic (mock network), order-number generator, date validation.  
- Integration tests for Drift DAOs using in-memory DB or test DB.  
- Widget tests for key UI forms.

**Manual QA checklist**
- Save order offline and verify persistence after restart.  
- Sync when online and verify `remote_id` populated.  
- Print both Customer and Tailor PDFs on each supported platform.  
- Attach images and verify upload to Supabase Storage and link in order.  
- Export/import dataset and verify integrity.  
- Verify sync failure handling (turn off network mid-sync).  

---

## Logging, monitoring, and error reporting

**Local logs**
- Use structured logs for sync attempts and errors. Persist recent logs in local DB `sync_log` with timestamps for troubleshooting.

**Remote reporting**
- Integrate Sentry for crash reporting (optional). Send non-sensitive context (order id, sync_status) to help diagnose issues.  
- Monitor Supabase Postgres metrics (connections, slow queries) via Supabase dashboard.

---

## Security & privacy

**Client security**
- Use Supabase ANON key for client but restrict actions via RLS.  
- Do not embed service_role_key in the client.  
- Use TLS for all network traffic.  
- Consider local data encryption for highly sensitive measurement data (optional). Use `flutter_secure_storage` for secrets and KeyStore / Keychain for encryption keys.

**Server security**
- RLS policies to enforce ownership.  
- Enforce minimal permissions for storage buckets.  
- Rotate keys periodically.

**Privacy**
- Measurements considered sensitive in your context — avoid sending to third-party analytics. If analytics needed, send only aggregated metrics.

---

## Backup & recovery

**Local backups**
- Provide UI action to export local DB to a JSON file. Encourage daily manual backups for critical shops.  

**Server backups**
- Use Supabase automated backups; verify retention settings. Periodically export full DB dump and store in secure location.

**Recovery plan**
1. If device fails: restore from last exported JSON and re-sync.  
2. If server data corrupted: use server backup to restore, then run client reconciliation to update local `remote_id` mapping.

---

## Performance considerations

- Keep orders list pagination: load only recent 200 orders by default.  
- Index server-side columns used in filters (delivery_date, owner).  
- Avoid embedding images in DB; store paths and upload to storage.

---

## Release & deployment checklist

1. QA sign-off for features in PRD.  
2. Backward compatible DB migrations applied and tested.  
3. Printing tested on target printers/devices.  
4. CI pipeline green; artifacts produced.  
5. Release notes and migration notes included.  
6. Tag release in Git and create GitHub release with artifacts.

---

## Troubleshooting guide (common issues)

**Issue: Orders not syncing**
- Check device connectivity.  
- Inspect local `sync_log` for error messages.  
- Ensure Supabase project is reachable and anon key is valid.  
- If RPC returns unique constraint error on `local_id`, investigate duplicates.

**Issue: PDF prints with truncated text**
- Check page margins and font sizes in PDF template.  
- Test with different page formats (A4 vs Letter).  

**Issue: Attachments not uploaded**
- Confirm storage bucket permissions.  
- Check file size limits and network timeouts.

---

## Developer handover & documentation

- Keep the PRD, Developer Guide, and API SQL migrations in the `docs/` and `migrations/` folders.  
- Provide onboarding README with local dev steps, seed data scripts, and shortcuts to run the app and run tests.
- Record a short screencast showing the main flows (create order, print, sync) for the next developer.

---

## Next recommended implementation deliverables

1. Complete `SyncService` implementation with Workmanager integration for Android and app-resume triggers for other platforms.  
2. `GarmentForm` widget with validation and measurement presets.  
3. GitHub Actions CI config (complete), plus sample TestFlight / Play Console deployment guide.  

If you want, I will generate any of these deliverables in code now (pick one) and include tests and CI templates.

---

*End of Developer Guide.*

