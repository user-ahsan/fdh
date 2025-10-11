# Security Implementation Guide

## Overview

This document describes the security measures implemented to prevent data leakage and ensure proper user data isolation in the Flutter Order Management System.

## Critical Security Fixes Implemented

### 1. PII Sanitization in Logs

**Problem**: Customer personally identifiable information (PII) was being logged, creating a data leakage risk.

**Solution**: Created `PiiSanitizer` service that automatically redacts sensitive information in logs.

**Implementation**:
- Location: `lib/shared/services/security/pii_sanitizer.dart`
- Integrated into: `lib/shared/services/core/detailed_logger.dart`
- Sanitizes: emails, phone numbers, names, addresses, payment amounts

**What Gets Sanitized**:
```dart
// Before
"Customer email: john.doe@example.com, Phone: 555-123-4567"

// After
"Customer email: jo***@example.com, Phone: ***4567"
```

### 2. User-Scoped Storage Paths

**Problem**: Files were stored in publicly accessible buckets without user-based folder isolation.

**Solution**: All files now use user-scoped paths: `{user_id}/{order_id}/{filename}`

**Implementation**:
- Updated: `lib/shared/services/media/image_attachment_service.dart`
- Updated: `lib/shared/services/core/settings_service.dart`

**Old Path Structure**:
```
attachments/
  └── {order_id}/
      └── photo.jpg  ❌ Accessible by anyone who knows order_id
```

**New Path Structure**:
```
attachments/
  └── {user_id}/
      └── {order_id}/
          └── photo.jpg  ✅ Protected by user ID
```

### 3. Signed URLs Instead of Public URLs

**Problem**: Files were accessible via public URLs that anyone could construct.

**Solution**: Switched to signed URLs with expiration.

**Implementation**:
```dart
// Old (INSECURE)
final publicUrl = _supabase.storage
    .from('attachments')
    .getPublicUrl(fileName);

// New (SECURE)
final signedUrl = await _supabase.storage
    .from('attachments')
    .createSignedUrl(fileName, 31536000); // 1 year expiry
```

**Benefits**:
- URLs expire after specified time
- URLs are cryptographically signed
- Cannot be guessed or enumerated
- RLS policies enforce access control

### 4. Ownership Validation Service

**Problem**: No centralized validation of resource ownership before operations.

**Solution**: Created `OwnershipValidator` service for authorization checks.

**Implementation**:
- Location: `lib/shared/services/security/ownership_validator.dart`
- Methods:
  - `assertOrderOwnership(orderId)` - Throws if user doesn't own order
  - `assertAttachmentOwnership(attachmentId)` - Validates attachment access
  - `ownsOrder(orderId)` - Boolean check without throwing
  - `requireAuthenticatedUser()` - Get current user or throw

**Usage Example**:
```dart
final validator = OwnershipValidator(_ordersDao, _supabase);

// Before file upload
await validator.assertOrderOwnership(attachment.orderId);
// Throws UnauthorizedException if user doesn't own the order

// Upload file
await uploadFile();
```

### 5. Comprehensive Row Level Security (RLS) Policies

**Problem**: Database queries could potentially access data across users if RLS not configured.

**Solution**: Created complete RLS policy SQL script.

**Implementation**:
- Location: `docs/12-supabase-security-policies.sql`
- Covers:
  - Orders table (SELECT, INSERT, UPDATE, DELETE)
  - Garments table
  - App settings table
  - Storage buckets (attachments, user_files)

**Key Policies**:

```sql
-- Users can only view their own orders
CREATE POLICY "Users can view own orders"
  ON orders FOR SELECT
  USING (auth.uid() = owner);

-- Users can only upload to their own folder
CREATE POLICY "Users can upload to own attachments folder"
  ON storage.objects FOR INSERT
  WITH CHECK (
    bucket_id = 'attachments' AND
    (storage.foldername(name))[1] = auth.uid()::text
  );
```

## Deployment Checklist

### Required Database Changes

1. **Execute RLS Policies**:
   ```bash
   # Run in Supabase SQL Editor
   psql -f docs/12-supabase-security-policies.sql
   ```

2. **Verify RLS Enabled**:
   ```sql
   SELECT tablename, rowsecurity 
   FROM pg_tables 
   WHERE schemaname = 'public';
   ```

3. **Create Storage Buckets** (if not exists):
   ```sql
   -- In Supabase Dashboard > Storage
   - Create 'attachments' bucket (NOT public)
   - Create 'user_files' bucket (NOT public)
   ```

### Migration for Existing Data

**If you have existing files in storage:**

1. **Backup Existing Files**:
   ```bash
   # List all files first
   supabase storage list attachments
   ```

