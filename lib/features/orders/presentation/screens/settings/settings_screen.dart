import 'package:flutter/material.dart';
// flutter_hooks not needed after removing adjustable settings
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';
// SettingsService used only for sync info now
import '../../../../../shared/constants/app_theme.dart';
import '../../../../../shared/services/core/app_language.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/services/notifications/reminder_notification_service.dart';
import '../../../../../shared/services/notifications/reminder_settings.dart';

// Connectivity and diagnostics UI moved to Tools
// PDF Header moved to Tools > Business Profile

class SettingsScreen extends HookConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncStatus = ref.watch(syncStatusProvider);
    final lastSyncTime = ref.watch(lastSyncTimeProvider);
    // Restore core adjustable settings
    final themeMode = useState<String>(SettingsService.themeMode);
    final timeBasedTheme = useState<bool>(SettingsService.timeBasedTheme);
    final dateFormat = useState<String>(SettingsService.dateFormat);
    final timeFormat = useState<String>(SettingsService.timeFormat);
    final syncOnStartup = useState<bool>(SettingsService.syncOnStartup);
    final language = LanguageService.instance;
    final reminderSettings = useState(const ReminderSettings());
    final reminderStore = useState<ReminderSettingsStore?>(null);
    final accountId = ref.watch(currentUserProvider)?.id ?? 'local';
    final notificationDiagnosis = useState<NotificationDiagnosis?>(null);
    useEffect(() {
      ReminderSettingsStore.load().then((store) {
        reminderStore.value = store;
        reminderSettings.value = store.settingsFor(accountId);
      });
      ReminderNotificationService().diagnose().then((result) {
        notificationDiagnosis.value = result;
      });
      return null;
    }, [accountId]);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: RefreshIndicator(
        onRefresh: () async {
          // Pull-to-refresh should push local settings to remote and refresh sync status
          try {
            await SettingsService.syncToRemote();
            ref.read(syncStatusProvider.notifier).state = 'synced';
            ref.read(lastSyncTimeProvider.notifier).state = DateTime.now();
          } catch (_) {
            ref.read(syncStatusProvider.notifier).state = 'failed';
          }
        },
        child: ListView(
          children: [
            _buildSectionHeader('Account'),
            _buildAccountSection(context, ref),

            _buildSectionHeader('Appearance'),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.palette),
                    title: const Text('Theme Mode'),
                    subtitle: Text(
                      themeMode.value == 'system'
                          ? 'Follow system theme'
                          : themeMode.value == 'light'
                          ? 'Light mode'
                          : 'Dark mode',
                    ),
                    trailing: DropdownButton<String>(
                      value: themeMode.value,
                      onChanged: (value) async {
                        if (value == null) return;
                        themeMode.value = value;
                        await SettingsService.setThemeMode(value);
                        ref.read(themeModeProvider.notifier).state = value;
                      },
                      items: const [
                        DropdownMenuItem(value: 'light', child: Text('Light')),
                        DropdownMenuItem(value: 'dark', child: Text('Dark')),
                        DropdownMenuItem(
                          value: 'system',
                          child: Text('System'),
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Time-based Theme'),
                    subtitle: const Text(
                      'Automatically switch between light and dark mode based on time',
                    ),
                    value: timeBasedTheme.value,
                    onChanged: (value) async {
                      timeBasedTheme.value = value;
                      await SettingsService.setTimeBasedTheme(value);
                      ref.read(timeBasedThemeProvider.notifier).state = value;
                    },
                  ),
                ],
              ),
            ),

            _buildSectionHeader('Date & Time'),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.calendar_today),
                    title: const Text('Date Format'),
                    subtitle: Text(dateFormat.value),
                    trailing: DropdownButton<String>(
                      value: dateFormat.value,
                      onChanged: (value) async {
                        if (value == null) return;
                        dateFormat.value = value;
                        await SettingsService.setDateFormat(value);
                      },
                      items: const [
                        DropdownMenuItem(
                          value: 'dd/MM/yyyy',
                          child: Text('dd/MM/yyyy'),
                        ),
                        DropdownMenuItem(
                          value: 'MM/dd/yyyy',
                          child: Text('MM/dd/yyyy'),
                        ),
                        DropdownMenuItem(
                          value: 'yyyy-MM-dd',
                          child: Text('yyyy-MM-dd'),
                        ),
                        DropdownMenuItem(
                          value: 'dd-MM-yyyy',
                          child: Text('dd-MM-yyyy'),
                        ),
                      ],
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.access_time),
                    title: const Text('Time Format'),
                    subtitle: Text(
                      timeFormat.value == '24' ? '24-hour' : '12-hour',
                    ),
                    trailing: DropdownButton<String>(
                      value: timeFormat.value,
                      onChanged: (value) async {
                        if (value == null) return;
                        timeFormat.value = value;
                        await SettingsService.setTimeFormat(value);
                      },
                      items: const [
                        DropdownMenuItem(value: '24', child: Text('24-hour')),
                        DropdownMenuItem(value: '12', child: Text('12-hour')),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            _buildSectionHeader('Sync'),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Sync on Startup'),
                    value: syncOnStartup.value,
                    onChanged: (value) async {
                      syncOnStartup.value = value;
                      await SettingsService.setSyncOnStartup(value);
                    },
                  ),
                ],
              ),
            ),

            _buildSectionHeader('Language'),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'App language, for measurements, dashboard, orders, and settings',
                      style: TextStyle(fontSize: 15),
                    ),
                    const SizedBox(height: 12),
                    ValueListenableBuilder<AppLanguage>(
                      valueListenable: language.languageNotifier,
                      builder: (context, current, _) =>
                          SegmentedButton<AppLanguage>(
                            segments: const [
                              ButtonSegment<AppLanguage>(
                                value: AppLanguage.english,
                                label: Text('English'),
                              ),
                              ButtonSegment<AppLanguage>(
                                value: AppLanguage.urdu,
                                label: Text('اردو'),
                              ),
                            ],
                            selected: {current},
                            onSelectionChanged: (selection) {
                              language.setLanguage(selection.first);
                            },
                          ),
                    ),
                  ],
                ),
              ),
            ),

            _buildSectionHeader('Reminders'),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Order reminders'),
                    subtitle: const Text(
                      'Remind before each delivery, on the days below',
                    ),
                    value: reminderSettings.value.enabled,
                    onChanged: (value) async {
                      final next = reminderSettings.value.copyWith(
                        enabled: value,
                      );
                      reminderSettings.value = next;
                      await reminderStore.value?.save(accountId, next);
                    },
                  ),
                  if (reminderSettings.value.enabled)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (final day in <int>[1, 3, 5, 7])
                            FilterChip(
                              key: ValueKey<String>('settings_reminder_$day'),
                              label: Text('${day}d'),
                              selected: reminderSettings
                                  .value
                                  .daysBeforeDelivery
                                  .contains(day),
                              onSelected: (selected) async {
                                final days = Set<int>.of(
                                  reminderSettings.value.daysBeforeDelivery,
                                );
                                if (selected) {
                                  days.add(day);
                                } else {
                                  days.remove(day);
                                }
                                if (days.isEmpty) days.add(1);
                                final next = reminderSettings.value.copyWith(
                                  daysBeforeDelivery: days,
                                );
                                reminderSettings.value = next;
                                await reminderStore.value?.save(
                                  accountId,
                                  next,
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  if (reminderSettings.value.enabled)
                    ListTile(
                      leading: const Icon(Icons.access_time),
                      title: const Text('Reminder time'),
                      subtitle: Text(
                        reminderSettings.value.timeOfDay.format(context),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: reminderSettings.value.timeOfDay,
                        );
                        if (picked != null) {
                          final next = reminderSettings.value.copyWith(
                            timeOfDay: picked,
                          );
                          reminderSettings.value = next;
                          await reminderStore.value?.save(accountId, next);
                        }
                      },
                    ),
                  ListTile(
                    leading: const Icon(Icons.notifications_active),
                    title: const Text('Send test notification'),
                    subtitle: Text(
                      notificationDiagnosis.value == null
                          ? 'Checking notification status...'
                          : notificationDiagnosis.value!.healthy
                          ? 'Notifications are working on this device'
                          : 'Notifications are not working yet: ${notificationDiagnosis.value}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final ok = await ReminderNotificationService()
                          .showTestNotification();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Test notification sent'
                                  : 'Test notification failed. Check notification permission in system settings.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),

            // Also show Sync status
            _buildSectionHeader('Sync'),
            _buildSyncInfo(context, syncStatus, lastSyncTime),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
        color: FdhColors.heading,
      ),
    ),
  );

  Widget _buildAccountSection(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(user?.email ?? 'Not signed in'),
            subtitle: const Text('Account information'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Sign Out'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              try {
                await ref.read(authServiceProvider).signOut();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Sign out failed: $e')),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSyncInfo(
    BuildContext context,
    String syncStatus,
    DateTime? lastSyncTime,
  ) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Column(
      children: [
        ListTile(
          leading: const Icon(Icons.sync),
          title: const Text('Sync Status'),
          subtitle: Text(syncStatus),
        ),
        ListTile(
          leading: const Icon(Icons.access_time),
          title: const Text('Last Sync'),
          subtitle: Text(
            lastSyncTime != null ? _formatDateTime(lastSyncTime) : 'Never',
          ),
        ),
      ],
    ),
  );

  String _formatDateTime(DateTime dateTime) {
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${localTime.day}/${localTime.month}/${localTime.year} ${localTime.hour}:${localTime.minute.toString().padLeft(2, '0')}';
  }
}
