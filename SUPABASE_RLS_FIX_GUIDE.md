# Supabase Row Level Security (RLS) Fix Guide

## Issue Summary

Your Supabase database has tables where RLS policies have been created, but RLS has not been enabled on the underlying tables. This is a security issue that needs to be fixed.

## Quick Fix

### Step 1: Run the Reminders Table Fix

Execute `supabase_fix_reminders_rls.sql` in your Supabase SQL Editor:

```sql
-- This will enable RLS on the reminders table and create policies
```

### Step 2: Enable RLS on All Tables

Execute `supabase_enable_all_rls.sql` in your Supabase SQL Editor:

```sql
-- This will enable RLS on all main tables
```

### Step 3: Apply Header Templates Migration

Execute `supabase_migration_header_templates.sql` in your Supabase SQL Editor:

```sql
-- This creates the new header templates tables with RLS already enabled
```

## What is Row Level Security (RLS)?

RLS is a PostgreSQL feature that allows you to control which rows in a table users can access. When enabled, users can only see/modify rows that match the defined policies.

**Important:** If RLS is enabled but no policies exist, users won't be able to access ANY data in that table!

## How to Check RLS Status

Run this query in your Supabase SQL Editor:

```sql
SELECT 
  tablename,
  rowsecurity as rls_enabled,
  (SELECT COUNT(*) 
   FROM pg_policies 
   WHERE pg_policies.tablename = pg_tables.tablename 
   AND pg_policies.schemaname = 'public') as policy_count
FROM pg_tables 
WHERE schemaname = 'public' 
  AND tablename IN (
    'orders', 
    'garments', 
    'attachments', 
    'sync_logs', 
    'reminders',
    'header_templates',
    'header_cells'
  )
ORDER BY tablename;
```

Expected output:
- `rls_enabled` should be `true` for all tables
- `policy_count` should be > 0 for all tables (typically 4: SELECT, INSERT, UPDATE, DELETE)

## Tables That Need RLS

### Existing Tables
1. ✅ **orders** - Should have RLS enabled
2. ✅ **garments** - Should have RLS enabled  
3. ✅ **attachments** - Should have RLS enabled
4. ✅ **sync_logs** - Should have RLS enabled
5. ⚠️ **reminders** - **NEEDS FIX** (policies exist but RLS not enabled)

### New Tables (from header feature)
6. ✅ **header_templates** - RLS enabled in migration
7. ✅ **header_cells** - RLS enabled in migration

## Typical RLS Policy Pattern

For each table, you should have 4 policies:

```sql
-- SELECT policy
CREATE POLICY "Users can view their own {table}"
  ON {table} FOR SELECT
  USING (auth.uid() = owner);

-- INSERT policy  
CREATE POLICY "Users can insert their own {table}"
  ON {table} FOR INSERT
  WITH CHECK (auth.uid() = owner);

-- UPDATE policy
CREATE POLICY "Users can update their own {table}"
  ON {table} FOR UPDATE
  USING (auth.uid() = owner);

-- DELETE policy
CREATE POLICY "Users can delete their own {table}"
  ON {table} FOR DELETE
  USING (auth.uid() = owner);
```

## Common Issues and Solutions

### Issue: "RLS Disabled" warning for a table

**Solution:**
```sql
ALTER TABLE public.{table_name} ENABLE ROW LEVEL SECURITY;
```

### Issue: Users can't see any data after enabling RLS

**Cause:** No policies exist or policies are too restrictive

**Solution:** Create appropriate policies (see pattern above)

### Issue: Policies exist but still getting warnings

**Cause:** RLS is not enabled on the table

**Solution:** Run `ALTER TABLE ... ENABLE ROW LEVEL SECURITY`

## Verification Steps

After running the fix scripts:

1. **Check RLS Status:**
   ```sql
   SELECT tablename, rowsecurity 
   FROM pg_tables 
   WHERE schemaname = 'public' 
     AND tablename LIKE '%reminder%' OR tablename LIKE '%header%';
   ```
   All should show `rowsecurity = true`

2. **Check Policies Exist:**
   ```sql
   SELECT tablename, policyname, cmd 
   FROM pg_policies 
   WHERE schemaname = 'public' 
     AND (tablename LIKE '%reminder%' OR tablename LIKE '%header%')
   ORDER BY tablename, cmd;
   ```
   You should see 4 policies per table (SELECT, INSERT, UPDATE, DELETE)

3. **Test Access:**
   - Log in as a user
   - Try to create a reminder or header template
   - Verify you can see your own data
   - Verify you cannot see other users' data

## Next Steps

1. ✅ Run `supabase_fix_reminders_rls.sql`
2. ✅ Run `supabase_enable_all_rls.sql`  
3. ✅ Run `supabase_migration_header_templates.sql`
4. ✅ Verify all tables have RLS enabled
5. ✅ Verify all tables have policies
6. ✅ Test user access in your Flutter app

## Security Best Practices

1. **Always enable RLS** on tables containing user data
2. **Create policies immediately** after creating tables
3. **Test policies** with multiple user accounts
4. **Use `auth.uid()`** to filter rows by user
5. **Document policies** in your migration scripts
6. **Review policies regularly** as your schema evolves

## Additional Resources

- [Supabase RLS Documentation](https://supabase.com/docs/guides/auth/row-level-security)
- [PostgreSQL RLS Documentation](https://www.postgresql.org/docs/current/ddl-rowsecurity.html)

## Summary

All SQL fix scripts have been created:

1. **supabase_fix_reminders_rls.sql** - Fixes the reminders table RLS issue
2. **supabase_enable_all_rls.sql** - Ensures RLS is enabled on all tables
3. **supabase_migration_header_templates.sql** - Already has RLS enabled for new tables

Execute these in order in your Supabase SQL Editor to resolve all RLS issues.

