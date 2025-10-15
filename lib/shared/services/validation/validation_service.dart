import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ValidationService {
  // Validation rules
  static const int minCustomerNameLength = 2;
  static const int maxCustomerNameLength = 50;
  static const int minPhoneLength = 11;
  static const int maxPhoneLength = 15;
  static const int minAddressLength = 5;
  static const int maxAddressLength = 200;
  static const int minNotesLength = 0;
  static const int maxNotesLength = 10000;
  static const int minGarmentNotesLength = 0;
  static const int maxGarmentNotesLength = 10000;
  static const int minQuantity = 1;
  static const int maxQuantity = 99;
  static const int minMeasurementValue = 0;
  static const int maxMeasurementValue = 200;

  // Validation result
  static ValidationResult validateField({
    required String value,
    required FieldType type,
    bool isRequired = true,
    String? customErrorMessage,
  }) {
    // Check if field is empty and required
    if (isRequired && value.trim().isEmpty) {
      return ValidationResult(
        isValid: false,
        errorMessage: customErrorMessage ?? 'This field is required',
      );
    }

    // Skip validation if field is empty and not required
    if (!isRequired && value.trim().isEmpty) {
      return ValidationResult(isValid: true);
    }

    switch (type) {
      case FieldType.customerName:
        return _validateCustomerName(value);
      case FieldType.phoneNumber:
        return _validatePhoneNumber(value);
      case FieldType.address:
        return _validateAddress(value);
      case FieldType.notes:
        return _validateNotes(value);
      case FieldType.garmentNotes:
        return _validateGarmentNotes(value);
      case FieldType.quantity:
        return _validateQuantity(value);
      case FieldType.measurement:
        return _validateMeasurement(value);
      case FieldType.email:
        return _validateEmail(value);
      case FieldType.orderNumber:
        return _validateOrderNumber(value);
      case FieldType.garmentType:
        return _validateGarmentType(value);
    }
  }

  // Validate customer name
  static ValidationResult _validateCustomerName(String value) {
    final trimmed = value.trim();

    if (trimmed.length < minCustomerNameLength) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Name must be at least $minCustomerNameLength characters',
      );
    }

    if (trimmed.length > maxCustomerNameLength) {
      return ValidationResult(
        isValid: false,
        errorMessage:
            'Name must be no more than $maxCustomerNameLength characters',
      );
    }

    // Check for valid characters (letters, spaces, hyphens, apostrophes)
    final validNameRegex = RegExp(r"^[a-zA-Z\s\-'\.]+$");
    if (!validNameRegex.hasMatch(trimmed)) {
      return ValidationResult(
        isValid: false,
        errorMessage:
            'Name can only contain letters, spaces, hyphens, apostrophes, and periods',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate phone number
  static ValidationResult _validatePhoneNumber(String value) {
    // Allow digits and common phone symbols; no country-specific format enforcement
    final phoneRegex = RegExp(r'^[0-9+\-\s\(\)]+$');
    if (!phoneRegex.hasMatch(value)) {
      return ValidationResult(
        isValid: false,
        errorMessage:
            'Phone number can only contain digits, spaces, hyphens, parentheses, and plus signs',
      );
    }

    // Must contain at least one digit (required check handled elsewhere)
    if (!RegExp(r'\d').hasMatch(value)) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Phone number must contain at least one digit',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate address
  static ValidationResult _validateAddress(String value) {
    final trimmed = value.trim();

    if (trimmed.length < minAddressLength) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Address must be at least $minAddressLength characters',
      );
    }

    if (trimmed.length > maxAddressLength) {
      return ValidationResult(
        isValid: false,
        errorMessage:
            'Address must be no more than $maxAddressLength characters',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate notes
  static ValidationResult _validateNotes(String value) {
    final trimmed = value.trim();

    if (trimmed.length > maxNotesLength) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Notes must be no more than $maxNotesLength characters',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate garment notes
  static ValidationResult _validateGarmentNotes(String value) {
    final trimmed = value.trim();

    if (trimmed.length > maxGarmentNotesLength) {
      return ValidationResult(
        isValid: false,
        errorMessage:
            'Notes must be no more than $maxGarmentNotesLength characters',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate quantity
  static ValidationResult _validateQuantity(String value) {
    final trimmed = value.trim();

    if (trimmed.isEmpty) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Quantity is required',
      );
    }

    final quantity = int.tryParse(trimmed);
    if (quantity == null) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Quantity must be a valid number',
      );
    }

    if (quantity < minQuantity) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Quantity must be at least $minQuantity',
      );
    }

    if (quantity > maxQuantity) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Quantity must be no more than $maxQuantity',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate measurement
  static ValidationResult _validateMeasurement(String value) {
    final trimmed = value.trim();

    if (trimmed.isEmpty) {
      return ValidationResult(isValid: true); // Measurements are optional
    }

    final measurement = double.tryParse(trimmed);
    if (measurement == null) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Measurement must be a valid number',
      );
    }

    if (measurement < minMeasurementValue) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Measurement must be at least $minMeasurementValue',
      );
    }

    if (measurement > maxMeasurementValue) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Measurement must be no more than $maxMeasurementValue',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate email
  static ValidationResult _validateEmail(String value) {
    final trimmed = value.trim();

    if (trimmed.isEmpty) {
      return ValidationResult(isValid: true); // Email is optional
    }

    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailRegex.hasMatch(trimmed)) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Please enter a valid email address',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate order number
  static ValidationResult _validateOrderNumber(String value) {
    final trimmed = value.trim();

    if (trimmed.isEmpty) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Order number is required',
      );
    }

    // Check DHH-YYYYMMDD-XXX format
    final orderNumberRegex = RegExp(r'^DHH-\d{8}-\d{3}$');
    if (!orderNumberRegex.hasMatch(trimmed)) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Order number must be in format DHH-YYYYMMDD-XXX',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Validate garment type
  static ValidationResult _validateGarmentType(String value) {
    if (value.isEmpty) {
      return ValidationResult(
        isValid: false,
        errorMessage: 'Garment type is required',
      );
    }

    return ValidationResult(isValid: true);
  }

  // Clean phone number
  static String _cleanPhoneNumber(String phone) {
    return phone.replaceAll(RegExp(r'[^\d+]'), '');
  }

  // Format phone number as user types
  static String formatPhoneNumber(String value) {
    final cleaned = _cleanPhoneNumber(value);

    if (cleaned.startsWith('+92')) {
      if (cleaned.length <= 4) return cleaned;
      if (cleaned.length <= 7)
        return '${cleaned.substring(0, 4)}-${cleaned.substring(4)}';
      if (cleaned.length <= 11)
        return '${cleaned.substring(0, 4)}-${cleaned.substring(4, 7)}-${cleaned.substring(7)}';
      return '${cleaned.substring(0, 4)}-${cleaned.substring(4, 7)}-${cleaned.substring(7, 11)}';
    }

    if (cleaned.startsWith('92')) {
      if (cleaned.length <= 3) return cleaned;
      if (cleaned.length <= 6)
        return '${cleaned.substring(0, 3)}-${cleaned.substring(3)}';
      if (cleaned.length <= 10)
        return '${cleaned.substring(0, 3)}-${cleaned.substring(3, 6)}-${cleaned.substring(6)}';
      return '${cleaned.substring(0, 3)}-${cleaned.substring(3, 6)}-${cleaned.substring(6, 10)}';
    }

    if (cleaned.startsWith('03')) {
      if (cleaned.length <= 4) return cleaned;
      if (cleaned.length <= 7)
        return '${cleaned.substring(0, 4)}-${cleaned.substring(4)}';
      return '${cleaned.substring(0, 4)}-${cleaned.substring(4, 7)}-${cleaned.substring(7)}';
    }

    return cleaned;
  }

  // Format phone number for display (single dash format: 0310-1234567)
  static String formatPhoneNumberForDisplay(String value) {
    final cleaned = _cleanPhoneNumber(value);

    // Handle +92 format
    if (cleaned.startsWith('+92')) {
      if (cleaned.length <= 4) return cleaned;
      return '${cleaned.substring(0, 4)}-${cleaned.substring(4)}';
    }

    // Handle 92 format (without +)
    if (cleaned.startsWith('92')) {
      if (cleaned.length <= 3) return cleaned;
      return '${cleaned.substring(0, 3)}-${cleaned.substring(3)}';
    }

    // Handle 03XX format (most common)
    if (cleaned.startsWith('03')) {
      if (cleaned.length <= 4) return cleaned;
      return '${cleaned.substring(0, 4)}-${cleaned.substring(4)}';
    }

    return cleaned;
  }

  // Validate form
  static FormValidationResult validateForm(Map<FieldType, String> fields) {
    final errors = <FieldType, String>{};
    bool isValid = true;

    for (final entry in fields.entries) {
      final result = validateField(
        value: entry.value,
        type: entry.key,
        isRequired: _isFieldRequired(entry.key),
      );

      if (!result.isValid) {
        errors[entry.key] = result.errorMessage!;
        isValid = false;
      }
    }

    return FormValidationResult(isValid: isValid, fieldErrors: errors);
  }

  // Check if field is required
  static bool _isFieldRequired(FieldType type) {
    switch (type) {
      case FieldType.customerName:
      case FieldType.phoneNumber:
      case FieldType.quantity:
      case FieldType.garmentType:
        return true;
      case FieldType.address:
      case FieldType.notes:
      case FieldType.garmentNotes:
      case FieldType.measurement:
      case FieldType.email:
        return false;
      case FieldType.orderNumber:
        return true;
    }
  }

  // Get field label
  static String getFieldLabel(FieldType type) {
    switch (type) {
      case FieldType.customerName:
        return 'Customer Name';
      case FieldType.phoneNumber:
        return 'Phone Number';
      case FieldType.address:
        return 'Address';
      case FieldType.notes:
        return 'Notes';
      case FieldType.garmentNotes:
        return 'Garment Notes';
      case FieldType.quantity:
        return 'Quantity';
      case FieldType.measurement:
        return 'Measurement';
      case FieldType.email:
        return 'Email';
      case FieldType.orderNumber:
        return 'Order Number';
      case FieldType.garmentType:
        return 'Garment Type';
    }
  }

  // Get field hint
  static String getFieldHint(FieldType type) {
    switch (type) {
      case FieldType.customerName:
        return 'Enter customer name (2-50 characters)';
      case FieldType.phoneNumber:
        return 'Enter phone number';
      case FieldType.address:
        return 'Enter customer address (5-200 characters)';
      case FieldType.notes:
        return 'Enter order notes (optional, max 10,000 characters)';
      case FieldType.garmentNotes:
        return 'Enter garment notes (optional, max 10,000 characters)';
      case FieldType.quantity:
        return 'Enter quantity (1-99)';
      case FieldType.measurement:
        return 'Enter measurement in inches (0-200)';
      case FieldType.email:
        return 'Enter email address (optional)';
      case FieldType.orderNumber:
        return 'Order number (DHH-YYYYMMDD-XXX)';
      case FieldType.garmentType:
        return 'Select garment type';
    }
  }

  // Get character limit
  static int? getCharacterLimit(FieldType type) {
    switch (type) {
      case FieldType.customerName:
        return maxCustomerNameLength;
      case FieldType.phoneNumber:
        return null;
      case FieldType.address:
        return maxAddressLength;
      case FieldType.notes:
        return maxNotesLength;
      case FieldType.garmentNotes:
        return maxGarmentNotesLength;
      case FieldType.quantity:
        return 2; // Max 99
      case FieldType.measurement:
        return 6; // Max 200.00
      case FieldType.email:
        return 100;
      case FieldType.orderNumber:
        return 15; // DHH-YYYYMMDD-XXX
      case FieldType.garmentType:
        return null;
    }
  }
}

