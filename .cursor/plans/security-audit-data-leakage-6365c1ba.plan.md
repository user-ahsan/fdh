<!-- 6365c1ba-b9c5-411f-9658-5d99b2a8db11 d855a14b-d34f-4338-8305-dc90377e0173 -->
# Security Audit: Data Leakage & User Isolation Analysis

## Executive Summary

After thorough examination of the codebase, I've identified **several critical security vulnerabilities** that could lead to user data leakage. While the application has good authentication and input validation, there are significant gaps in data isolation at the storage and database query levels.

## Critical Vulnerabilities Found

### 🔴 CRITICAL: Public Storage Bucket Without Access Control

**Location**: `lib/shared/services/media/image_attachment_service.dart:272-288`

**Issue**: Files are uploaded to Supabase storage buckets (`attachments`, `user_files`) and **public URLs are generated**, but there's no evidence of:

- Row Level Security (RLS) policies on storage buckets
- User-based folder isolation enforcement
- Access token validation for file downloads

**Current Code**:

```dart
// Files organized by orderId only, no user ownership check
final fileName = '${attachment.orderId}/${attachment.fileName}';
await _supabase.storage.from(_storageBucketName).uploadBinary(fileName, fileBytes);
final publicUrl = _supabase.storage.from(_storageBucketName).getPublicUrl(fileName);
```

**Risk**: Any user who knows another user's `orderId` can construct the file path and access their attachments via public URL.

**Attack Vector**:

1. User A uploads order attachment for order `abc-123`
2. File stored at: `attachments/abc-123/photo.jpg`
3. User B guesses or enumerates order IDs
4. User B accesses: `https://[project].supabase.co/storage/v1/object/public/attachments/abc-123/photo.jpg`
5. **Data breach**: User B views User A's sensitive order photos

### 🔴 CRITICAL: Missing Owner Filter in Local Database Queries

**Location**: `lib/features/orders/data/db/orders_dao.dart`

**Issue**: Local SQLite queries do NOT filter by `owner`/`user_id`. While this is acceptable for single-user local storage, there's no enforcement that synced data belongs only to the current user.

**Concern**: If the sync logic ever fails to filter properly, or if local database is somehow compromised, all orders are accessible without user isolation.

### 🟡 HIGH: Inconsistent Owner Filtering in Remote Queries

**Location**: Multiple sync service files

**Issue**: While most remote queries include `.eq('owner', userId)`, there are edge cases where this filter is missing or only applied conditionally.

**Examples**:

- `sync_status_service.dart:237-250` - Checks multiple tables without consistent owner filtering
- `sync_engine.dart:429-453` - Conditional owner filtering based on UUID validity

**Risk**: Race conditions or logic errors could allow cross-user data access.

### 🟡 HIGH: Sensitive Data in Error Logs

**Location**: Multiple files using `DetailedLogger` and `ErrorHandlingService`

**Issues Found**:

1. **Customer PII in logs**: Order details including customer names, phone numbers, addresses are logged

   - `orders_dao.dart:347-355` - Logs payment amounts with order ID
   - `sync_service.dart:163` - Logs order numbers and customer names

2. **User emails in rate limiting**: `auth_service.dart:84` - Failed login attempts log email addresses

**Risk**: Log files could expose sensitive customer data to unauthorized parties if logs are ever extracted or synced.

### 🟡 MEDIUM: Supabase Anon Key Hardcoded in Client

**Location**: `main.dart:28-29`

**Issue**: Supabase anon key is hardcoded in the client application. While this is standard practice, it means:

- Key is visible to anyone who decompiles the app
- If RLS policies are misconfigured, this key provides direct database access
- No key rotation mechanism

**Current Validation**: Code validates the key is `anon` role (line 49-76), which is good, but doesn't prevent misuse if RLS is weak.

### 🟢 LOW: Rate Limiting Stored in Memory

**Location**: `auth_service.dart:9-11`

**Issue**: Rate limiting cache is stored in static memory, shared across all users in the same app instance.

**Risk**: In a multi-user scenario (unlikely for Flutter but possible), rate limits could be confused between users.

