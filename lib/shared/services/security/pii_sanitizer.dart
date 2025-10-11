/// Service for sanitizing Personally Identifiable Information (PII) in logs
/// to prevent data leakage through logging systems.
class PiiSanitizer {
  /// Sanitize email address for logging (show first 2 chars and domain only)
  static String sanitizeEmail(String email) {
    if (email.isEmpty) return '';

    final atIndex = email.indexOf('@');
    if (atIndex <= 0) return '***';

    final prefix = email.substring(0, 2.clamp(0, atIndex));
    final domain = email.substring(atIndex);
    return '$prefix***$domain';
  }

  /// Sanitize phone number (show only last 4 digits)
  static String sanitizePhone(String phone) {
    if (phone.isEmpty) return '';
    if (phone.length <= 4) return '***';

    final lastFour = phone.substring(phone.length - 4);
    return '***$lastFour';
  }

  /// Sanitize customer name (show only initials)
  static String sanitizeName(String name) {
    if (name.isEmpty) return '';

    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '';

    return parts
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0]}.')
        .join(' ');
  }

  /// Sanitize address (show only city/state if parseable)
  static String sanitizeAddress(String? address) {
    if (address == null || address.isEmpty) return '';

    return '[Address redacted]';
  }

  /// Sanitize order number (keep as-is, it's not PII)
  static String sanitizeOrderNumber(String orderNumber) {
    return orderNumber;
  }

  /// Sanitize order ID (keep as-is, it's a UUID)
  static String sanitizeOrderId(String orderId) {
    return orderId;
  }

  /// Sanitize payment amount (keep as-is for debugging, but mark as sensitive)
  static String sanitizePaymentAmount(num amount) {
    return '[Amount: ${amount.toStringAsFixed(2)}]';
  }

  /// Sanitize a map of metadata, removing or redacting sensitive fields
  static Map<String, dynamic> sanitizeMetadata(Map<String, dynamic>? metadata) {
    if (metadata == null) return {};

    final sanitized = <String, dynamic>{};

    for (final entry in metadata.entries) {
      final key = entry.key.toLowerCase();
      final value = entry.value;

      if (value == null) {
        sanitized[entry.key] = null;
        continue;
      }

      if (key.contains('email')) {
        sanitized[entry.key] = sanitizeEmail(value.toString());
      } else if (key.contains('phone') || key.contains('mobile')) {
        sanitized[entry.key] = sanitizePhone(value.toString());
      } else if (key.contains('name') && !key.contains('filename')) {
        sanitized[entry.key] = sanitizeName(value.toString());
      } else if (key.contains('address')) {
        sanitized[entry.key] = sanitizeAddress(value.toString());
      } else if (key.contains('customer') && value is String) {
        sanitized[entry.key] = sanitizeName(value);
      } else if (key.contains('total') ||
          key.contains('paid') ||
          key.contains('remaining') ||
          key.contains('amount')) {
        if (value is num) {
          sanitized[entry.key] = sanitizePaymentAmount(value);
        } else {
          sanitized[entry.key] = value;
        }
      } else {
        sanitized[entry.key] = value;
      }
    }

    return sanitized;
  }

  /// Check if a string contains potential PII
  static bool containsPii(String text) {
    final emailPattern = RegExp(
      r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',
    );
    final phonePattern = RegExp(r'\b\d{3}[-.]?\d{3}[-.]?\d{4}\b');

    return emailPattern.hasMatch(text) || phonePattern.hasMatch(text);
  }

  /// Sanitize a generic string that might contain PII
  static String sanitizeString(String text) {
    if (!containsPii(text)) return text;

    String sanitized = text;

    final emailPattern = RegExp(
      r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',
    );
    sanitized = sanitized.replaceAllMapped(
      emailPattern,
      (match) => sanitizeEmail(match.group(0)!),
    );

    final phonePattern = RegExp(r'\b\d{3}[-.]?\d{3}[-.]?\d{4}\b');
    sanitized = sanitized.replaceAllMapped(
      phonePattern,
      (match) => sanitizePhone(match.group(0)!),
    );

    return sanitized;
  }
}