// Field types
enum FieldType {
  customerName,
  phoneNumber,
  address,
  notes,
  garmentNotes,
  quantity,
  measurement,
  email,
  orderNumber,
  garmentType,
}

// Validation result
class ValidationResult {
  final bool isValid;
  final String? errorMessage;

  ValidationResult({required this.isValid, this.errorMessage});
}

// Form validation result
class FormValidationResult {
  final bool isValid;
  final Map<FieldType, String> fieldErrors;

  FormValidationResult({required this.isValid, required this.fieldErrors});

  String? getError(FieldType fieldType) {
    return fieldErrors[fieldType];
  }

  bool hasError(FieldType fieldType) {
    return fieldErrors.containsKey(fieldType);
  }

  List<FieldType> get errorFields => fieldErrors.keys.toList();
}

// Validated text form field
class ValidatedTextFormField extends StatefulWidget {
  final FieldType fieldType;
  final TextEditingController controller;
  final bool isRequired;
  final String? label;
  final String? hint;
  final int? maxLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final bool readOnly;
  final Widget? suffixIcon;
  final Widget? prefixIcon;
  final String? customErrorMessage;

  const ValidatedTextFormField({
    Key? key,
    required this.fieldType,
    required this.controller,
    this.isRequired = true,
    this.label,
    this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.inputFormatters,
    this.onChanged,
    this.onTap,
    this.readOnly = false,
    this.suffixIcon,
    this.prefixIcon,
    this.customErrorMessage,
  }) : super(key: key);

