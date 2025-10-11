import 'dart:math';

class InputValidationService {
  // Maximum lengths for different field types
  static const int maxOrderIdLength = 50;
  static const int maxOrderNumberLength = 100;
  static const int maxCustomerNameLength = 200;
  static const int maxPhoneLength = 20;
  static const int maxAddressLength = 500;
  static const int maxNotesLength = 1000;
  static const int maxGarmentTypeLength = 100;
  static const int maxFileNameLength = 255;
  static const int maxMimeTypeLength = 100;
  static const int maxErrorMessageLength = 1000;

  // Dangerous characters that should be removed
  static const List<String> _dangerousChars = ['<', '>', '"', "'", ';', '\\'];

  // Basic SQL injection patterns
  static final List<String> _sqlKeywords = [
    'SELECT',
    'INSERT',
    'UPDATE',
    'DELETE',
    'DROP',
    'CREATE',
    'ALTER',
    'EXEC',
    'UNION',
    'SCRIPT',
    'OR',
    'AND',
    'LIKE',
    'INTO',
    'FROM',
    'WHERE',
    'SET',
    'TABLE',
    'DATABASE',
    'SCHEMA',
    'INDEX',
    'VIEW',
    'TRIGGER',
    'PROCEDURE',
    'FUNCTION',
    'CURSOR',
    'TRANSACTION',
    'COMMIT',
    'ROLLBACK',
    'GRANT',
    'REVOKE',
    'DENY',
    'BACKUP',
    'RESTORE',
    'BULK',
    'OPENROWSET',
    'OPENDATASOURCE',
    'EXECUTE',
    'SP_',
    'XP_',
    'WAITFOR',
    'BENCHMARK',
    'SLEEP',
    'CHAR',
    'ASCII',
    'SUBSTRING',
    'LENGTH',
    'CONCAT',
    'GROUP_CONCAT',
    'INFORMATION_SCHEMA',
    'SYSOBJECTS',
    'SYSCOLUMNS',
    'SYSUSERS',
    'SYSLOGINS',
    'SYSXLOGINS',
    'SYSFOREIGNKEYS',
    'SYSREFERENCES',
    'SYSTABLES',
    'SYSVIEWS',
    'SYSINDEXES',
    'SYSINDEXKEYS',
  ];

  // Validate and sanitize order ID
  static String validateOrderId(String? id) {
    if (id == null || id.isEmpty) {
      throw ArgumentError('Order ID cannot be null or empty');
    }

    final sanitized = _sanitizeInput(id);
    if (sanitized.length > maxOrderIdLength) {
      throw ArgumentError(
        'Order ID exceeds maximum length of $maxOrderIdLength',
      );
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError('Order ID contains potentially malicious content');
    }

    return sanitized;
  }

  // Validate and sanitize order number
  static String validateOrderNumber(String? orderNumber) {
    if (orderNumber == null || orderNumber.isEmpty) {
      throw ArgumentError('Order number cannot be null or empty');
    }

    final sanitized = _sanitizeInput(orderNumber);
    if (sanitized.length > maxOrderNumberLength) {
      throw ArgumentError(
        'Order number exceeds maximum length of $maxOrderNumberLength',
      );
    }

    // Allow only safe characters for order numbers
    final allowed = RegExp(r'^[A-Za-z0-9._-]+$');
    if (!allowed.hasMatch(sanitized)) {
      throw ArgumentError(
        'Order number contains potentially malicious content',
      );
    }

    return sanitized;
  }

  // Validate and sanitize customer name
  static String validateCustomerName(String? name) {
    if (name == null || name.isEmpty) {
      throw ArgumentError('Customer name cannot be null or empty');
    }

    final sanitized = _sanitizeInput(name);
    if (sanitized.length > maxCustomerNameLength) {
      throw ArgumentError(
        'Customer name exceeds maximum length of $maxCustomerNameLength',
      );
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError(
        'Customer name contains potentially malicious content',
      );
    }

    return sanitized;
  }

