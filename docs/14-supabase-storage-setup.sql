-- =====================================================
-- Supabase Storage Bucket Setup for DulhaHouse Order Management
-- =====================================================
-- Execute these commands in your Supabase SQL Editor or Dashboard
-- to set up the required storage buckets
-- =====================================================

-- Note: Storage buckets are typically created via the Supabase Dashboard
-- But you can also create them via SQL using the storage.buckets table

-- =====================================================
-- Step 1: Create 'public' Bucket for Business Assets
-- =====================================================
-- This bucket stores business logos and PDF headers
-- Files are public but organized by user_id

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'public',
  'public',
  true,  -- Public bucket for business assets
  5242880,  -- 5MB file size limit
  ARRAY['image/png', 'image/jpeg', 'image/jpg', 'image/svg+xml']
)
ON CONFLICT (id) DO NOTHING;

-- =====================================================
-- Step 2: Create 'attachments' Bucket for Order Images
-- =====================================================
-- This bucket stores customer order images (private)
-- Files are organized by user_id/order_id/filename

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'attachments',
  'attachments',
  false,  -- Private bucket with RLS policies
  10485760,  -- 10MB file size limit
  ARRAY['image/png', 'image/jpeg', 'image/jpg', 'image/webp']
)
ON CONFLICT (id) DO NOTHING;

-- =====================================================
-- Step 3: Create 'user_files' Bucket (Optional)
-- =====================================================
-- This bucket stores miscellaneous user files

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'user_files',
  'user_files',
  false,  -- Private bucket
  10485760,  -- 10MB file size limit
  ARRAY['image/png', 'image/jpeg', 'image/jpg', 'application/pdf']
)
ON CONFLICT (id) DO NOTHING;

-- =====================================================
-- Step 4: Set up RLS Policies for 'public' Bucket
-- =====================================================

-- Policy: Allow authenticated users to upload to their own folder
CREATE POLICY "Users can upload to own folder in public bucket"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'public' AND
  (storage.foldername(name))[1] = auth.uid()::text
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
  (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'public' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to delete their own files
CREATE POLICY "Users can delete own files in public bucket"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'public' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- =====================================================
-- Step 5: Set up RLS Policies for 'attachments' Bucket
-- =====================================================

-- Policy: Allow authenticated users to upload attachments to their orders
CREATE POLICY "Users can upload attachments to own orders"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'attachments' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to view their own attachments
CREATE POLICY "Users can view own attachments"
ON storage.objects FOR SELECT
TO authenticated
USING (
  bucket_id = 'attachments' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to update their own attachments
CREATE POLICY "Users can update own attachments"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'attachments' AND
  (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'attachments' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to delete their own attachments
CREATE POLICY "Users can delete own attachments"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'attachments' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- =====================================================
-- Step 6: Set up RLS Policies for 'user_files' Bucket
-- =====================================================

-- Policy: Allow authenticated users to upload to their own folder
CREATE POLICY "Users can upload to own folder in user_files bucket"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'user_files' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to view their own files
CREATE POLICY "Users can view own files in user_files bucket"
ON storage.objects FOR SELECT
TO authenticated
USING (
  bucket_id = 'user_files' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to update their own files
CREATE POLICY "Users can update own files in user_files bucket"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'user_files' AND
  (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'user_files' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Allow users to delete their own files
CREATE POLICY "Users can delete own files in user_files bucket"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'user_files' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- =====================================================
-- Step 7: Verify Bucket Creation
-- =====================================================

-- Run this query to verify all buckets were created successfully
SELECT 
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types,
  created_at
FROM storage.buckets
WHERE id IN ('public', 'attachments', 'user_files')
ORDER BY created_at;

-- =====================================================
-- Step 8: Verify RLS Policies
-- =====================================================

-- Run this query to verify all storage policies were created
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

-- =====================================================
-- Alternative: Create Buckets via Dashboard (Recommended)
-- =====================================================
-- If you prefer using the Supabase Dashboard:
-- 
-- 1. Go to your Supabase Project Dashboard
-- 2. Navigate to Storage section in the left sidebar
-- 3. Click "Create a new bucket" button
-- 
-- Create these buckets with the following settings:
--
-- Bucket 1: 'public'
--   - Name: public
--   - Public bucket: YES (toggle ON)
--   - File size limit: 5 MB
--   - Allowed MIME types: image/png, image/jpeg, image/jpg, image/svg+xml
--
-- Bucket 2: 'attachments'
--   - Name: attachments
--   - Public bucket: NO (toggle OFF)
--   - File size limit: 10 MB
--   - Allowed MIME types: image/png, image/jpeg, image/jpg, image/webp
--
-- Bucket 3: 'user_files'
--   - Name: user_files
--   - Public bucket: NO (toggle OFF)
--   - File size limit: 10 MB
--   - Allowed MIME types: image/png, image/jpeg, image/jpg, application/pdf
--
-- After creating the buckets via Dashboard, you still need to run
-- Steps 4-6 above to set up the RLS policies via SQL Editor

-- =====================================================
-- Success! Storage buckets are now configured
-- =====================================================
-- Next steps:
-- 1. Verify queries above return expected results
-- 2. Test uploading files from your Flutter app
-- 3. Check that RLS policies prevent unauthorized access
-- =====================================================



