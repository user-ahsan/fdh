# Security Quick Reference

## 🚨 Critical Security Rules

### 1. File Uploads - Always Use User-Scoped Paths

```dart
// ❌ WRONG - No user isolation
final path = '${orderId}/${filename}';

// ✅ CORRECT - User-scoped path
final userId = _supabase.auth.currentSession!.user.id;
final path = '$userId/${orderId}/${filename}';
```

### 2. File URLs - Always Use Signed URLs

```dart
// ❌ WRONG - Public URL
final url = _supabase.storage
    .from('attachments')
    .getPublicUrl(path);

// ✅ CORRECT - Signed URL with expiration
final url = await _supabase.storage
    .from('attachments')
    .createSignedUrl(path, 31536000); // 1 year
```

### 3. Database Queries - Always Filter by Owner

```dart
// ❌ WRONG - No owner filter
await _supabase
    .from('orders')
    .select('*')
    .eq('id', orderId);

// ✅ CORRECT - Include owner filter
final userId = _supabase.auth.currentSession!.user.id;
await _supabase
    .from('orders')
    .select('*')
    .eq('id', orderId)
    .eq('owner', userId);
```

### 4. Logging - Never Log Raw PII

```dart
// ❌ WRONG - Logs sensitive data
print('Customer: ${name}, ${email}, ${phone}');

// ✅ CORRECT - Use DetailedLogger (auto-sanitizes)
DetailedLogger.info('Customer created', metadata: {
  'name': name,    // Auto-sanitized to initials
  'email': email,  // Auto-sanitized to first 2 chars + domain
  'phone': phone,  // Auto-sanitized to last 4 digits
});
```

### 5. Ownership - Always Validate Before Operations

```dart
// ❌ WRONG - Trust client input
await deleteOrder(orderIdFromUser);

// ✅ CORRECT - Validate ownership first
final validator = OwnershipValidator(_ordersDao, _supabase);
await validator.assertOrderOwnership(orderIdFromUser);
await deleteOrder(orderIdFromUser);
```

---

## 📋 Pre-Flight Checklist

Before implementing any feature that accesses user data:

- [ ] Authenticated? Check `_supabase.auth.currentSession != null`
- [ ] Owner filter? Include `.eq('owner', userId)` in queries
- [ ] File path? Use `$userId/$orderId/$filename` format
- [ ] File URL? Use `createSignedUrl()` not `getPublicUrl()`
- [ ] Logging? Use `DetailedLogger` for automatic PII sanitization
- [ ] Ownership? Validate with `OwnershipValidator` if critical

---

## 🔧 Common Patterns

### Pattern 1: Upload File with Security

```dart
Future<String> uploadSecurely(String orderId, File file) async {
  // 1. Check authentication
  final session = _supabase.auth.currentSession;
  if (session == null) throw UnauthorizedException('Not authenticated');
  
  // 2. Validate ownership
  final validator = OwnershipValidator(_ordersDao, _supabase);
  await validator.assertOrderOwnership(orderId);
  
  // 3. Use user-scoped path
  final userId = session.user.id;
  final filename = '${DateTime.now().millisecondsSinceEpoch}.jpg';
  final path = '$userId/$orderId/$filename';
  
  // 4. Upload
  await _supabase.storage.from('attachments').uploadBinary(
    path,
    await file.readAsBytes(),
  );
  
  // 5. Get signed URL
  final signedUrl = await _supabase.storage
      .from('attachments')
      .createSignedUrl(path, 31536000);
  
  return signedUrl;
}
```

### Pattern 2: Fetch User Data

```dart
Future<List<Order>> fetchUserOrders() async {
  // 1. Check authentication
  final session = _supabase.auth.currentSession;
  if (session == null) throw UnauthorizedException('Not authenticated');
  
  // 2. Query with owner filter
  final orders = await _supabase
      .from('orders')
      .select('*')
      .eq('owner', session.user.id)  // Critical!
      .eq('deleted', false)
      .order('created_at', ascending: false);
  
  return orders.map((o) => Order.fromJson(o)).toList();
}
```

### Pattern 3: Delete with Validation

```dart
Future<void> deleteSecurely(String orderId) async {
  // 1. Validate ownership
  final validator = OwnershipValidator(_ordersDao, _supabase);
  await validator.assertOrderOwnership(orderId);
  
  // 2. Safe to delete (RLS also enforces this)
  await _supabase
      .from('orders')
      .delete()
      .eq('id', orderId);
}
```

---

## 🛡️ Security Services Reference

### PiiSanitizer

```dart
import 'package:fdh/shared/services/security/pii_sanitizer.dart';

// Sanitize individual values
final sanitizedEmail = PiiSanitizer.sanitizeEmail('john@example.com');
// Result: "jo***@example.com"

final sanitizedPhone = PiiSanitizer.sanitizePhone('555-123-4567');
// Result: "***4567"

final sanitizedName = PiiSanitizer.sanitizeName('John Doe');
// Result: "J. D."

// Sanitize metadata map
final sanitized = PiiSanitizer.sanitizeMetadata({
  'customerName': 'John Doe',
  'email': 'john@example.com',
  'phone': '555-123-4567',
});
// All values automatically sanitized
```

