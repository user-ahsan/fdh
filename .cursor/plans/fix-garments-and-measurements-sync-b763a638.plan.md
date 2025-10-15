<!-- b763a638-6bf5-4ec5-8b5c-55c70d45185f a937c930-e543-40a1-bfc2-41d1484ae9b6 -->
# Fix Garments Fetch and Measurements Sync

## Problem Analysis

### Issue 1: Garments Not Fetched from Cloud

- **Root cause**: `sync_engine.dart` line 190 - Supabase query excludes `garments` field
- **Impact**: Orders synced from cloud have empty garments array locally
- **Example**: "awais" order with `casual_coat` exists in Supabase but not shown in app

### Issue 2: Measurements Not Syncing on Low-End Devices  

- **Root cause**: 2-second timeout too aggressive; silent failures; large payloads
- **Impact**: Measurements saved locally but fail to reach Supabase on slow devices/networks

## Implementation Plan

### 1. Add Garments to Remote Fetch Query

**File**: `lib/shared/services/core/sync_engine.dart`

**Change at line 190**:

```dart
// Before:
.select(
  'id, local_id, order_number, customer_name, phone, address, order_received_at, delivery_date, status, notes, total, paid, remaining, created_at, updated_at, deleted',
)

// After:
.select(
  'id, local_id, order_number, customer_name, phone, address, order_received_at, delivery_date, status, notes, measurements, garments, total, paid, remaining, created_at, updated_at, deleted',
)
```

### 2. Store Garments When Syncing Remote Orders

**File**: `lib/shared/services/core/sync_engine.dart`

**Change at line 290-317** (inside `OrdersCompanion` creation):

After the measurements field (around line 308), add:

```dart
garments: Value(
  r['garments'] != null
      ? (r['garments'] is String
            ? r['garments'] as String
            : jsonEncode(r['garments']))
      : null,
),
```

This will store the garments JSON from Supabase into the local database.

### 3. Increase Timeout for Slow Devices

**File**: `lib/shared/services/core/sync_engine.dart`

**Changes at lines 476, 493, 512** (all `.timeout()` calls in push operations):

```dart
// Before:
.timeout(const Duration(seconds: 2));

// After:
.timeout(const Duration(seconds: 10)); // More lenient for slow devices
```

Also update the fetch timeout at line 196 from 2 to 5 seconds for consistency.

### 4. Add Better Error Handling for Push Failures

**File**: `lib/shared/services/core/sync_engine.dart`

**Enhance error handling in push block (lines 467-502)**:

Wrap the entire upsert attempt in a more detailed try-catch:

```dart
try {
  // existing upsert code
} catch (e) {
  // Log with more context
  await _log(
    status: 'order_push_failed',
    message: 'Failed to push order (timeout or network): $e',
    orderId: o.id,
    metadata: {
      'hasGarments': garments.isNotEmpty,
      'hasMeasurements': o.measurements != null,
      'attachmentsCount': attachments.length,
      'payloadSize': jsonEncode(payload).length,
    },
  );
  // Don't mark as synced if push fails
  continue; // Skip to next order
}
```

### 5. Validate Fix with Existing Data

After code changes, the next sync should:

- Fetch garments from Supabase for all orders (including "awais" order)
- Store them locally in the `orders.garments` column
- Display garments correctly in order detail screen
- Successfully upload measurements even on slow devices

## Files Modified

1. `lib/shared/services/core/sync_engine.dart` - Add garments to fetch query, store garments locally, increase timeouts, improve error handling

## Expected Outcomes

- Garments from Supabase will be synced down and displayed in order details
- Measurements will reliably sync to Supabase even on slow devices
- Better error logging for debugging sync failures
- No code changes needed in UI (already handles garments correctly)

### To-dos

- [ ] Add 'measurements' and 'garments' fields to Supabase select query in _syncOrdersAndGarments()
- [ ] Add garments field to OrdersCompanion when creating from remote data
- [ ] Increase timeout durations for fetch (5s) and push (10s) operations to accommodate slow devices
- [ ] Enhance error handling in push operations with detailed logging and graceful failure