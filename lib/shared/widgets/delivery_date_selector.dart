import 'package:flutter/material.dart';
import '../services/core/detailed_logger.dart';
import '../services/core/settings_service.dart';

/// Production-grade delivery date selector with quick selection pills and calendar picker
///
/// Features:
/// - Quick selection pills for common durations (Tomorrow, 1w, 2w, etc.)
/// - Calendar picker integration
/// - Responsive layout
/// - Comprehensive logging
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Date display with calendar icon
        InkWell(
          onTap: () => _openCalendarPicker(context),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).colorScheme.outline),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_today,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Delivery Date: ${SettingsService.formatDate(selectedDate)}',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                Icon(
                  Icons.calendar_month,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Quick selection pills
        Text(
          'Quick Select:',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        _buildQuickSelectPills(context),
      ],
    );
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
      spacing: 8,
      runSpacing: 8,
      children: pills.map((pill) => _buildPill(context, pill)).toList(),
    );
  }

  Widget _buildPill(BuildContext context, _PillOption pill) {
    return InkWell(
      onTap: () => _selectPill(pill),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
          ),
        ),
        child: Text(
          pill.label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.w500,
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
