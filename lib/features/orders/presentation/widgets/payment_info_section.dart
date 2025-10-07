import 'package:flutter/material.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/services/core/settings_service.dart';

/// Payment information section with total, paid, and remaining amount display
/// 
/// Features:
/// - Two TextFormFields (total, paid) side-by-side (responsive)
/// - Auto-calculates remaining amount
/// - Color-coded remaining (red if > 0)
/// - Currency symbol from settings
/// - Comprehensive logging
class PaymentInfoSection extends StatelessWidget {
  final TextEditingController totalController;
  final TextEditingController paidController;
  final double remainingAmount;
  final ValueChanged<void> onChanged;

  const PaymentInfoSection({
    Key? key,
    required this.totalController,
    required this.paidController,
    required this.remainingAmount,
    required this.onChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui('PaymentInfoSection built', metadata: {
      'remainingAmount': remainingAmount,
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Payment Information',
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
        const SizedBox(height: 16),
        _buildRemainingAmountDisplay(context),
      ],
    );
  }

  Widget _buildNarrowLayout(BuildContext context) {
    return Column(
      children: [
        _buildTotalField(context),
        const SizedBox(height: 16),
        _buildPaidField(context),
      ],
    );
  }

  Widget _buildWideLayout(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _buildTotalField(context)),
        const SizedBox(width: 16),
        Expanded(child: _buildPaidField(context)),
      ],
    );
  }

  Widget _buildTotalField(BuildContext context) {
    return TextFormField(
      controller: totalController,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: 'Total Amount',
        prefixText: '${SettingsService.currency} ',
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Total amount is required';
        }
        final amount = double.tryParse(value);
        if (amount == null || amount < 0) {
          return 'Please enter a valid amount';
        }
        return null;
      },
      onChanged: (value) {
        DetailedLogger.ui('Total amount changed', metadata: {
          'value': value,
        });
        onChanged(null);
      },
    );
  }

  Widget _buildPaidField(BuildContext context) {
    return TextFormField(
      controller: paidController,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: 'Paid Amount',
        prefixText: '${SettingsService.currency} ',
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Paid amount is required';
        }
        final amount = double.tryParse(value);
        if (amount == null || amount < 0) {
          return 'Please enter a valid amount';
        }
        return null;
      },
      onChanged: (value) {
        DetailedLogger.ui('Paid amount changed', metadata: {
          'value': value,
        });
        onChanged(null);
      },
    );
  }

  Widget _buildRemainingAmountDisplay(BuildContext context) {
    final isPositive = remainingAmount > 0;
    final color = isPositive
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.onSurface;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant,
        border: Border.all(
          color: Theme.of(context).colorScheme.outline,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Remaining Amount:',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            '${SettingsService.currency} ${remainingAmount.toStringAsFixed(2)}',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
