import 'package:flutter/material.dart';
import '../../../../shared/services/core/detailed_logger.dart';

/// Customer information section with name and phone fields
/// 
/// Features:
/// - Two TextFormFields (name required, phone required)
/// - No format validation on phone (accepts any text)
/// - Focus management integration
/// - Responsive layout
/// - Comprehensive logging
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Customer Information',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 16),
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
      children: [
        Expanded(child: _buildNameField(context)),
        const SizedBox(width: 16),
        Expanded(child: _buildPhoneField(context)),
      ],
    );
  }

  Widget _buildNameField(BuildContext context) {
    return TextFormField(
      controller: nameController,
      focusNode: nameFocusNode,
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(
        labelText: 'Customer Name',
        hintText: 'Enter customer name',
        border: OutlineInputBorder(),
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
      decoration: const InputDecoration(
        labelText: 'Phone Number',
        hintText: 'Enter phone number',
        border: OutlineInputBorder(),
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
