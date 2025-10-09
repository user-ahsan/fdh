-- Supabase Storage Policies - Final Verification
-- This script shows all current policies and helps identify any remaining issues

-- ============================================
-- 1. LIST ALL CURRENT STORAGE POLICIES
-- ============================================

-- Show all policies with their full details
SELECT 
  policyname,
  cmd,
  COALESCE(qual, 'N/A') as qual_condition,
  COALESCE(with_check, 'N/A') as with_check_condition,
  roles
FROM pg_policies
WHERE tablename = 'objects'
  AND schemaname = 'storage'
  AND (
    policyname LIKE '%user_files%' 
    OR policyname LIKE '%attachments%'
  )
ORDER BY cmd, policyname;

-- ============================================
-- 2. COUNT POLICIES BY BUCKET AND OPERATION
-- ============================================

-- Count using both qual and with_check columns
SELECT 
  CASE 
    WHEN (qual LIKE '%user_files%' OR with_check LIKE '%user_files%') THEN 'user_files'
    WHEN (qual LIKE '%attachments%' OR with_check LIKE '%attachments%') 
         AND (qual NOT LIKE '%order-attachments%' AND COALESCE(with_check, '') NOT LIKE '%order-attachments%') 
         THEN 'attachments'
    ELSE 'unknown/old'
  END as bucket_name,
  cmd,
  COUNT(*) as policy_count,
  string_agg(policyname, ', ' ORDER BY policyname) as policy_names
FROM pg_policies
WHERE tablename = 'objects'
  AND schemaname = 'storage'
  AND (
    policyname LIKE '%user_files%' 
    OR policyname LIKE '%attachments%'
  )
GROUP BY bucket_name, cmd
ORDER BY bucket_name, cmd;

-- ============================================
-- 3. EXPECTED RESULT
-- ============================================

-- You should see exactly this:
-- 
-- bucket_name  | cmd    | policy_count | policy_names
-- -------------+--------+--------------+--------------------------------------------
-- attachments  | DELETE | 1            | Users can delete attachments for own orders
-- attachments  | INSERT | 1            | Users can upload attachments for own orders
-- attachments  | SELECT | 1            | Users can view attachments for own orders
-- attachments  | UPDATE | 1            | Users can update attachments for own orders
-- user_files   | DELETE | 1            | Users can delete own user files
-- user_files   | INSERT | 1            | Users can upload own user files
-- user_files   | SELECT | 2            | Public can view user files, Users can view own user files
-- user_files   | UPDATE | 1            | Users can update own user files
--
-- Total: 9 policies across 2 buckets

-- ============================================
-- 4. FINAL CHECK: COUNT TOTAL POLICIES
-- ============================================

SELECT 
  COUNT(*) as total_policies,
  CASE 
    WHEN COUNT(*) = 9 THEN '✅ CORRECT - All policies configured properly'
    WHEN COUNT(*) < 9 THEN '❌ MISSING - Some policies are missing'
    ELSE '⚠️ EXTRA - Too many policies, may have duplicates'
  END as status
FROM pg_policies
WHERE tablename = 'objects'
  AND schemaname = 'storage'
  AND (
    policyname LIKE '%user_files%' 
    OR policyname LIKE '%attachments%'
  );

-- ============================================
-- 5. TEST BUCKET ACCESSIBILITY
-- ============================================

-- Verify both buckets exist and are configured correctly
SELECT 
  id,
  name,
  public,
  file_size_limit,
  array_length(allowed_mime_types, 1) as mime_type_count,
  CASE 
    WHEN id = 'user_files' AND public = true THEN '✅ user_files (public)'
    WHEN id = 'attachments' AND public = false THEN '✅ attachments (private)'
    ELSE '⚠️ Check configuration'
  END as status
FROM storage.buckets
WHERE id IN ('user_files', 'attachments')
ORDER BY id;

-- Verification complete!

