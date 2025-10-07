import 'package:flutter/material.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/constants/ui_constants.dart';

/// Customer information section with name and phone fields
/// 
/// Features:
/// - Two TextFormFields (name required, phone required)
/// - No format validation on phone (accepts any text)
/// - Focus management integration
/// - Responsive layout
/// - Comprehensive logging
/// - Professional card design with icons
class CustomerInfoSection extends StatelessWidget {
  final TextEditingController nameController;
  final TextEditingController phoneController;
  final FocusNode? nameFocusNode;
  final FocusNode? phoneFocusNode;
  final VoidCallback? onNameSubmitted;
  final VoidCallback? onPhoneSubmitted;

  const CustomerInfoSection({
    Key? key,
    required this.nameController,
    required this.phoneController,
    this.nameFocusNode,
    this.phoneFocusNode,
    this.onNameSubmitted,
    this.onPhoneSubmitted,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui('CustomerInfoSection built', metadata: {
      'hasNameFocusNode': nameFocusNode != null,
      'hasPhoneFocusNode': phoneFocusNode != null,
    });

    return Card(
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(
        borderRadius: UIConstants.cardBorderRadius,
      ),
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
                    Icons.person_outline,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Customer Information',
                  style: UITextStyles.sectionHeader(context),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 480;
                
                if (isNarrow) {
                  return _buildNarrowLayout(context);
                } else {
                  return _buildWideLayout(context);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNarrowLayout(BuildContext context) {
    return Column(
      children: [
        _buildNameField(context),
        const SizedBox(height: 16),
        _buildPhoneField(context),
      ],
    );
  }

  Widget _buildWideLayout(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _buildNameField(context)),
        const SizedBox(width: UIConstants.spacing),
        Container(
          width: UIConstants.borderWidthThin,
          height: 56,
          margin: const EdgeInsets.symmetric(vertical: UIConstants.spacingSm),
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        const SizedBox(width: UIConstants.spacing),
        Expanded(child: _buildPhoneField(context)),
      ],
    );
  }

  Widget _buildNameField(BuildContext context) {
    return TextFormField(
      controller: nameController,
      focusNode: nameFocusNode,
      textInputAction: TextInputAction.next,
      style: UITextStyles.bodyMedium(context),
      decoration: InputDecoration(
        labelText: 'Customer Name',
        hintText: 'Enter customer name',
        prefixIcon: Icon(
          Icons.person,
          size: UIConstants.iconSizeSm,
          color: Theme.of(context).colorScheme.primary,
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
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Customer name is required';
        }
        return null;
      },
      onFieldSubmitted: (value) {
        DetailedLogger.ui('Customer name field submitted', metadata: {
          'value': value,
        });
        onNameSubmitted?.call();
      },
      onChanged: (value) {
        DetailedLogger.ui('Customer name changed', metadata: {
          'value': value,
        });
      },
    );
  }

  Widget _buildPhoneField(BuildContext context) {
    return TextFormField(
      controller: phoneController,
      focusNode: phoneFocusNode,
      textInputAction: TextInputAction.done,
      style: UITextStyles.bodyMedium(context),
      decoration: InputDecoration(
        labelText: 'Phone Number',
        hintText: 'Enter phone number',
        prefixIcon: Icon(
          Icons.phone,
          size: UIConstants.iconSizeSm,
          color: Theme.of(context).colorScheme.primary,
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
        helperText: 'Any format accepted',
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Phone number is required';
        }
        return null;
      },
      onFieldSubmitted: (value) {
        DetailedLogger.ui('Phone field submitted', metadata: {
          'value': value,
        });
        onPhoneSubmitted?.call();
      },
      onChanged: (value) {
        DetailedLogger.ui('Phone number changed', metadata: {
          'value': value,
        });
      },
    );
  }
}
