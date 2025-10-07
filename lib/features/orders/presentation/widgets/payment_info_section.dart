import 'package:flutter/material.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/constants/ui_constants.dart';

/// Payment information section with total, paid, and remaining amount display
///
/// Features:
/// - Two TextFormFields (total, paid) side-by-side (responsive)
/// - Auto-calculates remaining amount
/// - Color-coded remaining (red if > 0)
/// - Currency symbol from settings
/// - Comprehensive logging
/// - Professional card design with payment status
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
    DetailedLogger.ui(
      'PaymentInfoSection built',
      metadata: {'remainingAmount': remainingAmount},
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
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(UIConstants.radius),
                  ),
                  child: Icon(
                    Icons.payments_outlined,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Payment Information',
                  style: UITextStyles.sectionHeader(context),
                ),
                const Spacer(),
                _buildPaymentStatusBadge(context),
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
            const SizedBox(height: UIConstants.spacing),
            _buildRemainingAmountDisplay(context),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentStatusBadge(BuildContext context) {
    final total = double.tryParse(totalController.text) ?? 0.0;
    final paid = double.tryParse(paidController.text) ?? 0.0;

    String statusText;
    Color statusColor;

    if (total <= 0) {
      return const SizedBox.shrink();
    }

    if (paid >= total) {
      statusText = 'Paid';
      statusColor = UIConstants.paymentPaid;
    } else if (paid > 0) {
      statusText = 'Partial';
      statusColor = UIConstants.paymentPartial;
    } else {
      statusText = 'Pending';
      statusColor = UIConstants.paymentPending;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: UIConstants.spacingMd,
        vertical: UIConstants.spacingXs,
      ),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(UIConstants.radiusFull),
        border: Border.all(
          color: statusColor.withOpacity(0.3),
          width: UIConstants.borderWidth,
        ),
      ),
      child: Text(
        statusText,
        style: UITextStyles.bodySmall(context).copyWith(
          color: statusColor,
          fontWeight: UIConstants.fontWeightSemiBold,
        ),
      ),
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _buildTotalField(context)),
        const SizedBox(width: UIConstants.spacing),
        Container(
          width: UIConstants.borderWidthThin,
          height: 56,
          margin: const EdgeInsets.symmetric(vertical: UIConstants.spacingSm),
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        const SizedBox(width: UIConstants.spacing),
        Expanded(child: _buildPaidField(context)),
      ],
    );
  }

  Widget _buildTotalField(BuildContext context) {
    return TextFormField(
      controller: totalController,
      keyboardType: TextInputType.number,
      style: UITextStyles.bodyMedium(
        context,
      ).copyWith(fontWeight: UIConstants.fontWeightSemiBold),
      decoration: InputDecoration(
        labelText: 'Total Amount',
        prefixText: '${SettingsService.currency} ',
        prefixIcon: Icon(
          Icons.account_balance_wallet,
          size: UIConstants.iconSizeSm,
          color: Theme.of(context).colorScheme.primary,
        ),
        border: OutlineInputBorder(borderRadius: UIConstants.fieldBorderRadius),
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
          return 'Total amount is required';
        }
        final amount = double.tryParse(value);
        if (amount == null || amount < 0) {
          return 'Please enter a valid amount';
        }
        return null;
      },
      onChanged: (value) {
        DetailedLogger.ui('Total amount changed', metadata: {'value': value});
        onChanged(null);
      },
    );
  }

  Widget _buildPaidField(BuildContext context) {
    return TextFormField(
      controller: paidController,
      keyboardType: TextInputType.number,
      style: UITextStyles.bodyMedium(
        context,
      ).copyWith(fontWeight: UIConstants.fontWeightSemiBold),
      decoration: InputDecoration(
        labelText: 'Paid Amount',
        prefixText: '${SettingsService.currency} ',
        prefixIcon: Icon(
          Icons.payments,
          size: UIConstants.iconSizeSm,
          color: Theme.of(context).colorScheme.primary,
        ),
        border: OutlineInputBorder(borderRadius: UIConstants.fieldBorderRadius),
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
          return 'Paid amount is required';
        }
        final amount = double.tryParse(value);
        if (amount == null || amount < 0) {
          return 'Please enter a valid amount';
        }
        return null;
      },
      onChanged: (value) {
        DetailedLogger.ui('Paid amount changed', metadata: {'value': value});
        onChanged(null);
      },
    );
  }

  Widget _buildRemainingAmountDisplay(BuildContext context) {
    final total = double.tryParse(totalController.text) ?? 0.0;
    final paid = double.tryParse(paidController.text) ?? 0.0;
    final isPositive = remainingAmount > 0;
    final color = isPositive
        ? UIConstants.paymentPending
        : UIConstants.paymentPaid;

    return Container(
      padding: UIConstants.padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withOpacity(0.1), color.withOpacity(0.05)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: color.withOpacity(0.3),
          width: UIConstants.borderWidth,
        ),
        borderRadius: BorderRadius.circular(UIConstants.radius),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    isPositive ? Icons.pending_actions : Icons.check_circle,
                    color: color,
                    size: UIConstants.iconSizeSm,
                  ),
                  const SizedBox(width: UIConstants.spacingSm),
                  Text(
                    'Remaining Amount',
                    style: UITextStyles.bodyMedium(
                      context,
                    ).copyWith(fontWeight: UIConstants.fontWeightSemiBold),
                  ),
                ],
              ),
              Text(
                '${SettingsService.currency} ${remainingAmount.toStringAsFixed(2)}',
                style: UITextStyles.body(context).copyWith(
                  fontSize: UIConstants.fontSizeXl,
                  fontWeight: UIConstants.fontWeightBold,
                  color: color,
                ),
              ),
            ],
          ),
          if (total > 0) ...[
            const SizedBox(height: UIConstants.spacingSm),
            ClipRRect(
              borderRadius: BorderRadius.circular(UIConstants.radiusSm),
              child: LinearProgressIndicator(
                value: (paid / total).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: Theme.of(context).colorScheme.surfaceVariant,
                valueColor: AlwaysStoppedAnimation<Color>(
                  paid >= total
                      ? UIConstants.paymentPaid
                      : UIConstants.paymentPartial,
                ),
              ),
            ),
            const SizedBox(height: UIConstants.spacingXs),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${((paid / total) * 100).toStringAsFixed(0)}% paid',
                  style: UITextStyles.bodySmall(context).copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  '${SettingsService.currency} ${paid.toStringAsFixed(2)} / ${total.toStringAsFixed(2)}',
                  style: UITextStyles.bodySmall(context).copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
