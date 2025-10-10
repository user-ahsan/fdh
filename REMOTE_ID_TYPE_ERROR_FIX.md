# Remote ID Type Error Fix

## Problem Summary

The sync service was failing with the following error when trying to upload orders to Supabase:

```
Schema error detected (code 42804), failing immediately without retry: 
column "remote_id" is of type uuid but expression is of type text
PostgrestException(message: column "remote_id" is of type uuid but expression is of type text, code: 42804, ...)
```

## Root Cause

The error occurs in the Supabase `upsert_order` RPC function. The issue is that different versions of this function exist in the codebase:

### Incorrect Version (in `supabase_migration_measurements.sql`, line 48):
```sql
payload->>'remote_id',  -- This extracts remote_id as TEXT
```

### Correct Version (in `supabase_setup.sql`, lines 250-254):
```sql
CASE 
  WHEN payload->>'remote_id' IS NOT NULL AND payload->>'remote_id' ~ '^[0-9a-f]{8}-...'
  THEN (payload->>'remote_id')::uuid  -- Properly casts TEXT to UUID
  ELSE NULL
END,
```

The `->>` operator in PostgreSQL/JSONB extracts values as TEXT. When you try to insert TEXT directly into a UUID column without explicit casting, PostgreSQL throws error code 42804 (type mismatch).

### Why This Happens

1. The `upsert_order` RPC function deployed on your Supabase instance uses the buggy version from the migration file
2. When the Flutter app calls `upsert_order`, the RPC tries to execute: `INSERT INTO orders (..., remote_id, ...) VALUES (..., payload->>'remote_id', ...)`
3. Since `payload->>'remote_id'` returns TEXT and `remote_id` column expects UUID, PostgreSQL rejects it

## Solution

### Step 1: Fix the Supabase RPC Function (REQUIRED)

**You must run the corrected SQL migration on your Supabase instance.**

The file `supabase_fix_upsert_order_remote_id.sql` has been created with the correct version of the `upsert_order` function.

#### How to Apply:

1. Open your Supabase project dashboard
2. Go to the SQL Editor
3. Open the file `supabase_fix_upsert_order_remote_id.sql`
4. Copy and paste its contents into the SQL Editor
5. Click "Run" to execute the migration

This will replace the buggy `upsert_order` function with the correct version that properly casts `remote_id` from TEXT to UUID.

### Step 2: Flutter Code Fix (COMPLETED)

The Flutter code in `lib/features/sync/data/sync_service.dart` has been updated to ensure `remote_id` is never included in the payload sent to the RPC function. This provides defense-in-depth even after the SQL fix.

**Changes made:**
- Line 416: Explicitly removes `remote_id` from payload before sending to RPC
- Added clear comments explaining the issue and why this is necessary

## Technical Details

### PostgreSQL JSON Operators

- `payload->'key'` returns JSONB (preserves type)
- `payload->>'key'` returns TEXT (always converts to string)

When working with typed columns like UUID, you must:
1. Use `->>`  to extract as text
2. Validate the format (regex pattern match)
3. Explicitly cast to UUID: `(payload->>'remote_id')::uuid`

### Error Code 42804

PostgreSQL error code 42804 means "datatype mismatch". This is a schema-level error that cannot be fixed by retrying the operation. The sync service correctly detects this and fails immediately without retry.

## Verification

After applying the SQL fix, sync should work correctly. The error logs will show:

```
[SyncService] Uploading order 2025-XXXX via RPC upsert_order
[SyncService] Order 2025-XXXX uploaded (ID: <uuid>)
[SyncService] Order synced successfully
```

If you still see the error after applying the SQL fix, check:

1. Did the SQL migration execute successfully? (Check for any errors in Supabase SQL Editor)
2. Are you connected to the correct Supabase project?
3. Try manually running this query in Supabase SQL Editor to verify the function:
   ```sql
   SELECT routine_name, routine_definition 
   FROM information_schema.routines 
   WHERE routine_name = 'upsert_order';
   ```

## Files Modified

1. **NEW:** `supabase_fix_upsert_order_remote_id.sql` - SQL migration to fix the RPC function
2. **NEW:** `REMOTE_ID_TYPE_ERROR_FIX.md` - This documentation
3. **MODIFIED:** `lib/features/sync/data/sync_service.dart` - Improved payload handling to prevent sending remote_id

## Related Files

- `supabase_setup.sql` - Contains the correct version of upsert_order
- `supabase_migration_measurements.sql` - Contains the buggy version (should not be used)
- `lib/features/sync/data/sync_service.dart` - Sync service implementation

## Next Steps

1. **CRITICAL:** Apply the SQL fix by running `supabase_fix_upsert_order_remote_id.sql` in your Supabase SQL Editor
2. Test sync by creating/editing an order in the Flutter app
3. Check sync logs to confirm orders are syncing successfully
4. (Optional) Delete or archive `supabase_migration_measurements.sql` to avoid confusion in the future

## Questions?

If sync still fails after applying the fix:
1. Check the exact error message in the logs
2. Verify the RPC function was updated (see Verification section above)
3. Ensure your Supabase project has the correct table schema (orders table with remote_id UUID column)