2. **Move Files to User-Scoped Paths**:
   ```sql
   -- Update file paths in database
   UPDATE attachments 
   SET file_path = CONCAT(
     (SELECT owner FROM orders WHERE id = attachments.order_id),
     '/',
     order_id,
     '/',
     file_name
   );
   ```

3. **Move Physical Files** (via Supabase CLI or Dashboard):
   ```
   Old: attachments/{order_id}/photo.jpg
   New: attachments/{user_id}/{order_id}/photo.jpg
   ```

### Testing Security

**Create Two Test Accounts**:

1. **Account A**:
   - Create order with ID: `test-order-a`
   - Upload attachment
   - Note the file URL

2. **Account B**:
   - Try to access Account A's order: `SELECT * FROM orders WHERE id = 'test-order-a'`
   - Expected: Empty result (RLS blocks it)
   - Try to construct Account A's file URL
   - Expected: 403 Forbidden or 404 Not Found

3. **Storage Access Test**:
   ```dart
   // As Account B, try to access Account A's file
   final url = 'attachments/{accountA_userId}/{order_id}/photo.jpg';
   final response = await supabase.storage.from('attachments').download(url);
   // Expected: StorageException - Access denied
   ```

## Security Best Practices

### 1. Never Trust Client Input

```dart
// Always validate and sanitize
final orderId = InputValidationService.validateOrderId(userInput);
```

### 2. Always Check Authentication

```dart
final session = _supabase.auth.currentSession;
if (session == null) {
  throw UnauthorizedException('Not authenticated');
}
```

### 3. Verify Ownership Before Operations

```dart
await ownershipValidator.assertOrderOwnership(orderId);
// Now safe to proceed
```

### 4. Use Signed URLs for Sensitive Files

```dart
// Never use getPublicUrl() for user data
final signedUrl = await _supabase.storage
    .from('bucket')
    .createSignedUrl(path, expirySeconds);
```

### 5. Sanitize Logs

```dart
// Don't log raw PII
DetailedLogger.info('Order created', metadata: {
  'customerName': order.customerName, // ❌ Logs full name
});

// Metadata is automatically sanitized by PiiSanitizer
DetailedLogger.info('Order created', metadata: {
  'customerName': order.customerName, // ✅ Logs "J. D." (initials)
});
```

## Monitoring and Auditing

### 1. Enable Audit Logging

Monitor suspicious activities:
- Multiple failed authentication attempts
- Attempts to access unauthorized resources
- Unusual file access patterns

### 2. Regular Security Audits

Schedule quarterly reviews:
- Review RLS policies
- Check for new data leakage vectors
- Update security measures
- Test with penetration testing

### 3. Monitor Supabase Logs

Check for:
- RLS policy violations
- Failed storage access attempts
- Unusual query patterns

## Common Security Pitfalls to Avoid

### ❌ DON'T: Skip Ownership Validation

```dart
// BAD - Trusts client input
await deleteOrder(orderIdFromClient);
```

### ✅ DO: Always Validate

```dart
// GOOD - Validates ownership first
await validator.assertOrderOwnership(orderIdFromClient);
await deleteOrder(orderIdFromClient);
```

### ❌ DON'T: Use Public Storage

```dart
// BAD - Anyone can access
await supabase.storage.from('public-bucket').upload(path, file);
```

### ✅ DO: Use Private Buckets + RLS

```dart
// GOOD - Protected by RLS
await supabase.storage.from('attachments').upload(userPath, file);
```

### ❌ DON'T: Log Sensitive Data

```dart
// BAD - Logs customer phone number
print('Customer phone: ${customer.phone}');
```

### ✅ DO: Sanitize Before Logging

```dart
// GOOD - PII is automatically sanitized
DetailedLogger.info('Customer contact', metadata: {
  'phone': customer.phone, // Becomes "***1234"
});
```

## Security Incident Response

If a security breach is suspected:

1. **Immediate Actions**:
   - Revoke affected user sessions
   - Rotate API keys if compromised
   - Review access logs

2. **Investigation**:
   - Check Supabase audit logs
   - Review application logs
   - Identify scope of breach

3. **Remediation**:
   - Patch vulnerability
   - Notify affected users
   - Update security policies

4. **Prevention**:
   - Update this document
   - Add tests for the vulnerability
   - Train team on new measures

## Support and Questions

For security concerns:
1. Review this document
2. Check RLS policies are active
3. Verify signed URLs are being used
4. Test with multiple user accounts

## Version History

- v1.0 (2024-10) - Initial security implementation
  - PII sanitization
  - User-scoped storage paths
  - Signed URLs
  - RLS policies
  - Ownership validation

