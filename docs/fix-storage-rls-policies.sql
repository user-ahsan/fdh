-- =====================================================
-- Fix Storage RLS Policies for File Upload Issues
-- =====================================================
-- This script fixes the row-level security policies that are causing
-- "new row violates row-level security policy" errors during file uploads
-- =====================================================

-- First, drop ALL existing storage policies to avoid conflicts
DROP POLICY IF EXISTS "Users can upload to own folder in public bucket" ON storage.objects;
DROP POLICY IF EXISTS "Public files are publicly accessible" ON storage.objects;
DROP POLICY IF EXISTS "Users can update own files in public bucket" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete own files in public bucket" ON storage.objects;
DROP POLICY IF EXISTS "Users can upload attachments to own orders" ON storage.objects;
DROP POLICY IF EXISTS "Users can view own attachments" ON storage.objects;
DROP POLICY IF EXISTS "Users can update own attachments" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete own attachments" ON storage.objects;
DROP POLICY IF EXISTS "Users can upload to own folder in user_files bucket" ON storage.objects;
DROP POLICY IF EXISTS "Users can view own files in user_files bucket" ON storage.objects;
DROP POLICY IF EXISTS "Users can update own files in user_files bucket" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete own files in user_files bucket" ON storage.objects;

-- Also drop any other policies that might exist
DROP POLICY IF EXISTS "Allow authenticated users to access buckets" ON storage.buckets;
DROP POLICY IF EXISTS "Enable insert for authenticated users only" ON storage.objects;
DROP POLICY IF EXISTS "Enable read access for own buckets" ON storage.objects;
DROP POLICY IF EXISTS "Enable update for users based on user_id" ON storage.objects;
DROP POLICY IF EXISTS "Enable delete for users based on user_id" ON storage.objects;

-- =====================================================
-- STORAGE BUCKETS TABLE POLICIES
-- =====================================================

-- Policy: Allow authenticated users to view buckets
CREATE POLICY "Allow authenticated users to view buckets"
ON storage.buckets FOR SELECT
TO authenticated
USING (true);

-- Policy: Allow service role to manage buckets (for admin operations)
CREATE POLICY "Allow service role to manage buckets"
ON storage.buckets FOR ALL
TO service_role
USING (true);

-- =====================================================
-- PUBLIC BUCKET POLICIES (for logos and headers)
-- =====================================================

-- Policy: Allow authenticated users to upload to their own folder
CREATE POLICY "Users can upload to own folder in public bucket"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'public' AND
  auth.role() = 'authenticated' AND
  (
    -- Allow uploads to user_id/ folder (for any subfolder structure)
    (storage.foldername(name))[1] = auth.uid()::text
  )
);

-- Policy: Allow public read access to all files
CREATE POLICY "Public files are publicly accessible"
ON storage.objects FOR SELECT
TO public
USING (bucket_id = 'public');

-- Policy: Allow users to update their own files
CREATE POLICY "Users can update own files in public bucket"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'public' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'public' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to delete their own files
CREATE POLICY "Users can delete own files in public bucket"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'public' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- =====================================================
-- ATTACHMENTS BUCKET POLICIES (for order images)
-- =====================================================

-- Policy: Allow authenticated users to upload attachments to their orders
CREATE POLICY "Users can upload attachments to own orders"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'attachments' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to view their own attachments
CREATE POLICY "Users can view own attachments"
ON storage.objects FOR SELECT
TO authenticated
USING (
  bucket_id = 'attachments' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to update their own attachments
CREATE POLICY "Users can update own attachments"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'attachments' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'attachments' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to delete their own attachments
CREATE POLICY "Users can delete own attachments"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'attachments' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- =====================================================
-- USER_FILES BUCKET POLICIES (for miscellaneous files)
-- =====================================================

-- Policy: Allow authenticated users to upload to their own folder
CREATE POLICY "Users can upload to own folder in user_files bucket"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to view their own files
CREATE POLICY "Users can view own files in user_files bucket"
ON storage.objects FOR SELECT
TO authenticated
USING (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to update their own files
CREATE POLICY "Users can update own files in user_files bucket"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to delete their own files
CREATE POLICY "Users can delete own files in user_files bucket"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- =====================================================
-- VERIFICATION QUERIES
-- =====================================================

-- Verify all policies were created
SELECT 
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual
FROM pg_policies 
WHERE tablename = 'objects' 
  AND schemaname = 'storage'
ORDER BY policyname;

-- Test the folder parsing function with your actual paths
SELECT
  'headers/d017eca1-5356-4278-a55d-e6aa9f4c5308/header_1760228448827.png' as test_path,
  storage.foldername('headers/d017eca1-5356-4278-a55d-e6aa9f4c5308/header_1760228448827.png') as folders,
  (storage.foldername('headers/d017eca1-5356-4278-a55d-e6aa9f4c5308/header_1760228448827.png'))[0] as first_folder,
  (storage.foldername('headers/d017eca1-5356-4278-a55d-e6aa9f4c5308/header_1760228448827.png'))[1] as second_folder;

-- Also test other common patterns
SELECT
  'business_logos/d017eca1-5356-4278-a55d-e6aa9f4c5308/logo.png' as business_logo_path,
  storage.foldername('business_logos/d017eca1-5356-4278-a55d-e6aa9f4c5308/logo.png') as logo_folders,
  (storage.foldername('business_logos/d017eca1-5356-4278-a55d-e6aa9f4c5308/logo.png'))[0] as logo_first,
  (storage.foldername('business_logos/d017eca1-5356-4278-a55d-e6aa9f4c5308/logo.png'))[1] as logo_second;

-- =====================================================
-- NOTES
-- =====================================================
-- 1. Updated policies to be more permissive - now allows any subfolder under user_id
-- 2. Added policies for storage.buckets table to prevent access issues
-- 3. Added comprehensive policy cleanup to remove conflicting policies
-- 4. Added debugging queries to help troubleshoot issues
-- 5. Run this script in your Supabase SQL Editor
-- 6. Test file uploads after applying these policies
-- 7. If still failing, use the debug-storage-setup.sql for troubleshooting
-- =====================================================

