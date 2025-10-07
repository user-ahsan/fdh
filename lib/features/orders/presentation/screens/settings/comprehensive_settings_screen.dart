import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/models/garment_type.dart';
import '../../../../../shared/services/core/connectivity_service.dart';
import '../sync/sync_diagnostics_screen.dart';
// Export/Import screen removed
import '../garments/garment_type_management_screen.dart';
import '../auth/login_screen.dart';

class ComprehensiveSettingsScreen extends HookConsumerWidget {
  const ComprehensiveSettingsScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncStatus = ref.watch(syncStatusProvider);
    final lastSyncTime = ref.watch(lastSyncTimeProvider);
    final connectivityStatus = ref.watch(connectivityStatusProvider);
    final connectionQuality = ref.watch(connectionQualityProvider);

    // Settings state
    final themeMode = useState(SettingsService.themeMode);
    final defaultSortOrder = useState(SettingsService.defaultSortOrder);
    final defaultSortField = useState(SettingsService.defaultSortField);
    final autoSyncEnabled = useState(SettingsService.autoSyncEnabled);
    final syncInterval = useState(SettingsService.syncIntervalMinutes);
    // Language settings removed as requested
    final currency = useState(SettingsService.currency);
    final dateFormat = useState(SettingsService.dateFormat);
    final timeFormat = useState(SettingsService.timeFormat);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) => _handleMenuAction(context, ref, value),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'export_settings',
                child: Row(
                  children: [
                    Icon(Icons.upload),
                    SizedBox(width: 8),
                    Text('Export Settings'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'import_settings',
                child: Row(
                  children: [
                    Icon(Icons.download),
                    SizedBox(width: 8),
                    Text('Import Settings'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'reset_settings',
                child: Row(
                  children: [
                    Icon(Icons.restore, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Reset to Defaults'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        children: [
          // User Account Section
          _buildSectionHeader('Account'),
          _buildAccountSection(context, ref),

          // Appearance Section
          _buildSectionHeader('Appearance'),
          _buildThemeSettings(context, themeMode),
          // Language settings removed as requested

          // Data & Sync Section
          _buildSectionHeader('Data & Sync'),
          _buildSyncSettings(
            context,
            ref,
            autoSyncEnabled,
            syncInterval,
            syncStatus,
            lastSyncTime,
          ),
          _buildConnectivityInfo(
            context,
            connectivityStatus,
            connectionQuality,
          ),

          // Order Management Section
          _buildSectionHeader('Order Management'),
          _buildSortSettings(context, defaultSortOrder, defaultSortField),
          _buildGarmentTypeSettings(context),

          // Localization Section
          _buildSectionHeader('Localization'),
          _buildLocalizationSettings(context, currency, dateFormat, timeFormat),

          // Data Management Section
          _buildSectionHeader('Data Management'),
          _buildDataManagementSection(context, ref),

          // About Section
          _buildSectionHeader('About'),
          _buildAboutSection(context),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.blue,
        ),
      ),
    );
  }

  Widget _buildAccountSection(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(currentUserProvider);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.blue,
              child: Icon(
                currentUser != null ? Icons.person : Icons.person_outline,
                color: Colors.white,
              ),
            ),
            title: Text(
              currentUser?.email ?? 'Not signed in',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              currentUser != null ? 'Signed in' : 'Tap to sign in',
            ),
            trailing: currentUser != null
                ? PopupMenuButton<String>(
                    onSelected: (value) =>
                        _handleAccountAction(context, ref, value),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'sign_out',
                        child: Row(
                          children: [
                            Icon(Icons.logout),
                            SizedBox(width: 8),
                            Text('Sign Out'),
                          ],
                        ),
                      ),
                    ],
                  )
                : const Icon(Icons.arrow_forward_ios),
            onTap: currentUser == null ? () => _navigateToLogin(context) : null,
          ),
        ],
      ),
    );
  }

  Widget _buildThemeSettings(
    BuildContext context,
    ValueNotifier<String> themeMode,
  ) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.palette),
            title: const Text('Theme'),
            subtitle: Text(_getThemeDisplayName(themeMode.value)),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showThemeDialog(context, themeMode),
          ),
        ],
      ),
    );
  }

  // Language settings removed as requested

  Widget _buildSyncSettings(
    BuildContext context,
    WidgetRef ref,
    ValueNotifier<bool> autoSyncEnabled,
    ValueNotifier<int> syncInterval,
    String syncStatus,
    DateTime? lastSyncTime,
  ) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.sync),
            title: const Text('Auto Sync'),
            subtitle: const Text('Automatically sync data in background'),
            value: autoSyncEnabled.value,
            onChanged: (value) async {
              autoSyncEnabled.value = value;
              await SettingsService.setAutoSyncEnabled(value);
            },
          ),
          if (autoSyncEnabled.value) ...[
            ListTile(
              leading: const Icon(Icons.timer),
              title: const Text('Sync Interval'),
              subtitle: Text('${syncInterval.value} minutes'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () => _showSyncIntervalDialog(context, syncInterval),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.sync_problem),
            title: const Text('Sync Status'),
            subtitle: Text(_getSyncStatusText(syncStatus, lastSyncTime)),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _navigateToSyncDiagnostics(context),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectivityInfo(
    BuildContext context,
    bool isConnected,
    AsyncValue<ConnectionQuality> connectionQuality,
  ) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: Icon(
          isConnected ? Icons.wifi : Icons.wifi_off,
          color: isConnected ? Colors.green : Colors.red,
        ),
        title: const Text('Network Status'),
        subtitle: Text(
          isConnected
              ? 'Connected (${connectionQuality.when(data: (quality) => quality.name, loading: () => 'Checking...', error: (_, __) => 'Unknown')})'
              : 'Disconnected',
        ),
      ),
    );
  }

  Widget _buildSortSettings(
    BuildContext context,
    ValueNotifier<String> defaultSortOrder,
    ValueNotifier<String> defaultSortField,
  ) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.sort),
            title: const Text('Default Sort Field'),
            subtitle: Text(_getSortFieldDisplayName(defaultSortField.value)),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showSortFieldDialog(context, defaultSortField),
          ),
          ListTile(
            leading: const Icon(Icons.arrow_upward),
            title: const Text('Default Sort Order'),
            subtitle: Text(_getSortOrderDisplayName(defaultSortOrder.value)),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showSortOrderDialog(context, defaultSortOrder),
          ),
        ],
      ),
    );
  }

  Widget _buildGarmentTypeSettings(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.category),
            title: const Text('Manage Garment Types'),
            subtitle: const Text('Add, edit, or remove custom garment types'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _navigateToGarmentManagement(context),
          ),
          ListTile(
            leading: const Icon(Icons.star),
            title: const Text('Default Garment Type'),
            subtitle: Text(SettingsService.defaultGarmentType.displayName),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showDefaultGarmentTypeDialog(context),
          ),
        ],
      ),
    );
  }

  Widget _buildLocalizationSettings(
    BuildContext context,
    ValueNotifier<String> currency,
    ValueNotifier<String> dateFormat,
    ValueNotifier<String> timeFormat,
  ) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.attach_money),
            title: const Text('Currency'),
            subtitle: Text(currency.value),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showCurrencyDialog(context, currency),
          ),
          ListTile(
            leading: const Icon(Icons.calendar_today),
            title: const Text('Date Format'),
            subtitle: Text(dateFormat.value),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showDateFormatDialog(context, dateFormat),
          ),
          ListTile(
            leading: const Icon(Icons.access_time),
            title: const Text('Time Format'),
            subtitle: Text(timeFormat.value == '24' ? '24-hour' : '12-hour'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showTimeFormatDialog(context, timeFormat),
          ),
        ],
      ),
    );
  }

  Widget _buildDataManagementSection(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          // Export/Import Data tile removed
          ListTile(
            leading: const Icon(Icons.storage),
            title: const Text('Storage Usage'),
            subtitle: const Text('View app storage information'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showStorageInfo(context),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutSection(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.info),
            title: const Text('App Version'),
            subtitle: const Text('1.0.0'),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip),
            title: const Text('Privacy Policy'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showPrivacyPolicy(context),
          ),
          ListTile(
            leading: const Icon(Icons.description),
            title: const Text('Terms of Service'),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () => _showTermsOfService(context),
          ),
        ],
      ),
    );
  }

  // Helper methods for display names
  String _getThemeDisplayName(String theme) {
    switch (theme) {
      case 'light':
        return 'Light';
      case 'dark':
        return 'Dark';
      case 'system':
        return 'System';
      default:
        return 'System';
    }
  }

  // Language display name method removed as requested

  String _getSortFieldDisplayName(String field) {
    switch (field) {
      case 'created_at':
        return 'Creation Date';
      case 'delivery_date':
        return 'Delivery Date';
      case 'customer_name':
        return 'Customer Name';
      case 'order_number':
        return 'Order Number';
      case 'status':
        return 'Status';
      default:
        return 'Creation Date';
    }
  }

  String _getSortOrderDisplayName(String order) {
    return order == 'desc' ? 'Newest First' : 'Oldest First';
  }

  String _getSyncStatusText(String status, DateTime? lastSync) {
    if (lastSync == null) return 'Never synced';
    final timeAgo = DateTime.now().difference(lastSync);
    if (timeAgo.inMinutes < 1) return 'Just now';
    if (timeAgo.inMinutes < 60) return '${timeAgo.inMinutes}m ago';
    if (timeAgo.inHours < 24) return '${timeAgo.inHours}h ago';
    return '${timeAgo.inDays}d ago';
  }

  // Navigation methods
  void _navigateToLogin(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (context) => const LoginScreen()));
  }

  void _navigateToSyncDiagnostics(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const SyncDiagnosticsScreen()),
    );
  }

  void _navigateToGarmentManagement(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const GarmentTypeManagementScreen(),
      ),
    );
  }

  // Export/Import navigation removed

  // Dialog methods
  void _showThemeDialog(BuildContext context, ValueNotifier<String> themeMode) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Select Theme'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String>(
              title: const Text('Light'),
              value: 'light',
              groupValue: themeMode.value,
              onChanged: (value) async {
                themeMode.value = value!;
                await SettingsService.setThemeMode(value);
                Navigator.of(context).pop();
                // Force rebuild to apply theme changes
                if (context.mounted) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => const ComprehensiveSettingsScreen(),
                    ),
                  );
                }
              },
            ),
            RadioListTile<String>(
              title: const Text('Dark'),
              value: 'dark',
              groupValue: themeMode.value,
              onChanged: (value) async {
                themeMode.value = value!;
                await SettingsService.setThemeMode(value);
                Navigator.of(context).pop();
                // Force rebuild to apply theme changes
                if (context.mounted) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => const ComprehensiveSettingsScreen(),
                    ),
                  );
                }
              },
            ),
            RadioListTile<String>(
              title: const Text('System'),
              value: 'system',
              groupValue: themeMode.value,
              onChanged: (value) async {
                themeMode.value = value!;
                await SettingsService.setThemeMode(value);
                Navigator.of(context).pop();
                // Force rebuild to apply theme changes
                if (context.mounted) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => const ComprehensiveSettingsScreen(),
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // Language dialog removed as requested

  void _showSortFieldDialog(
    BuildContext context,
    ValueNotifier<String> sortField,
  ) {
    final fields = [
      {'value': 'created_at', 'label': 'Creation Date'},
      {'value': 'delivery_date', 'label': 'Delivery Date'},
      {'value': 'customer_name', 'label': 'Customer Name'},
      {'value': 'order_number', 'label': 'Order Number'},
      {'value': 'status', 'label': 'Status'},
    ];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Default Sort Field'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: fields
              .map(
                (field) => RadioListTile<String>(
                  title: Text(field['label']!),
                  value: field['value']!,
                  groupValue: sortField.value,
                  onChanged: (value) {
                    sortField.value = value!;
                    SettingsService.setDefaultSortField(value);
                    Navigator.of(context).pop();
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void _showSortOrderDialog(
    BuildContext context,
    ValueNotifier<String> sortOrder,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Default Sort Order'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String>(
              title: const Text('Newest First'),
              value: 'desc',
              groupValue: sortOrder.value,
              onChanged: (value) {
                sortOrder.value = value!;
                SettingsService.setDefaultSortOrder(value);
                Navigator.of(context).pop();
              },
            ),
            RadioListTile<String>(
              title: const Text('Oldest First'),
              value: 'asc',
              groupValue: sortOrder.value,
              onChanged: (value) {
                sortOrder.value = value!;
                SettingsService.setDefaultSortOrder(value);
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showSyncIntervalDialog(
    BuildContext context,
    ValueNotifier<int> syncInterval,
  ) {
    final intervals = [5, 10, 15, 30, 60, 120];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sync Interval'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: intervals
              .map(
                (interval) => RadioListTile<int>(
                  title: Text('$interval minutes'),
                  value: interval,
                  groupValue: syncInterval.value,
                  onChanged: (value) {
                    syncInterval.value = value!;
                    SettingsService.setSyncIntervalMinutes(value);
                    Navigator.of(context).pop();
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void _showDefaultGarmentTypeDialog(BuildContext context) {
    final allTypes = SettingsService.getAllGarmentTypes();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Default Garment Type'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: allTypes
              .map(
                (type) => RadioListTile<GarmentType>(
                  title: Text(type.displayName),
                  value: type,
                  groupValue: SettingsService.defaultGarmentType,
                  onChanged: (value) {
                    SettingsService.setDefaultGarmentType(value!);
                    Navigator.of(context).pop();
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void _showCurrencyDialog(
    BuildContext context,
    ValueNotifier<String> currency,
  ) {
    final currencies = ['PKR', 'USD', 'EUR', 'GBP', 'INR'];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Currency'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: currencies
              .map(
                (curr) => RadioListTile<String>(
                  title: Text(curr),
                  value: curr,
                  groupValue: currency.value,
                  onChanged: (value) {
                    currency.value = value!;
                    SettingsService.setCurrency(value);
                    Navigator.of(context).pop();
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void _showDateFormatDialog(
    BuildContext context,
    ValueNotifier<String> dateFormat,
  ) {
    final formats = ['dd/MM/yyyy', 'MM/dd/yyyy', 'yyyy-MM-dd', 'dd-MM-yyyy'];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Date Format'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: formats
              .map(
                (format) => RadioListTile<String>(
                  title: Text(format),
                  value: format,
                  groupValue: dateFormat.value,
                  onChanged: (value) {
                    dateFormat.value = value!;
                    SettingsService.setDateFormat(value);
                    Navigator.of(context).pop();
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void _showTimeFormatDialog(
    BuildContext context,
    ValueNotifier<String> timeFormat,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Time Format'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String>(
              title: const Text('24-hour'),
              value: '24',
              groupValue: timeFormat.value,
              onChanged: (value) {
                timeFormat.value = value!;
                SettingsService.setTimeFormat(value);
                Navigator.of(context).pop();
              },
            ),
            RadioListTile<String>(
              title: const Text('12-hour'),
              value: '12',
              groupValue: timeFormat.value,
              onChanged: (value) {
                timeFormat.value = value!;
                SettingsService.setTimeFormat(value);
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showStorageInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Storage Information'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('Database Size'),
              subtitle: Text('Calculating...'),
            ),
            ListTile(
              title: Text('Cache Size'),
              subtitle: Text('Calculating...'),
            ),
            ListTile(
              title: Text('Total App Size'),
              subtitle: Text('Calculating...'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicy(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Privacy Policy'),
        content: const SingleChildScrollView(
          child: Text(
            'This app collects and stores your order data locally on your device. '
            'Data is synced to secure cloud storage when you sign in. '
            'We do not share your personal information with third parties.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showTermsOfService(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terms of Service'),
        content: const SingleChildScrollView(
          child: Text(
            'By using this app, you agree to use it responsibly and in accordance '
            'with applicable laws. The app is provided as-is without warranties.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // Action handlers
  Future<void> _handleAccountAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    switch (action) {
      case 'sign_out':
        try {
          await ref.read(authServiceProvider).signOut();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Signed out successfully')),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('Error signing out: $e')));
          }
        }
        break;
    }
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    switch (action) {
      case 'export_settings':
        _exportSettings(context);
        break;
      case 'import_settings':
        _importSettings(context);
        break;
      case 'reset_settings':
        _resetSettings(context);
        break;
    }
  }

  Future<void> _exportSettings(BuildContext context) async {
    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      // Export settings
      final settings = SettingsService.exportSettings();
      final jsonString = jsonEncode(settings);

      // Get documents directory
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/settings_backup.json');
      await file.writeAsString(jsonString);

      // Close loading dialog
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      // Share the file
      await Share.shareXFiles([
        XFile(file.path),
      ], text: 'Settings backup from Order Management App');

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Settings exported successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      // Close loading dialog if still open
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _importSettings(BuildContext context) async {
    try {
      // Pick file
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result == null || result.files.isEmpty) return;

      final file = File(result.files.first.path!);
      final jsonString = await file.readAsString();
      final settings = jsonDecode(jsonString) as Map<String, dynamic>;

      // Show confirmation dialog
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Import Settings'),
          content: const Text(
            'This will replace your current settings. Are you sure you want to continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Import'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      // Import settings
      await _importSettingsFromMap(settings);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Settings imported successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _importSettingsFromMap(Map<String, dynamic> settings) async {
    // Import all settings
    if (settings.containsKey('themeMode')) {
      await SettingsService.setThemeMode(settings['themeMode']);
    }
    if (settings.containsKey('defaultSortOrder')) {
      await SettingsService.setDefaultSortOrder(settings['defaultSortOrder']);
    }
    if (settings.containsKey('defaultSortField')) {
      await SettingsService.setDefaultSortField(settings['defaultSortField']);
    }
    if (settings.containsKey('itemsPerPage')) {
      await SettingsService.setItemsPerPage(settings['itemsPerPage']);
    }
    if (settings.containsKey('showImages')) {
      await SettingsService.setShowImages(settings['showImages']);
    }
    if (settings.containsKey('measurementUnits')) {
      await SettingsService.setMeasurementUnits(settings['measurementUnits']);
    }
    if (settings.containsKey('autoSyncEnabled')) {
      await SettingsService.setAutoSyncEnabled(settings['autoSyncEnabled']);
    }
    if (settings.containsKey('syncIntervalMinutes')) {
      await SettingsService.setSyncIntervalMinutes(
        settings['syncIntervalMinutes'],
      );
    }
    if (settings.containsKey('syncOnStartup')) {
      await SettingsService.setSyncOnStartup(settings['syncOnStartup']);
    }
    if (settings.containsKey('businessName')) {
      await SettingsService.setBusinessName(settings['businessName']);
    }
    if (settings.containsKey('businessAddress')) {
      await SettingsService.setBusinessAddress(settings['businessAddress']);
    }
    if (settings.containsKey('businessPhone')) {
      await SettingsService.setBusinessPhone(settings['businessPhone']);
    }
    if (settings.containsKey('taxRate')) {
      await SettingsService.setTaxRate(settings['taxRate']);
    }
    if (settings.containsKey('currency')) {
      await SettingsService.setCurrency(settings['currency']);
    }
    if (settings.containsKey('dateFormat')) {
      await SettingsService.setDateFormat(settings['dateFormat']);
    }
    if (settings.containsKey('timeFormat')) {
      await SettingsService.setTimeFormat(settings['timeFormat']);
    }
    if (settings.containsKey('defaultPrintMethod')) {
      await SettingsService.setDefaultPrintMethod(
        settings['defaultPrintMethod'],
      );
    }
    if (settings.containsKey('printHeader')) {
      await SettingsService.setPrintHeader(settings['printHeader']);
    }
    if (settings.containsKey('printFooter')) {
      await SettingsService.setPrintFooter(settings['printFooter']);
    }
    if (settings.containsKey('printLogo')) {
      await SettingsService.setPrintLogo(settings['printLogo']);
    }
    if (settings.containsKey('customGarmentTypes')) {
      final typesJson = settings['customGarmentTypes'] as List<dynamic>;
      final types = typesJson
          .map((json) => GarmentType.fromJson(json))
          .toList();
      await SettingsService.setCustomGarmentTypes(types);
    }
  }

  Future<void> _resetSettings(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Settings'),
        content: const Text(
          'Are you sure you want to reset all settings to default?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Reset'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await SettingsService.resetToDefaults();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Settings reset to defaults')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error resetting settings: $e')),
          );
        }
      }
    }
  }
}
