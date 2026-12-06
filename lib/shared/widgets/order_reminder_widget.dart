// Reminder toggle for the order screen.
//
// The inner reminder pills (1d, 5d, 7d) are deliberately different from
// the upper order selection pills (the delivery date pills). The delivery
// date pills are large, filled, fully rounded pills. The reminder pills
// are small, outlined, square cornered chips with a bell mark and no
// fill, so the two can never be confused at a glance.
library;

import 'package:flutter/material.dart';

import '../constants/app_theme.dart';
import '../constants/ui_constants.dart';
import '../services/notifications/reminder_settings.dart';

class OrderReminderWidget extends StatelessWidget {
  const OrderReminderWidget({
    required this.reminderEnabled,
    required this.onReminderEnabledChanged,
    super.key,
    this.settings = const ReminderSettings(),
    this.onSettingsChanged,
  });

  final bool reminderEnabled;
  final Function(bool enabled) onReminderEnabledChanged;

  /// The account reminder settings, which choose the pill days.
  final ReminderSettings settings;

  /// Called when the user toggles a reminder day pill.
  final ValueChanged<ReminderSettings>? onSettingsChanged;

  @override
  Widget build(BuildContext context) => Card(
    elevation: UIConstants.elevationSm,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_active,
                size: 28,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Reminder',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      reminderEnabled
                          ? 'Reminds ${settings.dayLabels.join(', ')} before at ${settings.timeOfDay.format(context)}'
                          : 'No reminder set',
                      style: TextStyle(
                        fontSize: 15,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: reminderEnabled,
                onChanged: onReminderEnabledChanged,
              ),
            ],
          ),
          if (reminderEnabled) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final day in <int>[1, 3, 5, 7])
                  _ReminderPill(
                    label: '${day}d',
                    selected: settings.daysBeforeDelivery.contains(day),
                    onTap: onSettingsChanged == null
                        ? null
                        : () {
                            final next = Set<int>.of(
                              settings.daysBeforeDelivery,
                            );
                            if (next.contains(day)) {
                              next.remove(day);
                            } else {
                              next.add(day);
                            }
                            if (next.isEmpty) next.add(1);
                            onSettingsChanged!(
                              settings.copyWith(daysBeforeDelivery: next),
                            );
                          },
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

/// A reminder pill. Small, outlined, square corners, bell mark, no fill.
/// Nothing like the large filled rounded delivery date pills above it.
class _ReminderPill extends StatelessWidget {
  const _ReminderPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      key: ValueKey<String>('reminder_pill_$label'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? FdhColors.successBackground : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? FdhColors.success : FdhColors.border,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.notifications_none,
              size: 18,
              color: selected ? FdhColors.success : FdhColors.muted,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? FdhColors.success : FdhColors.muted,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