  // Validate and sanitize phone number
  static String validatePhone(String? phone) {
    if (phone == null || phone.isEmpty) {
      throw ArgumentError('Phone number cannot be null or empty');
    }

    final sanitized = _sanitizeInput(phone);
    if (sanitized.length > maxPhoneLength) {
      throw ArgumentError(
        'Phone number exceeds maximum length of $maxPhoneLength',
      );
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError(
        'Phone number contains potentially malicious content',
      );
    }

    return sanitized;
  }

  // Validate and sanitize address
  static String? validateAddress(String? address) {
    if (address == null || address.isEmpty) {
      return null;
    }

    final sanitized = _sanitizeInput(address);
    if (sanitized.length > maxAddressLength) {
      throw ArgumentError(
        'Address exceeds maximum length of $maxAddressLength',
      );
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError('Address contains potentially malicious content');
    }

    return sanitized;
  }

  // Validate and sanitize notes
  static String? validateNotes(String? notes) {
    if (notes == null || notes.isEmpty) {
      return null;
    }

    final sanitized = _sanitizeInput(notes);
    if (sanitized.length > maxNotesLength) {
      throw ArgumentError('Notes exceed maximum length of $maxNotesLength');
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError('Notes contain potentially malicious content');
    }

    return sanitized;
  }

  // Validate and sanitize garment type
  static String validateGarmentType(String? type) {
    if (type == null || type.isEmpty) {
      throw ArgumentError('Garment type cannot be null or empty');
    }

    final sanitized = _sanitizeInput(type);
    if (sanitized.length > maxGarmentTypeLength) {
      throw ArgumentError(
        'Garment type exceeds maximum length of $maxGarmentTypeLength',
      );
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError(
        'Garment type contains potentially malicious content',
      );
    }

    return sanitized;
  }

  // Validate and sanitize file name
  static String validateFileName(String? fileName) {
    if (fileName == null || fileName.isEmpty) {
      throw ArgumentError('File name cannot be null or empty');
    }

    final sanitized = _sanitizeInput(fileName);
    if (sanitized.length > maxFileNameLength) {
      throw ArgumentError(
        'File name exceeds maximum length of $maxFileNameLength',
      );
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError('File name contains potentially malicious content');
    }

    return sanitized;
  }

  // Validate and sanitize MIME type
  static String validateMimeType(String? mimeType) {
    if (mimeType == null || mimeType.isEmpty) {
      throw ArgumentError('MIME type cannot be null or empty');
    }

    final sanitized = _sanitizeInput(mimeType);
    if (sanitized.length > maxMimeTypeLength) {
      throw ArgumentError(
        'MIME type exceeds maximum length of $maxMimeTypeLength',
      );
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError('MIME type contains potentially malicious content');
    }

    return sanitized;
  }

  // Validate and sanitize error message
  static String? validateErrorMessage(String? errorMessage) {
    if (errorMessage == null || errorMessage.isEmpty) {
      return null;
    }

    final sanitized = _sanitizeInput(errorMessage);
    if (sanitized.length > maxErrorMessageLength) {
      throw ArgumentError(
        'Error message exceeds maximum length of $maxErrorMessageLength',
      );
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError(
        'Error message contains potentially malicious content',
      );
    }

    return sanitized;
  }

  // Validate search query
  static String validateSearchQuery(String? query) {
    if (query == null || query.isEmpty) {
      return '';
    }

    final sanitized = _sanitizeInput(query);
    if (sanitized.length > 200) {
      throw ArgumentError('Search query exceeds maximum length of 200');
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError(
        'Search query contains potentially malicious content',
      );
    }

    return sanitized;
  }

  // Validate quantity
  static int validateQuantity(int? quantity) {
    if (quantity == null) {
      return 1;
    }

    if (quantity < 0) {
      throw ArgumentError('Quantity cannot be negative');
    }

    if (quantity > 10000) {
      throw ArgumentError('Quantity cannot exceed 10000');
    }

    return quantity;
  }

