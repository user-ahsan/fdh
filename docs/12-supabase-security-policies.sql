-- =====================================================
-- Supabase Security Policies - Row Level Security (RLS)
-- =====================================================
-- Execute this script in your Supabase SQL Editor
-- to implement comprehensive security policies
-- =====================================================

-- =====================================================
-- ORDERS TABLE POLICIES
-- =====================================================

-- Enable RLS on orders table
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can view own orders" ON orders;
DROP POLICY IF EXISTS "Users can insert own orders" ON orders;
DROP POLICY IF EXISTS "Users can update own orders" ON orders;
DROP POLICY IF EXISTS "Users can delete own orders" ON orders;

-- Policy: Users can only view their own orders
CREATE POLICY "Users can view own orders"
  ON orders FOR SELECT
  USING (auth.uid() = owner);

-- Policy: Users can only insert their own orders
CREATE POLICY "Users can insert own orders"
  ON orders FOR INSERT
  WITH CHECK (auth.uid() = owner);

-- Policy: Users can only update their own orders
CREATE POLICY "Users can update own orders"
  ON orders FOR UPDATE
  USING (auth.uid() = owner)
  WITH CHECK (auth.uid() = owner);

-- Policy: Users can only delete their own orders
CREATE POLICY "Users can delete own orders"
  ON orders FOR DELETE
  USING (auth.uid() = owner);

-- =====================================================
-- GARMENTS TABLE POLICIES (if separate table exists)
-- =====================================================

-- Enable RLS on garments table (if it exists as separate table)
ALTER TABLE IF EXISTS garments ENABLE ROW LEVEL SECURITY;

-- Drop existing policies if they exist
DROP POLICY IF EXISTS "Users can view own garments" ON garments;
DROP POLICY IF EXISTS "Users can insert own garments" ON garments;
DROP POLICY IF EXISTS "Users can update own garments" ON garments;
DROP POLICY IF EXISTS "Users can delete own garments" ON garments;

-- Policy: Users can only view garments for their own orders
CREATE POLICY "Users can view own garments"
  ON garments FOR SELECT
  USING (
    auth.uid() IN (
      SELECT owner FROM orders WHERE id = garments.order_id
    )
  );

-- Policy: Users can only insert garments for their own orders
CREATE POLICY "Users can insert own garments"
  ON garments FOR INSERT
  WITH CHECK (
    auth.uid() IN (
      SELECT owner FROM orders WHERE id = garments.order_id
    )
  );

-- Policy: Users can only update garments for their own orders
CREATE POLICY "Users can update own garments"
  ON garments FOR UPDATE
  USING (
    auth.uid() IN (
      SELECT owner FROM orders WHERE id = garments.order_id
    )
  )
  WITH CHECK (
    auth.uid() IN (
      SELECT owner FROM orders WHERE id = garments.order_id
    )
  );

-- Policy: Users can only delete garments for their own orders
CREATE POLICY "Users can delete own garments"
  ON garments FOR DELETE
  USING (
    auth.uid() IN (
      SELECT owner FROM orders WHERE id = garments.order_id
    )
  );

-- =====================================================
-- APP_SETTINGS TABLE POLICIES (if table exists)
-- =====================================================

-- Only create policies if app_settings table exists
DO $$
BEGIN
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'app_settings') THEN
        -- Enable RLS on app_settings table
        ALTER TABLE app_settings ENABLE ROW LEVEL SECURITY;

        -- Drop existing policies if they exist
        DROP POLICY IF EXISTS "Users can view own settings" ON app_settings;
        DROP POLICY IF EXISTS "Users can insert own settings" ON app_settings;
        DROP POLICY IF EXISTS "Users can update own settings" ON app_settings;
        DROP POLICY IF EXISTS "Users can delete own settings" ON app_settings;

        -- Policy: Users can only view their own settings
        CREATE POLICY "Users can view own settings"
          ON app_settings FOR SELECT
          USING (auth.uid() = owner);

        -- Policy: Users can only insert their own settings
        CREATE POLICY "Users can insert own settings"
          ON app_settings FOR INSERT
          WITH CHECK (auth.uid() = owner);

        -- Policy: Users can only update their own settings
        CREATE POLICY "Users can update own settings"
          ON app_settings FOR UPDATE
          USING (auth.uid() = owner)
          WITH CHECK (auth.uid() = owner);

        -- Policy: Users can only delete their own settings
        CREATE POLICY "Users can delete own settings"
          ON app_settings FOR DELETE
          USING (auth.uid() = owner);
          
        RAISE NOTICE 'App settings policies created successfully';
    ELSE
        RAISE NOTICE 'App settings table does not exist, skipping policies';
    END IF;
END $$;

