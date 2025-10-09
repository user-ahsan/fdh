# Storage Buckets Setup Summary

## Issue Identified
The application was throwing `StorageException: Bucket not found (404)` errors for:
- Business logo uploads
- PDF header uploads

## Root Cause
Two required Supabase storage buckets were missing:
1. **`user_files`** - For business logos and PDF headers
2. **`attachments`** - For order attachments

## Solution Implemented

### Files Created

#### 1. `supabase_storage_buckets_setup.sql`
Creates both required storage buckets with proper configuration and RLS policies.

#### 2. `supabase_storage_cleanup_policies.sql`
Removes old/redundant policies that may cause conflicts.

### Current Status

✅ **Buckets Created Successfully**
- `user_files` bucket (public, 10MB limit)
- `attachments` bucket (private, 50MB limit)

⚠️ **Policies Need Cleanup**
You currently have 20 policies, including some redundant ones. The expected count is **9 policies**.

## Action Required

### Step 1: Run Cleanup Script
Execute the cleanup script in your Supabase SQL Editor:

```sql
-- Copy and run supabase_storage_cleanup_policies.sql
```

This will remove:
- 3 old policies for deprecated `order-attachments` bucket
- 4 duplicate policies with generic names
- 4 overly permissive policies (attachments-*-auth/public)

### Step 2: Verify Expected Policies

After cleanup, you should have exactly **9 policies**:

#### user_files bucket (5 policies):
1. ✅ "Public can view user files" - SELECT (public read)
2. ✅ "Users can delete own user files" - DELETE
3. ✅ "Users can upload own user files" - INSERT
4. ✅ "Users can update own user files" - UPDATE
5. ✅ "Users can view own user files" - SELECT

#### attachments bucket (4 policies):
6. ✅ "Users can delete attachments for own orders" - DELETE
7. ✅ "Users can upload attachments for own orders" - INSERT
8. ✅ "Users can update attachments for own orders" - UPDATE
9. ✅ "Users can view attachments for own orders" - SELECT

## Expected Behavior After Fix

### Business Logo Upload
- Files stored as: `business_logo_{user_id}_{timestamp}.{ext}`
- Public URL accessible for printing
- User can only manage their own logos

### PDF Header Upload
- Files stored as: `pdf_header_{user_id}_{timestamp}.pdf`
- Public URL accessible for PDF generation
- User can only manage their own headers

### Order Attachments
- Files stored in user folders: `{user_id}/{order_id}/{filename}`
- Private access (only owner can view)
- Supports images, PDFs, documents

## Security

All policies enforce Row Level Security (RLS):
- Users can only access files they own
- User ID is embedded in filename/path
- `user_files` bucket has public read for sharing
- `attachments` bucket is fully private

## Testing

After running the cleanup script, test the functionality:
1. Upload a business logo (Settings → Business Details)
2. Upload a PDF header (Settings → Printing)
3. Attach images to an order
4. Verify no "Bucket not found" errors

## Troubleshooting

If you still see errors after cleanup:
1. Verify buckets exist: Check Storage section in Supabase dashboard
2. Verify policies: Run verification query from cleanup script
3. Check authentication: Ensure user is logged in
4. Check file size: user_files max 10MB, attachments max 50MB
5. Check MIME types: See allowed types in bucket configuration

## Migration Notes

- Old bucket name `order-attachments` is being phased out
- New standard: `attachments` (matches code convention)
- All new uploads will use the correct buckets
- Existing files in old buckets will continue to work until migrated

