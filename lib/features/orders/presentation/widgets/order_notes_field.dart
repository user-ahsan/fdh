import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../shared/constants/notes_limits.dart';
import '../../../../shared/constants/ui_constants.dart';
import '../../../../shared/services/core/detailed_logger.dart';

/// Order notes field with multiline support
///
/// Features:
/// - Multiline text input, capped at 500 characters (NotesLimits)
/// - The cap is shown as a counter and enforced, never silently dropped
/// - TextInputAction.newline for multiline support
/// - No auto-focus on enter (user taps payment manually)
/// - Focus management integration
/// - Comprehensive logging
/// - Professional card design with character count
class OrderNotesField extends StatefulWidget {
  const OrderNotesField({required this.controller, super.key, this.focusNode});
  final TextEditingController controller;
  final FocusNode? focusNode;

  @override
  State<OrderNotesField> createState() => _OrderNotesFieldState();
}

class _OrderNotesFieldState extends State<OrderNotesField> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui(
      'OrderNotesField built',
      metadata: {'hasFocusNode': widget.focusNode != null},
    );

    return Card(
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(borderRadius: UIConstants.cardBorderRadius),
      child: Padding(
        padding: UIConstants.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.notes,
                  size: 28,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Additional Notes',
                  style: UITextStyles.sectionHeader(context),
                ),
                const Spacer(),
                Text(
                  NotesLimits.counterText(widget.controller.text.length),
                  key: const ValueKey<String>('notes_counter'),
                  style: UITextStyles.bodySmall(context).copyWith(
                    color:
                        widget.controller.text.length >= NotesLimits.maxLength
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            TextFormField(
              controller: widget.controller,
              focusNode: widget.focusNode,
              maxLines: 4,
              minLines: 3,
              maxLength: NotesLimits.maxLength,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              validator: NotesLimits.validate,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              style: UITextStyles.bodyMedium(context),
              decoration: InputDecoration(
                hintText: 'Enter any additional notes or instructions...',
                helperText: NotesLimits.limitMessage,
                helperStyle: UITextStyles.bodySmall(context),
                counterText: '',
                hintStyle: UITextStyles.bodyMedium(context).copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurfaceVariant.withOpacity(0.45),
                ),
                border: OutlineInputBorder(
                  borderRadius: UIConstants.fieldBorderRadius,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: UIConstants.fieldBorderRadius,
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: UIConstants.borderWidthThick,
                  ),
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                alignLabelWithHint: true,
                contentPadding: UIConstants.padding,
              ),
              onChanged: (value) {
                DetailedLogger.ui(
                  'Notes changed',
                  metadata: {'length': value.length},
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
