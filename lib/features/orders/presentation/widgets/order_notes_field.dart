import 'package:flutter/material.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/constants/ui_constants.dart';

/// Order notes field with multiline support
///
/// Features:
/// - Multiline text input with no character limit
/// - TextInputAction.newline for multiline support
/// - No auto-focus on enter (user taps payment manually)
/// - Focus management integration
/// - Comprehensive logging
/// - Professional card design with character count
class OrderNotesField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;

  const OrderNotesField({Key? key, required this.controller, this.focusNode})
    : super(key: key);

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

    final charCount = widget.controller.text.length;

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
                Container(
                  padding: const EdgeInsets.all(UIConstants.spacingSm),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(UIConstants.radius),
                  ),
                  child: Icon(
                    Icons.notes,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Additional Notes',
                  style: UITextStyles.sectionHeader(context),
                ),
                const Spacer(),
                if (charCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: UIConstants.spacingMd,
                      vertical: UIConstants.spacingXs,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(
                        UIConstants.radiusFull,
                      ),
                    ),
                    child: Text(
                      '$charCount chars',
                      style: UITextStyles.bodySmall(context).copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: UIConstants.fontWeightMedium,
                      ),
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
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              style: UITextStyles.bodyMedium(context),
              decoration: InputDecoration(
                hintText: 'Enter any additional notes or instructions...',
                hintStyle: UITextStyles.bodyMedium(context).copyWith(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurfaceVariant.withOpacity(0.6),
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
