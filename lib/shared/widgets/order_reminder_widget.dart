import 'package:flutter/material.dart';
import '../constants/ui_constants.dart';

class OrderReminderWidget extends StatelessWidget {
  final bool reminderEnabled;
  final Function(bool enabled) onReminderEnabledChanged;

  const OrderReminderWidget({
    Key? key,
    required this.reminderEnabled,
    required this.onReminderEnabledChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: UIConstants.elevationSm,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.notifications_active,
                  size: 20,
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
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        reminderEnabled
                            ? '1 day before at 2:00 PM'
                            : 'No reminder set',
                        style: TextStyle(
                          fontSize: 13,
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
          ],
        ),
      ),
    );
  }
}
