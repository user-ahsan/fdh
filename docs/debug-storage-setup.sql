-- =====================================================
-- Additional Storage Setup Commands
-- =====================================================
-- Run these commands if the RLS policies still don't work
-- =====================================================

-- Ensure RLS is enabled on storage.objects table
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;

-- Ensure RLS is enabled on storage.buckets table
ALTER TABLE storage.buckets ENABLE ROW LEVEL SECURITY;

-- =====================================================
-- DEBUGGING COMMANDS - Run these to troubleshoot
-- =====================================================

-- Check current user and role
SELECT
  auth.uid() as current_user_id,
  auth.role() as current_role,
  current_setting('role') as current_setting_role;

-- Test the exact folder structure from your error
SELECT
  'headers/d017eca1-5356-4278-a55d-e6aa9f4c5308/header_1760228448827.png' as test_path,
  storage.foldername('headers/d017eca1-5356-4278-a55d-e6aa9f4c5308/header_1760228448827.png') as folders,
  (storage.foldername('headers/d017eca1-5356-4278-a55d-e6aa9f4c5308/header_1760228448827.png'))[0] as first_folder,
  (storage.foldername('headers/d017eca1-5356-4278-a55d-e6aa9f4c5308/header_1760228448827.png'))[1] as second_folder;

-- Check if buckets exist
SELECT * FROM storage.buckets WHERE id IN ('public', 'attachments', 'user_files');

-- Check current policies
SELECT
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual
FROM pg_policies
WHERE tablename IN ('objects', 'buckets')
  AND schemaname = 'storage'
ORDER BY tablename, policyname;

-- Create a simple policy for buckets (if needed)
CREATE POLICY IF NOT EXISTS "Allow authenticated users to access buckets"
ON storage.buckets FOR ALL
TO authenticated
USING (true);

-- =====================================================
-- EMERGENCY TEMPORARY POLICY (Use only for testing!)
-- =====================================================
-- This policy allows everything temporarily to test if RLS is the issue
-- DROP POLICY IF EXISTS "TEMPORARY_ALLOW_ALL" ON storage.objects;
-- CREATE POLICY "TEMPORARY_ALLOW_ALL"
-- ON storage.objects FOR ALL
-- TO authenticated
-- USING (true)
-- WITH CHECK (true);

-- To remove the temporary policy after testing:
-- DROP POLICY IF EXISTS "TEMPORARY_ALLOW_ALL" ON storage.objects;

-- =====================================================
-- Debug Queries
-- =====================================================

-- Check if RLS is enabled
SELECT 
  schemaname,
  tablename,
  rowsecurity
FROM pg_tables 
WHERE schemaname = 'storage' 
  AND tablename IN ('objects', 'buckets');

-- Check current user context
SELECT 
  auth.uid() as current_user_id,
  auth.role() as current_role;

-- Test folder parsing with actual paths
SELECT 
  'business_logos/d017eca1-5356-4278-a55d-e6aa9f4c5308/logo.png' as test_path,
  storage.foldername('business_logos/d017eca1-5356-4278-a55d-e6aa9f4c5308/logo.png') as folders,
  (storage.foldername('business_logos/d017eca1-5356-4278-a55d-e6aa9f4c5308/logo.png'))[0] as first_folder,
  (storage.foldername('business_logos/d017eca1-5356-4278-a55d-e6aa9f4c5308/logo.png'))[1] as second_folder;

-- =====================================================