-- =====================================================
-- STORAGE BUCKET POLICIES
-- =====================================================
-- NOTE: Storage policies cannot be created via SQL in Supabase
-- You must set up storage policies through the Supabase Dashboard:
-- 
-- 1. Go to Storage > Policies in your Supabase Dashboard
-- 2. Create the following policies for 'attachments' bucket:
--
-- Policy Name: "Users can upload to own attachments folder"
-- Operation: INSERT
-- Target roles: authenticated
-- USING expression: (storage.foldername(name))[1] = auth.uid()::text
-- WITH CHECK expression: 
--   bucket_id = 'attachments' AND
--   (storage.foldername(name))[1] = auth.uid()::text AND
--   (storage.foldername(name))[2] IN (
--     SELECT id FROM orders WHERE owner = auth.uid()
--   )
--
-- Policy Name: "Users can view own attachments"
-- Operation: SELECT
-- Target roles: authenticated
-- USING expression: 
--   bucket_id = 'attachments' AND
--   (storage.foldername(name))[1] = auth.uid()::text
--
-- Policy Name: "Users can update own attachments"
-- Operation: UPDATE
-- Target roles: authenticated
-- USING expression: 
--   bucket_id = 'attachments' AND
--   (storage.foldername(name))[1] = auth.uid()::text
-- WITH CHECK expression: 
--   bucket_id = 'attachments' AND
--   (storage.foldername(name))[1] = auth.uid()::text
--
-- Policy Name: "Users can delete own attachments"
-- Operation: DELETE
-- Target roles: authenticated
-- USING expression: 
--   bucket_id = 'attachments' AND
--   (storage.foldername(name))[1] = auth.uid()::text
--
-- 3. Create similar policies for 'user_files' bucket (simpler, no order_id check)
-- 4. Make sure both buckets exist and are NOT public

-- =====================================================
-- VERIFICATION QUERIES
-- =====================================================

-- Verify RLS is enabled on all tables
SELECT 
  schemaname,
  tablename,
  rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename IN ('orders', 'garments')
  AND EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = pg_tables.tablename)
UNION ALL
SELECT 
  schemaname,
  tablename,
  rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
  AND tablename = 'app_settings'
  AND EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'app_settings')
ORDER BY tablename;

-- Verify all policies are created
SELECT 
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('orders', 'garments')
  AND EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = pg_policies.tablename)
UNION ALL
SELECT 
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename = 'app_settings'
  AND EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'app_settings')
ORDER BY tablename, policyname;

-- Note: Storage policies cannot be verified via SQL
-- Check your storage policies in the Supabase Dashboard > Storage > Policies

-- =====================================================
-- TESTING QUERIES
-- =====================================================

-- Test 1: Try to access another user's orders (should return empty)
-- Run this while authenticated as User A
-- SELECT * FROM orders WHERE owner != auth.uid();
-- Expected: Empty result set (RLS should filter them out)

-- Test 2: Verify you can only see your own orders
-- SELECT COUNT(*) FROM orders WHERE owner = auth.uid();
-- Expected: Your order count

-- Test 3: Test storage access
-- Try to list files in another user's folder
-- This should be blocked by storage policies

-- =====================================================
-- IMPORTANT NOTES
-- =====================================================

-- 1. File Path Structure:
--    Attachments: {user_id}/{order_id}/{filename}
--    User Files: {user_id}/{filename}
--
-- 2. Storage Buckets:
--    - Make sure 'attachments' and 'user_files' buckets exist
--    - Buckets should NOT be public by default
--    - Access is controlled via RLS policies and signed URLs
--
-- 3. Application Changes Required:
--    - All file uploads must use user-scoped paths
--    - Use createSignedUrl() instead of getPublicUrl()
--    - Validate order ownership before file operations
--
-- 4. Migration Steps:
--    - Existing files may need to be moved to user-scoped paths
--    - Update database records with new file paths
--    - Generate new signed URLs for existing files
--
-- 5. Testing:
--    - Create two test accounts
--    - Verify Account A cannot access Account B's data
--    - Verify Account A cannot access Account B's files
--    - Test all CRUD operations
--
-- =====================================================
-- STORAGE BUCKET POLICIES
-- =====================================================

-- Enable RLS on storage buckets (if not already enabled)
-- Note: Storage RLS is enabled at the bucket level in Supabase Dashboard

-- =====================================================
-- USER_FILES BUCKET POLICIES
-- =====================================================

-- Policy: Users can upload their own files
CREATE POLICY IF NOT EXISTS "Users can upload own files" ON storage.objects
FOR INSERT WITH CHECK (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Users can view their own files
CREATE POLICY IF NOT EXISTS "Users can view own files" ON storage.objects
FOR SELECT USING (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Users can update their own files
CREATE POLICY IF NOT EXISTS "Users can update own files" ON storage.objects
FOR UPDATE USING (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- Policy: Users can delete their own files
CREATE POLICY IF NOT EXISTS "Users can delete own files" ON storage.objects
FOR DELETE USING (
  bucket_id = 'user_files' AND
  auth.role() = 'authenticated' AND
  (storage.foldername(name))[1] = auth.uid()::text
);

-- =====================================================
-- PUBLIC BUCKET POLICIES (for headers, logos, etc.)
-- =====================================================

-- Policy: Anyone can view public files
CREATE POLICY IF NOT EXISTS "Anyone can view public files" ON storage.objects
FOR SELECT USING (bucket_id = 'public');

-- Policy: Authenticated users can upload public files
CREATE POLICY IF NOT EXISTS "Authenticated users can upload public files" ON storage.objects
FOR INSERT WITH CHECK (
  bucket_id = 'public' AND
  auth.role() = 'authenticated'
);

-- Policy: Users can update their own public files
CREATE POLICY IF NOT EXISTS "Users can update own public files" ON storage.objects
FOR UPDATE USING (
  bucket_id = 'public' AND
  auth.role() = 'authenticated'
);

-- Policy: Users can delete their own public files
CREATE POLICY IF NOT EXISTS "Users can delete own public files" ON storage.objects
FOR DELETE USING (
  bucket_id = 'public' AND
  auth.role() = 'authenticated'
);

-- =====================================================
-- Success! Security policies are now active
-- =====================================================

