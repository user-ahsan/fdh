<!-- f592a4cb-1904-481d-91b1-a37a64cf4ecf 1a3472bc-b5c3-4c45-a721-c71fbabaed6e -->
# Fix Order Sync and Performance Issues

## Critical Issue: Supabase Sync Failure

**Error:** `column "remote_id" is of type uuid but expression is of type text`

**Root Cause:** The Supabase database has `remote_id` as UUID type, but the code sends it as TEXT. The RPC function `upsert_order` uses `payload->>'remote_id'` which extracts as TEXT, and PostgreSQL cannot implicitly cast TEXT to UUID.

**Fix Location:** `lib/features/sync/data/sync_service.dart` line 395-398

**Solution:** Cast `remote_id` to UUID when it exists:

- Change from: `payload['remote_id'] = order.remoteId;`
- Change to: Send as NULL if not UUID, otherwise format for RPC to cast properly

**Also Update:**

- `lib/shared/services/core/sync_engine.dart` (has similar payload construction)
- `supabase_setup.sql` line 250: Add explicit UUID casting in RPC function

## Performance Issue 1: Order Number Generation (649ms delay)

**Problem:** `_getLocalMaxForYear()` calls `getAllOrders()` which fetches ALL orders from DB, then loops through them in Dart to find the max for current year.

**Fix Location:** `lib/shared/services/orders/order_numbering_service.dart` lines 46-58

**Solution:** Add DAO method to query only current year's orders with ORDER BY DESC LIMIT 1

- New method in `lib/features/orders/data/db/orders_dao.dart`: `getMaxOrderNumberForYear(int year)`
- Use SQL WHERE with LIKE pattern and ORDER BY to get max in single efficient query
- Eliminate the 635ms of unnecessary processing

## Performance Issue 2: Excessive UI Rebuilds (200+ rebuilds during measurement entry)

**Problem:** Every keystroke in a measurement field causes:

1. `OrderMeasurementsEditor` to rebuild (line 28-34 logs every build)
2. Parent `CreateOrderScreen` to rebuild (line 31-34 logs every build)
3. All 8 child widgets to rebuild (CustomOrderNumberField, CustomerInfoSection, etc.)

**Root Cause:**

- `measurements.value = newMeasurements` in CreateOrderScreen line 223 triggers full screen rebuild
- OrderMeasurementsEditor receives new `initialMeasurements` on every parent rebuild
- No memoization prevents unnecessary widget rebuilds

**Fix Locations:**

1. `lib/shared/widgets/order_measurements_editor.dart`: 

- Remove logging from build method (line 28-34)
- Make widget more rebuild-efficient with proper equality checks

2. `lib/features/orders/presentation/screens/orders/create_order_screen.dart`:

- Remove logging from build method (line 31-34)
- Memoize child widgets that don't depend on changing state
- Use `useMemoized` for static sections like CustomOrderNumberField, CustomerInfoSection, etc.

## Performance Issue 3: Sync Retry Logic

**Problem:** Failed syncs retry 3 times with 2s, 4s delays (6 seconds total) before giving up, blocking the sync queue.

**Fix Location:** `lib/features/sync/data/sync_service.dart` around line 409-413

**Solution:** Detect schema/type errors (code 42804) and fail fast without retries, only retry network/timeout errors.

## Implementation Order

1. **Critical Sync Fix** (blocks order syncing)

- Update sync_service.dart to handle remote_id as UUID
- Update sync_engine.dart payload construction
- Update supabase_setup.sql RPC function with proper casting

2. **Order Number Generation Optimization** (649ms → ~5ms)

- Add getMaxOrderNumberForYear DAO method
- Update order_numbering_service.dart to use new method

3. **UI Rebuild Optimization** (200+ rebuilds → ~10 rebuilds)

- Remove build-method logging from OrderMeasurementsEditor
- Remove build-method logging from CreateOrderScreen
- Add useMemoized for static child widgets in CreateOrderScreen
- Add equality check optimization to OrderMeasurementsEditor

4. **Sync Retry Optimization** (6s wasted → instant failure on schema errors)

- Add error code detection in retry logic
- Skip retries for PostgrestException with code 42804 (type mismatch)

## Files to Modify

1. `lib/features/sync/data/sync_service.dart` - Fix remote_id UUID handling, optimize retry logic
2. `lib/shared/services/core/sync_engine.dart` - Fix remote_id in payload construction
3. `supabase_setup.sql` - Add UUID casting to RPC function
4. `lib/shared/services/orders/order_numbering_service.dart` - Use optimized DAO query
5. `lib/features/orders/data/db/orders_dao.dart` - Add getMaxOrderNumberForYear method
6. `lib/shared/widgets/order_measurements_editor.dart` - Remove build logging, optimize rebuilds
7. `lib/features/orders/presentation/screens/orders/create_order_screen.dart` - Remove build logging, memoize widgets

## Expected Results

- Order sync success rate: 0% → 100%
- Order creation time: 2173ms → ~500ms
- Order number generation: 649ms → ~5ms
- UI rebuilds during measurement entry: 200+ → ~10
- Sync retry time for type errors: 6s → 0s (immediate failure with clear error)