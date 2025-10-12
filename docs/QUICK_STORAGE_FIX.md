# Quick Fix: Create Storage Buckets

Your app is failing because the storage buckets don't exist yet. The RLS policies are there, but not the actual buckets.

## Step 1: Verify Buckets Don't Exist

Run this query in your Supabase SQL Editor:

```sql
SELECT id, name, public, file_size_limit, created_at
FROM storage.buckets
ORDER BY created_at;
```

If you see empty results or missing `public`, `attachments`, and `user_files`, continue to Step 2.

## Step 2: Create Buckets (EASIEST METHOD - Use Dashboard)

### Go to Supabase Dashboard → Storage

1. **Create 'public' bucket:**
   - Click "New bucket"
   - Name: `public`
   - Public bucket: **ON** (toggle enabled)
   - Click "Create bucket"

2. **Create 'attachments' bucket:**
   - Click "New bucket"
   - Name: `attachments`
   - Public bucket: **OFF** (toggle disabled)
   - Click "Create bucket"

3. **Create 'user_files' bucket:**
   - Click "New bucket"
   - Name: `user_files`
   - Public bucket: **OFF** (toggle disabled)
   - Click "Create bucket"

## Step 3: Verify Buckets Were Created

Run this query again:

```sql
SELECT id, name, public, file_size_limit, created_at
FROM storage.buckets
ORDER BY created_at;
```

You should see all three buckets listed.

## Step 4: Test Your App

Restart your Flutter app and try uploading the header/logo again. The error should be gone!

## Alternative: Create Buckets via SQL (if Dashboard doesn't work)

If you prefer SQL, run this in the SQL Editor:

```sql
-- Create public bucket
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'public',
  'public',
  true,
  5242880,  -- 5MB
  ARRAY['image/png', 'image/jpeg', 'image/jpg', 'image/svg+xml']
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Create attachments bucket
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'attachments',
  'attachments',
  false,
  10485760,  -- 10MB
  ARRAY['image/png', 'image/jpeg', 'image/jpg', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Create user_files bucket
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'user_files',
  'user_files',
  false,
  10485760,  -- 10MB
  ARRAY['image/png', 'image/jpeg', 'image/jpg', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;
```

## About the Policies

The policies you showed me are already set up (though there are some duplicates). Once the buckets are created, those policies will work correctly.

You can optionally clean up duplicate policies later, but it's not urgent - they won't cause problems.

