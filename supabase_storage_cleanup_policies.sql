-- Supabase Storage Policies Cleanup
-- This script removes redundant and old policies to avoid conflicts
-- Run this AFTER running supabase_storage_buckets_setup.sql

-- ============================================
-- 1. REMOVE OLD/REDUNDANT POLICIES
-- ============================================

-- Remove old 'order-attachments' bucket policies (old bucket name)
DROP POLICY IF EXISTS "Users can delete own attachments" ON storage.objects;
DROP POLICY IF EXISTS "Users can update own attachments" ON storage.objects;
DROP POLICY IF EXISTS "Users can view own attachments" ON storage.objects;

-- Remove duplicate/overly permissive attachments policies
DROP POLICY IF EXISTS "Users can delete their own attachments" ON storage.objects;
DROP POLICY IF EXISTS "Users can update their own attachments" ON storage.objects;
DROP POLICY IF EXISTS "Users can upload their own attachments" ON storage.objects;
DROP POLICY IF EXISTS "Users can view their own attachments" ON storage.objects;

-- Remove overly permissive generic policies
DROP POLICY IF EXISTS "attachments-delete-auth" ON storage.objects;
DROP POLICY IF EXISTS "attachments-insert-auth" ON storage.objects;
DROP POLICY IF EXISTS "attachments-select-public" ON storage.objects;
DROP POLICY IF EXISTS "attachments-update-auth" ON storage.objects;

-- ============================================
-- 2. VERIFY REMAINING POLICIES
-- ============================================

-- Check remaining storage policies (should only see the correct ones)
SELECT 
  policyname,
  cmd,
  CASE 
    WHEN qual LIKE '%user_files%' THEN '✓ user_files'
    WHEN qual LIKE '%attachments%' AND qual NOT LIKE '%order-attachments%' THEN '✓ attachments'
    ELSE '✗ other'
  END as bucket,
  roles
FROM pg_policies
WHERE tablename = 'objects'
  AND schemaname = 'storage'
  AND (
    policyname LIKE '%user_files%' 
    OR policyname LIKE '%attachments%'
  )
ORDER BY bucket, cmd, policyname;

-- ============================================
-- 3. EXPECTED POLICIES (VERIFICATION)
-- ============================================

-- After cleanup, you should have exactly these 9 policies:

-- user_files bucket (5 policies):
-- 1. "Public can view user files" - SELECT (public read access)
-- 2. "Users can delete own user files" - DELETE
-- 3. "Users can upload own user files" - INSERT
-- 4. "Users can update own user files" - UPDATE
-- 5. "Users can view own user files" - SELECT

-- attachments bucket (4 policies):
-- 6. "Users can delete attachments for own orders" - DELETE
-- 7. "Users can upload attachments for own orders" - INSERT
-- 8. "Users can update attachments for own orders" - UPDATE
-- 9. "Users can view attachments for own orders" - SELECT

-- Count policies per bucket
SELECT 
  CASE 
    WHEN qual LIKE '%user_files%' THEN 'user_files'
    WHEN qual LIKE '%attachments%' AND qual NOT LIKE '%order-attachments%' THEN 'attachments'
    ELSE 'other/old'
  END as bucket_name,
  cmd,
  COUNT(*) as policy_count
FROM pg_policies
WHERE tablename = 'objects'
  AND schemaname = 'storage'
  AND (
    policyname LIKE '%user_files%' 
    OR policyname LIKE '%attachments%'
  )
GROUP BY bucket_name, cmd
ORDER BY bucket_name, cmd;

-- Cleanup complete!
-- You should now have clean, non-conflicting policies for both buckets.