  @override
  State<ValidatedTextFormField> createState() => _ValidatedTextFormFieldState();
}

class _ValidatedTextFormFieldState extends State<ValidatedTextFormField> {
  String? _errorMessage;
  bool _isValid = true;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_validateField);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_validateField);
    super.dispose();
  }

  void _validateField() {
    final result = ValidationService.validateField(
      value: widget.controller.text,
      type: widget.fieldType,
      isRequired: widget.isRequired,
      customErrorMessage: widget.customErrorMessage,
    );

    setState(() {
      _isValid = result.isValid;
      _errorMessage = result.errorMessage;
    });
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      decoration: InputDecoration(
        labelText:
            widget.label ?? ValidationService.getFieldLabel(widget.fieldType),
        hintText:
            widget.hint ?? ValidationService.getFieldHint(widget.fieldType),
        errorText: _isValid ? null : _errorMessage,
        counterText: '',
        suffixIcon: widget.suffixIcon,
        prefixIcon: widget.prefixIcon,
        border: const OutlineInputBorder(),
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.grey),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(
            color: _isValid ? Colors.blue : Colors.red,
            width: 2,
          ),
        ),
        errorBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.red),
        ),
        focusedErrorBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.red, width: 2),
        ),
      ),
      maxLines: widget.maxLines,
      maxLength: ValidationService.getCharacterLimit(widget.fieldType),
      keyboardType: widget.keyboardType ?? _getKeyboardType(),
      inputFormatters: widget.inputFormatters ?? _getInputFormatters(),
      onChanged: (value) {
        widget.onChanged?.call(value);
        _validateField();
      },
      onTap: widget.onTap,
      readOnly: widget.readOnly,
      validator: (value) {
        final result = ValidationService.validateField(
          value: value ?? '',
          type: widget.fieldType,
          isRequired: widget.isRequired,
          customErrorMessage: widget.customErrorMessage,
        );
        return result.isValid ? null : result.errorMessage;
      },
    );
  }

  TextInputType _getKeyboardType() {
    switch (widget.fieldType) {
      case FieldType.phoneNumber:
        return TextInputType.phone;
      case FieldType.email:
        return TextInputType.emailAddress;
      case FieldType.quantity:
      case FieldType.measurement:
        return TextInputType.number;
      case FieldType.notes:
      case FieldType.garmentNotes:
      case FieldType.address:
        return TextInputType.multiline;
      default:
        return TextInputType.text;
    }
  }

  List<TextInputFormatter> _getInputFormatters() {
    switch (widget.fieldType) {
      case FieldType.phoneNumber:
        return [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s\(\)]'))];
      case FieldType.quantity:
        return [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ];
      case FieldType.measurement:
        return [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          LengthLimitingTextInputFormatter(6),
        ];
      default:
        return [];
    }
  }
}

// Form validation mixin
mixin FormValidationMixin<T extends StatefulWidget> on State<T> {
  final Map<FieldType, String> _formData = {};
  Map<FieldType, String> _fieldErrors = {};
  bool _isFormValid = false;

  void updateFormData(FieldType fieldType, String value) {
    _formData[fieldType] = value;
    _validateForm();
  }

  void _validateForm() {
    final result = ValidationService.validateForm(_formData);
    setState(() {
      _fieldErrors = result.fieldErrors;
      _isFormValid = result.isValid;
    });
  }

  bool get isFormValid => _isFormValid;
  Map<FieldType, String> get fieldErrors => Map.unmodifiable(_fieldErrors);
  String? getFieldError(FieldType fieldType) => _fieldErrors[fieldType];
  bool hasFieldError(FieldType fieldType) =>
      _fieldErrors.containsKey(fieldType);
}
