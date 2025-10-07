import '../../shared/services/validation/validation_service.dart';

class ValidationUtils {
  // Pakistani phone number validation
  static String? validatePakistaniPhone(String? value) {
    final result = ValidationService.validateField(
      value: value ?? '',
      type: FieldType.phoneNumber,
    );
    return result.isValid ? null : result.errorMessage;
  }

  // Format phone number for display
  static String formatPakistaniPhone(String phone) {
    return ValidationService.formatPhoneNumber(phone);
  }

  // Clean phone number (remove formatting)
  static String cleanPhoneNumber(String phone) {
    return phone.replaceAll(RegExp(r'[^\d]'), '');
  }

  // Validate customer name
  static String? validateCustomerName(String? value) {
    final result = ValidationService.validateField(
      value: value ?? '',
      type: FieldType.customerName,
    );
    return result.isValid ? null : result.errorMessage;
  }

  // Validate address
  static String? validateAddress(String? value) {
    final result = ValidationService.validateField(
      value: value ?? '',
      type: FieldType.address,
    );
    return result.isValid ? null : result.errorMessage;
  }

  // Validate notes
  static String? validateNotes(String? value) {
    final result = ValidationService.validateField(
      value: value ?? '',
      type: FieldType.notes,
    );
    return result.isValid ? null : result.errorMessage;
  }

  // Validate garment quantity
  static String? validateQuantity(String? value) {
    final result = ValidationService.validateField(
      value: value ?? '',
      type: FieldType.quantity,
    );
    return result.isValid ? null : result.errorMessage;
  }

  // Validate measurement value
  static String? validateMeasurement(String? value) {
    final result = ValidationService.validateField(
      value: value ?? '',
      type: FieldType.measurement,
    );
    return result.isValid ? null : result.errorMessage;
  }

  // Validate garment notes
  static String? validateGarmentNotes(String? value) {
    final result = ValidationService.validateField(
      value: value ?? '',
      type: FieldType.garmentNotes,
    );
    return result.isValid ? null : result.errorMessage;
  }

  // Validate email
  static String? validateEmail(String? value) {
    final result = ValidationService.validateField(
      value: value ?? '',
      type: FieldType.email,
      isRequired: false,
    );
    return result.isValid ? null : result.errorMessage;
  }
}