## Existing Security Strengths

### ✅ Good Authentication Implementation

- Email validation with regex
- Password strength requirements (6+ chars)
- Rate limiting on login attempts (5 attempts per 15 minutes)
- Magic link authentication support
- Session validation before sync operations

### ✅ Input Validation Service

- Comprehensive SQL injection detection
- XSS prevention via dangerous character removal
- Length limits on all input fields
- UUID format validation
- Email and phone validation

### ✅ Owner Field in Sync Payloads

- All order sync operations include `'owner': userId` in payload
- Realtime subscriptions filter by owner: `.filter(column: 'owner', value: userId)`
- Most database queries filter by `.eq('owner', uid)`

## Required Fixes

### Priority 1: Storage Bucket Security

**Action Required**:

1. **Implement RLS on storage buckets** - Create policies to ensure:
   ```sql
   -- Storage RLS policy needed
   CREATE POLICY "Users can only access their own files"
   ON storage.objects FOR ALL
   USING (
     bucket_id = 'attachments' AND
     (storage.foldername(name))[1] IN (
       SELECT id FROM orders WHERE owner = auth.uid()
     )
   );
   ```

2. **Use signed URLs instead of public URLs**:
   ```dart
   // Replace getPublicUrl with createSignedUrl
   final signedUrl = await _supabase.storage
     .from(_storageBucketName)
     .createSignedUrl(fileName, 3600); // 1 hour expiry
   ```

3. **Validate order ownership before upload**:
   ```dart
   // Add before upload
   final order = await _ordersDao.getOrderById(attachment.orderId);
   final session = _supabase.auth.currentSession;
   if (order == null || session == null) throw UnauthorizedException();
   // Verify order belongs to user via remote check
   ```


### Priority 2: Sanitize Logging

**Action Required**:

1. **Remove PII from logs** - Redact:

   - Customer names (show only initials)
   - Phone numbers (show only last 4 digits)
   - Email addresses (show only domain)
   - Order details (show only IDs, not content)

2. **Implement log filtering**:
   ```dart
   static String sanitizeForLog(String data, SensitiveDataType type) {
     switch (type) {
       case SensitiveDataType.email:
         return data.replaceAll(RegExp(r'(.{2}).*(@.*)'), r'$1***$2');
       case SensitiveDataType.phone:
         return '***${data.substring(data.length - 4)}';
       case SensitiveDataType.name:
         return data.split(' ').map((w) => w[0]).join('');
     }
   }
   ```


### Priority 3: Enforce Ownership Validation

**Action Required**:

1. **Add owner validation middleware** in all sync operations
2. **Verify remote queries always include owner filter**
3. **Add assertion checks**:
   ```dart
   Future<void> _assertOwnership(String orderId, String userId) async {
     final order = await _supabase
       .from('orders')
       .select('owner')
       .eq('id', orderId)
       .eq('owner', userId)
       .maybeSingle();
     if (order == null) throw UnauthorizedException('Order not found or unauthorized');
   }
   ```


## Recommendations

1. **Conduct Supabase RLS Policy Audit** - Review all database tables and storage buckets
2. **Implement Content Security Policy** - Add headers to prevent XSS
3. **Add security testing** - Create test cases for:

   - Cross-user data access attempts
   - File URL enumeration
   - SQL injection attempts
   - Authentication bypass

4. **Regular security audits** - Schedule quarterly reviews
5. **Implement audit logging** - Track all data access with user attribution
6. **Consider end-to-end encryption** for sensitive attachments

## Verification Checklist

Before deployment, verify:

- [ ] RLS policies exist on `orders`, `garments`, `attachments` tables
- [ ] RLS policies exist on `attachments` and `user_files` storage buckets
- [ ] All remote queries include `.eq('owner', userId)`
- [ ] Signed URLs used instead of public URLs for sensitive files
- [ ] PII removed from all log statements
- [ ] Rate limiting stores user-specific data securely
- [ ] Order ownership verified before any file operations
- [ ] Test accounts cannot access each other's data
- [ ] Supabase anon key has read-only permissions (enforced by RLS)