### OwnershipValidator

```dart
import 'package:fdh/shared/services/security/ownership_validator.dart';

final validator = OwnershipValidator(_ordersDao, _supabase);

// Validate and throw if unauthorized
await validator.assertOrderOwnership(orderId);

// Check without throwing
final owns = await validator.ownsOrder(orderId);
if (!owns) {
  // Handle unauthorized
}

// Get current user or throw
final userId = validator.requireAuthenticatedUser();

// Validate multiple orders
await validator.assertMultipleOrdersOwnership([id1, id2, id3]);
```

### DetailedLogger (with PII protection)

```dart
import 'package:fdh/shared/services/core/detailed_logger.dart';

// Automatically sanitizes PII in metadata
DetailedLogger.info('Order created', metadata: {
  'customerName': 'John Doe',        // Logged as "J. D."
  'email': 'john@example.com',       // Logged as "jo***@example.com"
  'phone': '555-123-4567',           // Logged as "***4567"
  'orderId': 'abc-123',              // Not sanitized (not PII)
  'total': 150.00,                   // Marked as sensitive
});
```

---

## ⚠️ Common Mistakes

### Mistake 1: Forgetting Owner Filter

```dart
// ❌ Can access other users' data!
final order = await _supabase
    .from('orders')
    .select('*')
    .eq('id', orderId)
    .single();
```

**Fix**: Always include owner filter, or rely on RLS (but both is best).

### Mistake 2: Using Public URLs

```dart
// ❌ Anyone can access if they know the path!
final url = _supabase.storage.from('attachments').getPublicUrl(path);
```

**Fix**: Use `createSignedUrl()` with expiration.

### Mistake 3: Logging Raw Customer Data

```dart
// ❌ PII in logs!
print('Order for ${customer.name} (${customer.email})');
```

**Fix**: Use `DetailedLogger` which auto-sanitizes.

### Mistake 4: Trusting Client Input

```dart
// ❌ Client could send any orderId!
Future<void> deleteOrder(String orderIdFromClient) async {
  await _db.delete(orderIdFromClient);
}
```

**Fix**: Validate ownership first.

---

## 📊 Security Verification Commands

### Check RLS is Enabled

```sql
SELECT tablename, rowsecurity 
FROM pg_tables 
WHERE schemaname = 'public' 
  AND tablename IN ('orders', 'garments', 'app_settings');
```

Expected: All rows show `rowsecurity = true`

### List All Policies

```sql
SELECT tablename, policyname, cmd
FROM pg_policies 
WHERE schemaname = 'public'
ORDER BY tablename, policyname;
```

Expected: Policies for SELECT, INSERT, UPDATE, DELETE on each table.

### Test Cross-User Access (Should Fail)

```sql
-- As User A, try to access User B's data
SELECT * FROM orders 
WHERE owner != auth.uid();
```

Expected: Empty result (RLS blocks it)

### Verify Storage Buckets

In Supabase Dashboard > Storage:
- ✅ 'attachments' bucket exists and is **NOT** public
- ✅ 'user_files' bucket exists and is **NOT** public
- ✅ Files organized by user ID folders

---

## 🆘 Quick Troubleshooting

### "Row level security policy violation"

**Cause**: Trying to access data without proper owner filter.

**Fix**: Add `.eq('owner', userId)` to query.

### "Object not found" on storage

**Cause**: File path doesn't include user ID, or user doesn't own it.

**Fix**: Ensure path format is `{userId}/{orderId}/{filename}`.

### "UnauthorizedException"

**Cause**: User not authenticated or doesn't own the resource.

**Fix**: Check authentication before operation, validate ownership.

### PII in logs

**Cause**: Not using `DetailedLogger` or using `print()` directly.

**Fix**: Replace `print()` with `DetailedLogger.*()` methods.

---

## 📚 Related Documentation

- **Full Guide**: `docs/13-security-implementation-guide.md`
- **RLS Policies**: `docs/12-supabase-security-policies.sql`
- **Audit Summary**: `SECURITY_AUDIT_SUMMARY.md`
- **Implementation Plan**: `.cursor/plans/security-audit-data-leakage-*.plan.md`

---

## ✅ Security Review Checklist

Use this before submitting code for review:

```
[ ] No print() statements with customer data
[ ] All database queries include owner filter
[ ] All file paths use user-scoped format
[ ] All file URLs use signed URLs
[ ] Ownership validated before sensitive operations
[ ] DetailedLogger used instead of print()
[ ] Authentication checked before operations
[ ] No hardcoded user IDs or order IDs in tests
[ ] Error messages don't reveal sensitive info
[ ] Metadata sanitized in all logs
```

---

**Last Updated**: October 2024  
**Version**: 1.0