  // Validate file size
  static int validateFileSize(int? fileSize) {
    if (fileSize == null) {
      throw ArgumentError('File size cannot be null');
    }

    if (fileSize < 0) {
      throw ArgumentError('File size cannot be negative');
    }

    if (fileSize > 100 * 1024 * 1024) {
      // 100MB limit
      throw ArgumentError('File size cannot exceed 100MB');
    }

    return fileSize;
  }

  // Core sanitization method
  static String _sanitizeInput(String input) {
    // Remove null bytes
    String sanitized = input.replaceAll('\x00', '');

    // Remove dangerous characters
    for (final char in _dangerousChars) {
      sanitized = sanitized.replaceAll(char, '');
    }

    // Trim whitespace
    sanitized = sanitized.trim();

    return sanitized;
  }

  // Check for SQL injection patterns
  static bool _containsSqlInjection(String input) {
    final upperInput = input.toUpperCase();

    for (final keyword in _sqlKeywords) {
      if (upperInput.contains(keyword)) {
        return true;
      }
    }

    // Check for common SQL injection patterns
    if (upperInput.contains('--') ||
        upperInput.contains('/*') ||
        upperInput.contains('*/') ||
        upperInput.contains('1=1') ||
        upperInput.contains('1=0') ||
        upperInput.contains('OR 1=1') ||
        upperInput.contains('AND 1=1') ||
        upperInput.contains('UNION SELECT') ||
        upperInput.contains('DROP TABLE') ||
        upperInput.contains('DELETE FROM') ||
        upperInput.contains('INSERT INTO') ||
        upperInput.contains('UPDATE SET')) {
      return true;
    }

    return false;
  }

  // Generate safe random ID
  static String generateSafeId() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random();
    return String.fromCharCodes(
      Iterable.generate(
        32,
        (_) => chars.codeUnitAt(random.nextInt(chars.length)),
      ),
    );
  }

  // Validate UUID format
  static String validateUuid(String? uuid) {
    if (uuid == null || uuid.isEmpty) {
      throw ArgumentError('UUID cannot be null or empty');
    }

    final sanitized = _sanitizeInput(uuid);

    // Basic UUID format validation
    final uuidPattern = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    if (!uuidPattern.hasMatch(sanitized)) {
      throw ArgumentError('Invalid UUID format');
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError('UUID contains potentially malicious content');
    }

    return sanitized;
  }

  // Validate email format
  static String validateEmail(String? email) {
    if (email == null || email.isEmpty) {
      throw ArgumentError('Email cannot be null or empty');
    }

    final sanitized = _sanitizeInput(email);

    // Email format validation
    final emailPattern = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailPattern.hasMatch(sanitized)) {
      throw ArgumentError('Invalid email format');
    }

    // Check for maximum length (common email limit)
    if (sanitized.length > 254) {
      throw ArgumentError('Email address is too long');
    }

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError('Email contains potentially malicious content');
    }

    return sanitized;
  }

  // Validate password strength
  static String validatePassword(String? password) {
    if (password == null || password.isEmpty) {
      throw ArgumentError('Password cannot be null or empty');
    }

    // Check minimum length
    if (password.length < 6) {
      throw ArgumentError('Password must be at least 6 characters long');
    }

    // Check maximum length (common password limit)
    if (password.length > 128) {
      throw ArgumentError('Password is too long');
    }

    final sanitized = _sanitizeInput(password);

    if (_containsSqlInjection(sanitized)) {
      throw ArgumentError('Password contains potentially malicious content');
    }

    return sanitized;
  }

  // Validate email format without throwing (returns null if invalid)
  static String? validateEmailOptional(String? email) {
    if (email == null || email.isEmpty) {
      return null;
    }

    try {
      return validateEmail(email);
    } catch (_) {
      return null;
    }
  }

  // Validate password strength without throwing (returns null if invalid)
  static String? validatePasswordOptional(String? password) {
    if (password == null || password.isEmpty) {
      return null;
    }

    try {
      return validatePassword(password);
    } catch (_) {
      return null;
    }
  }
}
