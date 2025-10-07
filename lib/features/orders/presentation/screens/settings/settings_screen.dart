import 'package:flutter/material.dart';
// flutter_hooks not needed after removing adjustable settings
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';
// SettingsService used only for sync info now
import '../../../../../shared/services/core/settings_service.dart';
// Connectivity and diagnostics UI moved to Tools
import 'header_templates_screen.dart';

class SettingsScreen extends HookConsumerWidget {
  const SettingsScreen({Key? key}) : super(key: key);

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

            _buildSectionHeader('Printing & Headers'),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.receipt_long),
                    title: const Text('Header Templates'),
                    subtitle: const Text('Customize receipt headers'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const HeaderTemplatesScreen(),
                        ),
                      );
                    },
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
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.blue,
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
  ) {
    return Card(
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
  }

  String _formatDateTime(DateTime dateTime) {
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${localTime.day}/${localTime.month}/${localTime.year} ${localTime.hour}:${localTime.minute.toString().padLeft(2, '0')}';
  }
}
