import 'package:flutter/material.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/constants/ui_constants.dart';

/// Custom order number input field (optional)
///
/// Features:
/// - Optional field for setting custom starting order number
/// - Positive integer validation
/// - Focus management integration
/// - Comprehensive logging
/// - Professional card design with info badge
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
    DetailedLogger.ui(
      'CustomOrderNumberField built',
      metadata: {
        'hasFocusNode': focusNode != null,
        'hasOnFieldSubmitted': onFieldSubmitted != null,
      },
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
                Container(
                  padding: const EdgeInsets.all(UIConstants.spacingSm),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(UIConstants.radius),
                  ),
                  child: Icon(
                    Icons.tag,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Custom Order Number',
                  style: UITextStyles.sectionHeader(
                    context,
                  ).copyWith(color: Theme.of(context).colorScheme.secondary),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: UIConstants.spacingMd,
                    vertical: UIConstants.spacingXs,
                  ),
                  decoration: BoxDecoration(
                    color: UIConstants.infoBlue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(UIConstants.radiusFull),
                    border: Border.all(
                      color: UIConstants.infoBlue.withOpacity(0.3),
                      width: UIConstants.borderWidthThin,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: UIConstants.iconSizeXs,
                        color: UIConstants.infoBlue,
                      ),
                      const SizedBox(width: UIConstants.spacingXs),
                      Text(
                        'Optional',
                        style: UITextStyles.bodySmall(context).copyWith(
                          color: UIConstants.infoBlue,
                          fontWeight: UIConstants.fontWeightSemiBold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            TextFormField(
              controller: controller,
              focusNode: focusNode,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              style: UITextStyles.bodyMedium(context),
              decoration: InputDecoration(
                labelText: 'Starting Number',
                hintText: 'e.g., 1000',
                prefixIcon: Icon(
                  Icons.numbers,
                  size: UIConstants.iconSizeSm,
                  color: Theme.of(context).colorScheme.secondary,
                ),
                border: OutlineInputBorder(
                  borderRadius: UIConstants.fieldBorderRadius,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: UIConstants.fieldBorderRadius,
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.secondary,
                    width: UIConstants.borderWidthThick,
                  ),
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                helperText: 'Leave empty to use automatic numbering',
                helperStyle: UITextStyles.bodySmall(context).copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              validator: _validateOrderNumber,
              onFieldSubmitted: (value) {
                DetailedLogger.ui(
                  'Custom order number field submitted',
                  metadata: {'value': value},
                );
                onFieldSubmitted?.call();
              },
              onChanged: (value) {
                DetailedLogger.ui(
                  'Custom order number changed',
                  metadata: {'value': value},
                );
              },
            ),
          ],
        ),
      ),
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
