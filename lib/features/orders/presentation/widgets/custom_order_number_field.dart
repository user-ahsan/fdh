import 'package:flutter/material.dart';
import '../../../../shared/services/core/detailed_logger.dart';

/// Custom order number input field (optional)
/// 
/// Features:
/// - Optional field for setting custom starting order number
/// - Positive integer validation
/// - Focus management integration
/// - Comprehensive logging
class CustomOrderNumberField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback? onFieldSubmitted;

  const CustomOrderNumberField({
    Key? key,
    required this.controller,
    this.focusNode,
    this.onFieldSubmitted,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui('CustomOrderNumberField built', metadata: {
      'hasFocusNode': focusNode != null,
      'hasOnFieldSubmitted': onFieldSubmitted != null,
    });

    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(
        labelText: 'Custom Order Number (Optional)',
        hintText: 'Enter starting number for order sequence',
        border: OutlineInputBorder(),
        helperText: 'Leave empty to use automatic numbering',
      ),
      validator: _validateOrderNumber,
      onFieldSubmitted: (value) {
        DetailedLogger.ui('Custom order number field submitted', metadata: {
          'value': value,
        });
        onFieldSubmitted?.call();
      },
      onChanged: (value) {
        DetailedLogger.ui('Custom order number changed', metadata: {
          'value': value,
        });
      },
    );
  }

  String? _validateOrderNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null; // Optional field
    }

    final number = int.tryParse(value.trim());
    if (number == null) {
      return 'Please enter a valid number';
    }

    if (number <= 0) {
      return 'Order number must be positive';
    }

    return null;
  }
}
