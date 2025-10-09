-- Supabase Storage Buckets Setup
-- Run this SQL script in your Supabase SQL editor to create required storage buckets
-- This will create buckets for user files and order attachments

-- ============================================
-- 1. CREATE STORAGE BUCKETS
-- ============================================

-- Create 'user_files' bucket for business logos and PDF headers
-- Public bucket so files can be accessed via public URLs
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'user_files',
  'user_files',
  true,
  10485760, -- 10MB limit
  ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/gif', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
  public = true,
  file_size_limit = 10485760,
  allowed_mime_types = ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/gif', 'image/webp', 'application/pdf'];

-- Create 'attachments' bucket for order attachments
-- Private bucket with RLS policies
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'attachments',
  'attachments',
  false,
  52428800, -- 50MB limit
  ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/gif', 'image/webp', 'image/bmp', 'image/svg+xml', 'application/pdf', 'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'text/plain']
)
ON CONFLICT (id) DO UPDATE SET
  public = false,
  file_size_limit = 52428800,
  allowed_mime_types = ARRAY['image/jpeg', 'image/jpg', 'image/png', 'image/gif', 'image/webp', 'image/bmp', 'image/svg+xml', 'application/pdf', 'application/msword', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'text/plain'];

-- ============================================
-- 2. CREATE RLS POLICIES FOR 'user_files' BUCKET
-- ============================================

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can upload own user files" ON storage.objects;
DROP POLICY IF EXISTS "Users can view own user files" ON storage.objects;
DROP POLICY IF EXISTS "Users can update own user files" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete own user files" ON storage.objects;
DROP POLICY IF EXISTS "Public can view user files" ON storage.objects;

-- Allow authenticated users to upload files to their own folder in user_files bucket
-- Files are stored with naming convention: business_logo_{user_id}_* or pdf_header_{user_id}_*
CREATE POLICY "Users can upload own user files" ON storage.objects
  FOR INSERT
  WITH CHECK (
    bucket_id = 'user_files' 
    AND auth.uid() IS NOT NULL
    AND (
      name LIKE 'business_logo_' || auth.uid()::text || '%'
      OR name LIKE 'pdf_header_' || auth.uid()::text || '%'
    )
  );

-- Allow authenticated users to view their own files
CREATE POLICY "Users can view own user files" ON storage.objects
  FOR SELECT
  USING (
    bucket_id = 'user_files' 
    AND auth.uid() IS NOT NULL
    AND (
      name LIKE 'business_logo_' || auth.uid()::text || '%'
      OR name LIKE 'pdf_header_' || auth.uid()::text || '%'
    )
  );

-- Allow public access to view files (since bucket is public)
CREATE POLICY "Public can view user files" ON storage.objects
  FOR SELECT
  USING (bucket_id = 'user_files');

-- Allow authenticated users to update their own files
CREATE POLICY "Users can update own user files" ON storage.objects
  FOR UPDATE
  USING (
    bucket_id = 'user_files' 
    AND auth.uid() IS NOT NULL
    AND (
      name LIKE 'business_logo_' || auth.uid()::text || '%'
      OR name LIKE 'pdf_header_' || auth.uid()::text || '%'
    )
  )
  WITH CHECK (
    bucket_id = 'user_files' 
    AND auth.uid() IS NOT NULL
    AND (
      name LIKE 'business_logo_' || auth.uid()::text || '%'
      OR name LIKE 'pdf_header_' || auth.uid()::text || '%'
    )
  );

-- Allow authenticated users to delete their own files
CREATE POLICY "Users can delete own user files" ON storage.objects
  FOR DELETE
  USING (
    bucket_id = 'user_files' 
    AND auth.uid() IS NOT NULL
    AND (
      name LIKE 'business_logo_' || auth.uid()::text || '%'
      OR name LIKE 'pdf_header_' || auth.uid()::text || '%'
    )
  );

-- ============================================
-- 3. CREATE RLS POLICIES FOR 'attachments' BUCKET
-- ============================================

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can upload attachments for own orders" ON storage.objects;
DROP POLICY IF EXISTS "Users can view attachments for own orders" ON storage.objects;
DROP POLICY IF EXISTS "Users can update attachments for own orders" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete attachments for own orders" ON storage.objects;

-- Allow authenticated users to upload attachments
-- Files are stored with user ID in the path
CREATE POLICY "Users can upload attachments for own orders" ON storage.objects
  FOR INSERT
  WITH CHECK (
    bucket_id = 'attachments' 
    AND auth.uid() IS NOT NULL
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

-- Allow authenticated users to view their own attachments
CREATE POLICY "Users can view attachments for own orders" ON storage.objects
  FOR SELECT
  USING (
    bucket_id = 'attachments' 
    AND auth.uid() IS NOT NULL
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

-- Allow authenticated users to update their own attachments
CREATE POLICY "Users can update attachments for own orders" ON storage.objects
  FOR UPDATE
  USING (
    bucket_id = 'attachments' 
    AND auth.uid() IS NOT NULL
    AND (storage.foldername(name))[1] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'attachments' 
    AND auth.uid() IS NOT NULL
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

-- Allow authenticated users to delete their own attachments
CREATE POLICY "Users can delete attachments for own orders" ON storage.objects
  FOR DELETE
  USING (
    bucket_id = 'attachments' 
    AND auth.uid() IS NOT NULL
    AND (storage.foldername(name))[1] = auth.uid()::text
  );

-- ============================================
-- 4. VERIFICATION QUERIES
-- ============================================

-- Check that buckets were created successfully
SELECT id, name, public, file_size_limit, allowed_mime_types, created_at
FROM storage.buckets
WHERE id IN ('user_files', 'attachments')
ORDER BY id;

-- Check storage policies
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual
FROM pg_policies
WHERE tablename = 'objects'
  AND (
    policyname LIKE '%user_files%' 
    OR policyname LIKE '%attachments%'
  )
ORDER BY policyname;

-- Setup complete!
-- The following storage buckets are now available:
-- 1. 'user_files' - For business logos and PDF headers (public access)
-- 2. 'attachments' - For order attachments (private, user-scoped access)

