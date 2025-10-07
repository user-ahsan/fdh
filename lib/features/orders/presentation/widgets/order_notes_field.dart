import 'package:flutter/material.dart';
import '../../../../shared/services/core/detailed_logger.dart';

/// Order notes field with multiline support
/// 
/// Features:
/// - Multiline text input with no character limit
/// - TextInputAction.newline for multiline support
/// - No auto-focus on enter (user taps payment manually)
/// - Focus management integration
/// - Comprehensive logging
class OrderNotesField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;

  const OrderNotesField({
    Key? key,
    required this.controller,
    this.focusNode,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui('OrderNotesField built', metadata: {
      'hasFocusNode': focusNode != null,
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Additional Notes',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          decoration: const InputDecoration(
            labelText: 'Notes',
            hintText: 'Enter any additional notes or instructions',
            border: OutlineInputBorder(),
            helperText: 'Press Enter for new lines. Tap payment field to continue.',
            alignLabelWithHint: true,
          ),
          onChanged: (value) {
            DetailedLogger.ui('Notes changed', metadata: {
              'length': value.length,
            });
          },
        ),
      ],
    );
  }
}
