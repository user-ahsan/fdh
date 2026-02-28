import 'package:flutter/material.dart';

import '../constants/ui_constants.dart';
import '../services/core/detailed_logger.dart';
import '../services/core/settings_service.dart';

/// Production-grade delivery date selector with quick selection pills and calendar picker
///
/// Features:
/// - Quick selection pills with abbreviated labels (1D, 2D, 1W, etc.)
/// - Pills expand to show full text when selected
/// - Calendar picker integration
/// - Responsive layout
/// - Comprehensive logging
/// - Professional card design with urgency indicator
class DeliveryDateSelector extends StatefulWidget {

  const DeliveryDateSelector({
    required this.selectedDate, required this.onDateChanged, super.key,
  });
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateChanged;

  @override
  State<DeliveryDateSelector> createState() => _DeliveryDateSelectorState();
}

class _DeliveryDateSelectorState extends State<DeliveryDateSelector> {
  String? _selectedPillLabel;

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui(
      'DeliveryDateSelector built',
      metadata: {'selectedDate': widget.selectedDate.toIso8601String()},
    );

    final daysUntilDelivery = widget.selectedDate
        .difference(DateTime.now())
        .inDays;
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
                            SettingsService.formatDate(widget.selectedDate),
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
      const _PillOption('1D', '1 Day', 1),
      const _PillOption('2D', '2 Days', 2),
      const _PillOption('3D', '3 Days', 3),
      const _PillOption('1W', '1 Week', 7),
      const _PillOption('2W', '2 Weeks', 14),
      const _PillOption('3W', '3 Weeks', 21),
      const _PillOption('1M', '1 Month', 30),
      const _PillOption('1.5M', '1.5 Months', 45),
      const _PillOption('2M', '2 Months', 60),
    ];

    return Wrap(
      spacing: UIConstants.spacingSm,
      runSpacing: UIConstants.spacingSm,
      children: pills.map((pill) => _buildPill(context, pill)).toList(),
    );
  }

  Widget _buildPill(BuildContext context, _PillOption pill) {
    final isSelected = _selectedPillLabel == pill.abbreviation;
    final displayLabel = isSelected ? pill.fullLabel : pill.abbreviation;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _selectPill(pill),
        borderRadius: BorderRadius.circular(UIConstants.radiusFull),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(
            horizontal: isSelected
                ? UIConstants.spacing * 1.2
                : UIConstants.spacing,
            vertical: UIConstants.spacingSm,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(
                    context,
                  ).colorScheme.primaryContainer.withOpacity(0.5),
            borderRadius: BorderRadius.circular(UIConstants.radiusFull),
            border: Border.all(
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.primary.withOpacity(0.3),
              width: isSelected ? 2.0 : UIConstants.borderWidthThin,
            ),
          ),
          child: Text(
            displayLabel,
            style: UITextStyles.bodyMedium(context).copyWith(
              color: isSelected
                  ? Theme.of(context).colorScheme.onPrimary
                  : Theme.of(context).colorScheme.onPrimaryContainer,
              fontWeight: isSelected
                  ? UIConstants.fontWeightBold
                  : UIConstants.fontWeightMedium,
            ),
          ),
        ),
      ),
    );
  }

  void _selectPill(_PillOption pill) {
    final newDate = DateTime.now().add(Duration(days: pill.days));

    setState(() {
      _selectedPillLabel = pill.abbreviation;
    });

    DetailedLogger.ui(
      'DeliveryDate pill selected',
      metadata: {
        'abbreviation': pill.abbreviation,
        'fullLabel': pill.fullLabel,
        'days': pill.days,
        'calculatedDate': newDate.toIso8601String(),
      },
    );

    widget.onDateChanged(newDate);
  }

  Future<void> _openCalendarPicker(BuildContext context) async {
    DetailedLogger.ui(
      'Calendar picker opened',
      metadata: {'currentDate': widget.selectedDate.toIso8601String()},
    );

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: widget.selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialEntryMode: DatePickerEntryMode.input,
    );

    if (pickedDate != null) {
      setState(() {
        _selectedPillLabel = null;
      });

      DetailedLogger.ui(
        'Calendar date selected',
        metadata: {'selectedDate': pickedDate.toIso8601String()},
      );

      widget.onDateChanged(pickedDate);
    } else {
      DetailedLogger.ui('Calendar picker cancelled');
    }
  }
}

class _PillOption {

  const _PillOption(this.abbreviation, this.fullLabel, this.days);
  final String abbreviation;
  final String fullLabel;
  final int days;
}
