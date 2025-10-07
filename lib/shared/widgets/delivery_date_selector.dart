import 'package:flutter/material.dart';
import '../services/core/detailed_logger.dart';
import '../services/core/settings_service.dart';
import '../constants/ui_constants.dart';

/// Production-grade delivery date selector with quick selection pills and calendar picker
///
/// Features:
/// - Quick selection pills for common durations (Tomorrow, 1w, 2w, etc.)
/// - Calendar picker integration
/// - Responsive layout
/// - Comprehensive logging
/// - Professional card design with urgency indicator
class DeliveryDateSelector extends StatelessWidget {
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateChanged;

  const DeliveryDateSelector({
    Key? key,
    required this.selectedDate,
    required this.onDateChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui(
      'DeliveryDateSelector built',
      metadata: {'selectedDate': selectedDate.toIso8601String()},
    );

    final daysUntilDelivery = selectedDate.difference(DateTime.now()).inDays;
    final isOverdue = daysUntilDelivery < 0;
    final isUrgent = daysUntilDelivery <= 3 && daysUntilDelivery >= 0;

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
                    Icons.event_available,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text(
                  'Delivery Date',
                  style: UITextStyles.sectionHeader(context),
                ),
                const Spacer(),
                if (isOverdue || isUrgent)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: UIConstants.spacingMd,
                      vertical: UIConstants.spacingXs,
                    ),
                    decoration: BoxDecoration(
                      color: isOverdue
                          ? UIConstants.statusOverdue.withOpacity(0.1)
                          : UIConstants.warningOrange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(
                        UIConstants.radiusFull,
                      ),
                      border: Border.all(
                        color: isOverdue
                            ? UIConstants.statusOverdue
                            : UIConstants.warningOrange,
                        width: UIConstants.borderWidthThin,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isOverdue ? Icons.error : Icons.warning,
                          size: UIConstants.iconSizeXs,
                          color: isOverdue
                              ? UIConstants.statusOverdue
                              : UIConstants.warningOrange,
                        ),
                        const SizedBox(width: UIConstants.spacingXs),
                        Text(
                          isOverdue ? 'Overdue' : 'Urgent',
                          style: UITextStyles.bodySmall(context).copyWith(
                            color: isOverdue
                                ? UIConstants.statusOverdue
                                : UIConstants.warningOrange,
                            fontWeight: UIConstants.fontWeightSemiBold,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),

            // Date display with calendar icon
            InkWell(
              onTap: () => _openCalendarPicker(context),
              borderRadius: BorderRadius.circular(UIConstants.radius),
              child: Container(
                padding: UIConstants.padding,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(
                        context,
                      ).colorScheme.primaryContainer.withOpacity(0.3),
                      Theme.of(
                        context,
                      ).colorScheme.primaryContainer.withOpacity(0.1),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withOpacity(0.3),
                    width: UIConstants.borderWidth,
                  ),
                  borderRadius: BorderRadius.circular(UIConstants.radius),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today,
                      color: Theme.of(context).colorScheme.primary,
                      size: UIConstants.iconSize,
                    ),
                    const SizedBox(width: UIConstants.spacingMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            SettingsService.formatDate(selectedDate),
                            style: UITextStyles.body(context).copyWith(
                              fontWeight: UIConstants.fontWeightBold,
                              fontSize: UIConstants.fontSizeLg,
                            ),
                          ),
                          const SizedBox(height: UIConstants.spacingXs),
                          Text(
                            _getDeliveryDateLabel(daysUntilDelivery),
                            style: UITextStyles.bodySmall(context).copyWith(
                              color: _getDeliveryDateColor(
                                daysUntilDelivery,
                                context,
                              ),
                              fontWeight: UIConstants.fontWeightMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.edit_calendar,
                      color: Theme.of(context).colorScheme.primary,
                      size: UIConstants.iconSizeSm,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: UIConstants.spacing),

            // Quick selection pills
            Text(
              'Quick Select',
              style: UITextStyles.bodyMedium(
                context,
              ).copyWith(fontWeight: UIConstants.fontWeightSemiBold),
            ),
            const SizedBox(height: UIConstants.spacingSm),
            _buildQuickSelectPills(context),
          ],
        ),
      ),
    );
  }

  String _getDeliveryDateLabel(int daysUntilDelivery) {
    if (daysUntilDelivery < 0) {
      return '${daysUntilDelivery.abs()} day${daysUntilDelivery.abs() != 1 ? 's' : ''} overdue';
    } else if (daysUntilDelivery == 0) {
      return 'Due today';
    } else if (daysUntilDelivery == 1) {
      return 'Due tomorrow';
    } else {
      return 'In $daysUntilDelivery days';
    }
  }

  Color _getDeliveryDateColor(int daysUntilDelivery, BuildContext context) {
    if (daysUntilDelivery < 0) {
      return UIConstants.statusOverdue;
    } else if (daysUntilDelivery <= 3) {
      return UIConstants.warningOrange;
    } else {
      return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  Widget _buildQuickSelectPills(BuildContext context) {
    final pills = [
      _PillOption('Tomorrow', 1),
      _PillOption('1 Week', 7),
      _PillOption('2 Weeks', 14),
      _PillOption('3 Weeks', 21),
      _PillOption('1 Month', 30),
      _PillOption('1.5 Months', 45),
      _PillOption('2 Months', 60),
    ];

    return Wrap(
      spacing: UIConstants.spacingSm,
      runSpacing: UIConstants.spacingSm,
      children: pills.map((pill) => _buildPill(context, pill)).toList(),
    );
  }

  Widget _buildPill(BuildContext context, _PillOption pill) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _selectPill(pill),
        borderRadius: BorderRadius.circular(UIConstants.radiusFull),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: UIConstants.spacing,
            vertical: UIConstants.spacingSm,
          ),
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.primaryContainer.withOpacity(0.5),
            borderRadius: BorderRadius.circular(UIConstants.radiusFull),
            border: Border.all(
              color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
              width: UIConstants.borderWidthThin,
            ),
          ),
          child: Text(
            pill.label,
            style: UITextStyles.bodyMedium(context).copyWith(
              color: Theme.of(context).colorScheme.onPrimaryContainer,
              fontWeight: UIConstants.fontWeightMedium,
            ),
          ),
        ),
      ),
    );
  }

  void _selectPill(_PillOption pill) {
    final newDate = DateTime.now().add(Duration(days: pill.days));

    DetailedLogger.ui(
      'DeliveryDate pill selected',
      metadata: {
        'pill': pill.label,
        'days': pill.days,
        'calculatedDate': newDate.toIso8601String(),
      },
    );

    onDateChanged(newDate);
  }

  Future<void> _openCalendarPicker(BuildContext context) async {
    DetailedLogger.ui(
      'Calendar picker opened',
      metadata: {'currentDate': selectedDate.toIso8601String()},
    );

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialEntryMode: DatePickerEntryMode.input,
    );

    if (pickedDate != null) {
      DetailedLogger.ui(
        'Calendar date selected',
        metadata: {'selectedDate': pickedDate.toIso8601String()},
      );

      onDateChanged(pickedDate);
    } else {
      DetailedLogger.ui('Calendar picker cancelled');
    }
  }
}

class _PillOption {
  final String label;
  final int days;

  const _PillOption(this.label, this.days);
}
