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
// export/import moved out of settings
import '../garments/garment_type_management_screen.dart';
import '../sync/sync_diagnostics_screen.dart';
// Export/Import screen removed
import '../analytics/analytics_dashboard_screen.dart';
import '../auth/login_screen.dart';

@deprecated
class UnifiedSettingsScreen extends HookConsumerWidget {
  const UnifiedSettingsScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncStatus = ref.watch(syncStatusProvider);
    final lastSyncTime = ref.watch(lastSyncTimeProvider);
    final connectivityStatus = ref.watch(connectivityStatusProvider);

    // Settings state
    final themeMode = useState(SettingsService.themeMode);
    final timeBasedTheme = useState(SettingsService.timeBasedTheme);
    final defaultSortOrder = useState(SettingsService.defaultSortOrder);
    final defaultSortField = useState(SettingsService.defaultSortField);
    final itemsPerPage = useState(SettingsService.itemsPerPage);
    final measurementUnits = useState(SettingsService.measurementUnits);
    final autoSyncEnabled = useState(SettingsService.autoSyncEnabled);
    final syncInterval = useState(SettingsService.syncIntervalMinutes);
    final syncOnStartup = useState(SettingsService.syncOnStartup);
    final businessName = useState(SettingsService.businessName);
    final businessLogo = useState(SettingsService.businessLogo);
    final businessNtn = useState(SettingsService.businessNtn);
    final businessAddress = useState(SettingsService.businessAddress);
    final businessPhone = useState(SettingsService.businessPhone);
    final taxRate = useState(SettingsService.taxRate);
    final currency = useState(SettingsService.currency);
    final dateFormat = useState(SettingsService.dateFormat);
    final timeFormat = useState(SettingsService.timeFormat);
    final defaultPrintMethod = useState(SettingsService.defaultPrintMethod);
    final printHeader = useState(SettingsService.printHeader);
    final printFooter = useState(SettingsService.printFooter);
    final printLogo = useState(SettingsService.printLogo);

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
                    Icon(Icons.download),
                    SizedBox(width: 8),
                    Text('Export Settings'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'import_settings',
                child: Row(
                  children: [
                    Icon(Icons.upload),
                    SizedBox(width: 8),
                    Text('Import Settings'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              // Data import/export moved to app drawer screen
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'reset_settings',
                child: Row(
                  children: [
                    Icon(Icons.refresh),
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
          // Theme Settings
          _buildSectionHeader('Theme & Appearance'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _buildThemeModeTile(themeMode, ref),
                SwitchListTile(
                  title: const Text('Time-based Theme'),
                  subtitle: const Text(
                    'Automatically switch between light and dark mode based on time',
                  ),
                  value: timeBasedTheme.value,
                  onChanged: (value) {
                    timeBasedTheme.value = value;
                    SettingsService.setTimeBasedTheme(value);
                    ref.read(timeBasedThemeProvider.notifier).state = value;
                  },
                ),
              ],
            ),
          ),

          // Display Settings
          _buildSectionHeader('Display & Layout'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _buildSortFieldTile(defaultSortField),
                _buildSortOrderTile(defaultSortOrder),
                _buildSliderTile('Items per page', itemsPerPage, 10, 50),
              ],
            ),
          ),

          // Garment Customization
          _buildSectionHeader('Garment Customization'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _buildNavigationTile(
                  'Manage Garment Types',
                  'Add, edit, or remove garment types',
                  Icons.category,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const GarmentTypeManagementScreen(),
                    ),
                  ),
                ),
                _buildDropdownTile('Measurement Units', measurementUnits, [
                  'inches',
                  'centimeters',
                  'millimeters',
                ]),
                // Removed Default Measurements per request
              ],
            ),
          ),

          // Sync Settings
          _buildSectionHeader('Sync & Connectivity'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _buildSyncStatusTile(
                  syncStatus,
                  lastSyncTime,
                  connectivityStatus,
                ),
                _buildSwitchTile('Auto Sync', autoSyncEnabled),
                _buildSliderTile(
                  'Sync Interval (minutes)',
                  syncInterval,
                  5,
                  120,
                ),
                _buildSwitchTile('Sync on Startup', syncOnStartup),
                _buildNavigationTile(
                  'Sync Diagnostics',
                  'View sync status and troubleshoot issues',
                  Icons.bug_report,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SyncDiagnosticsScreen(),
                    ),
                  ),
                ),
                _buildActionTile(
                  'Upload Pending Attachments',
                  'Manually upload all pending image attachments',
                  Icons.cloud_upload,
                  () => _uploadPendingAttachments(context, ref),
                ),
                _buildActionTile(
                  'Check Pending Attachments',
                  'View all pending attachments in database',
                  Icons.search,
                  () => _checkPendingAttachments(context, ref),
                ),
              ],
            ),
          ),

          // Date & Time Settings
          _buildSectionHeader('Date & Time'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _buildDropdownTile('Date Format', dateFormat, [
                  'dd/MM/yyyy',
                  'MM/dd/yyyy',
                  'yyyy-MM-dd',
                  'dd-MM-yyyy',
                ]),
                _buildDropdownTile('Time Format', timeFormat, ['24', '12']),
              ],
            ),
          ),

          // Print Settings
          _buildSectionHeader('Print Settings'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _buildDropdownTile('Default Print Method', defaultPrintMethod, [
                  'pdf',
                  'thermal',
                ]),
                _buildTextInputTile(context, 'Print Header', printHeader),
                _buildTextInputTile(context, 'Print Footer', printFooter),
                _buildSwitchTile('Include Logo', printLogo),
                const Divider(),
                _buildTextInputTile(context, 'Business Name', businessName),
                _buildImagePickerTile(context, 'Business Logo', businessLogo),
                _buildTextInputTile(
                  context,
                  'NTN Number (if available)',
                  businessNtn,
                ),
                _buildTextInputTile(
                  context,
                  'Business Address',
                  businessAddress,
                ),
                _buildTextInputTile(context, 'Business Phone', businessPhone),
                _buildSliderTile('Tax Rate (%)', taxRate, 0.0, 25.0),
                _buildDropdownTile('Currency', currency, [
                  'PKR',
                  'USD',
                  'EUR',
                  'GBP',
                  'INR',
                ]),
              ],
            ),
          ),

          // Data Management
          _buildSectionHeader('Data Management'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _buildNavigationTile(
                  'Analytics Dashboard',
                  'View order statistics and trends',
                  Icons.analytics,
                  () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const AnalyticsDashboardScreen(),
                    ),
                  ),
                ),
                // Export/Import Data tile removed
              ],
            ),
          ),

          // Account Settings
          _buildSectionHeader('Account'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _buildAccountTile(ref),
                _buildNavigationTile(
                  'Sign Out',
                  'Sign out of your account',
                  Icons.logout,
                  () => _signOut(context, ref),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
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
  }

  Widget _buildThemeModeTile(ValueNotifier<String> themeMode, WidgetRef ref) {
    return ListTile(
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
        onChanged: (value) {
          if (value != null) {
            themeMode.value = value;
            SettingsService.setThemeMode(value);
            ref.read(themeModeProvider.notifier).state = value;
          }
        },
        items: const [
          DropdownMenuItem(value: 'light', child: Text('Light')),
          DropdownMenuItem(value: 'dark', child: Text('Dark')),
          DropdownMenuItem(value: 'system', child: Text('System')),
        ],
      ),
    );
  }

  Widget _buildSortFieldTile(ValueNotifier<String> sortField) {
    return ListTile(
      leading: const Icon(Icons.sort),
      title: const Text('Default Sort Field'),
      subtitle: Text(sortField.value),
      trailing: DropdownButton<String>(
        value: sortField.value,
        onChanged: (value) {
          if (value != null) {
            sortField.value = value;
            SettingsService.setDefaultSortField(value);
          }
        },
        items: const [
          DropdownMenuItem(value: 'created_at', child: Text('Created Date')),
          DropdownMenuItem(
            value: 'delivery_date',
            child: Text('Delivery Date'),
          ),
          DropdownMenuItem(
            value: 'customer_name',
            child: Text('Customer Name'),
          ),
          DropdownMenuItem(value: 'order_number', child: Text('Order Number')),
        ],
      ),
    );
  }

  Widget _buildSortOrderTile(ValueNotifier<String> sortOrder) {
    return ListTile(
      leading: const Icon(Icons.arrow_upward),
      title: const Text('Default Sort Order'),
      subtitle: Text(sortOrder.value),
      trailing: DropdownButton<String>(
        value: sortOrder.value,
        onChanged: (value) {
          if (value != null) {
            sortOrder.value = value;
            SettingsService.setDefaultSortOrder(value);
          }
        },
        items: const [
          DropdownMenuItem(value: 'asc', child: Text('Ascending')),
          DropdownMenuItem(value: 'desc', child: Text('Descending')),
        ],
      ),
    );
  }

  Widget _buildSliderTile(
    String title,
    ValueNotifier<dynamic> value,
    double min,
    double max,
  ) {
    return ListTile(
      leading: const Icon(Icons.tune),
      title: Text(title),
      subtitle: Slider(
        value: value.value.toDouble(),
        min: min,
        max: max,
        divisions: (max - min).round(),
        onChanged: (newValue) {
          value.value = newValue.round();
          _updateSetting(title, newValue.round());
        },
      ),
      trailing: Text(value.value.toString()),
    );
  }

  Widget _buildSwitchTile(String title, ValueNotifier<bool> value) {
    return SwitchListTile(
      title: Text(title),
      value: value.value,
      onChanged: (newValue) {
        value.value = newValue;
        _updateSetting(title, newValue);
      },
    );
  }

  Widget _buildDropdownTile(
    String title,
    ValueNotifier<String> value,
    List<String> options,
  ) {
    return ListTile(
      title: Text(title),
      subtitle: Text(value.value),
      trailing: DropdownButton<String>(
        value: value.value,
        onChanged: (newValue) {
          if (newValue != null) {
            value.value = newValue;
            _updateSetting(title, newValue);
          }
        },
        items: options
            .map(
              (option) => DropdownMenuItem(value: option, child: Text(option)),
            )
            .toList(),
      ),
    );
  }

  Widget _buildTextInputTile(
    BuildContext context,
    String title,
    ValueNotifier<String> value,
  ) {
    return ListTile(
      title: Text(title),
      subtitle: Text(value.value),
      trailing: const Icon(Icons.edit),
      onTap: () {
        _showTextInputDialog(context, title, value);
      },
    );
  }

  Widget _buildImagePickerTile(
    BuildContext context,
    String title,
    ValueNotifier<String> value,
  ) {
    return ListTile(
      title: Text(title),
      subtitle: Text(
        value.value.isEmpty ? 'No logo selected' : 'Logo selected',
      ),
      leading: value.value.isNotEmpty
          ? Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.file(
                  File(value.value),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return const Icon(Icons.image_not_supported);
                  },
                ),
              ),
            )
          : const Icon(Icons.image),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value.value.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: () {
                value.value = '';
                SettingsService.setBusinessLogo('');
              },
            ),
          const Icon(Icons.photo_library),
        ],
      ),
      onTap: () {
        _showImagePickerDialog(context, title, value);
      },
    );
  }

  Widget _buildNavigationTile(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget _buildActionTile(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget _buildSyncStatusTile(
    String syncStatus,
    DateTime? lastSyncTime,
    bool connectivityStatus,
  ) {
    return ListTile(
      leading: Icon(
        connectivityStatus ? Icons.wifi : Icons.wifi_off,
        color: connectivityStatus ? Colors.green : Colors.red,
      ),
      title: const Text('Sync Status'),
      subtitle: Text(
        connectivityStatus
            ? 'Last sync: ${lastSyncTime != null ? _formatDateTime(lastSyncTime) : 'Never'}'
            : 'No internet connection',
      ),
      trailing: Chip(
        label: Text(syncStatus),
        backgroundColor: _getSyncStatusColor(syncStatus),
      ),
    );
  }

  Widget _buildAccountTile(WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.person)),
      title: Text(user?.email ?? 'Not signed in'),
      subtitle: const Text('Account information'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        // TODO: Navigate to profile screen
      },
    );
  }

  Color _getSyncStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'synced':
        return Colors.green;
      case 'syncing':
        return Colors.orange;
      case 'failed':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _formatDateTime(DateTime dateTime) {
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${localTime.day}/${localTime.month}/${localTime.year} ${localTime.hour}:${localTime.minute.toString().padLeft(2, '0')}';
  }

  void _updateSetting(String title, dynamic value) {
    switch (title) {
      case 'Items per page':
        SettingsService.setItemsPerPage(value);
        break;
      case 'Measurement Units':
        SettingsService.setMeasurementUnits(value);
        break;
      case 'Auto Sync':
        SettingsService.setAutoSyncEnabled(value);
        break;
      case 'Sync Interval (minutes)':
        SettingsService.setSyncIntervalMinutes(value);
        break;
      case 'Sync on Startup':
        SettingsService.setSyncOnStartup(value);
        break;
      case 'Tax Rate (%)':
        SettingsService.setTaxRate(value);
        break;
      case 'Currency':
        SettingsService.setCurrency(value);
        break;
      case 'Date Format':
        SettingsService.setDateFormat(value);
        break;
      case 'Time Format':
        SettingsService.setTimeFormat(value);
        break;
      case 'Default Print Method':
        SettingsService.setDefaultPrintMethod(value);
        break;
      case 'Include Logo':
        SettingsService.setPrintLogo(value);
        break;
    }
  }

  void _showTextInputDialog(
    BuildContext context,
    String title,
    ValueNotifier<String> value,
  ) {
    final controller = TextEditingController(text: value.value);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit $title'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: title,
            border: const OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final newValue = controller.text.trim();
              if (newValue.isNotEmpty) {
                value.value = newValue;
                _updateTextSetting(title, newValue);
                Navigator.of(context).pop();
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _updateTextSetting(String title, String value) {
    switch (title) {
      case 'Business Name':
        SettingsService.setBusinessName(value);
        break;
      case 'NTN Number (if available)':
        SettingsService.setBusinessNtn(value);
        break;
      case 'Business Address':
        SettingsService.setBusinessAddress(value);
        break;
      case 'Business Phone':
        SettingsService.setBusinessPhone(value);
        break;
      case 'Print Header':
        SettingsService.setPrintHeader(value);
        break;
      case 'Print Footer':
        SettingsService.setPrintFooter(value);
        break;
    }
  }

  void _showImagePickerDialog(
    BuildContext context,
    String title,
    ValueNotifier<String> value,
  ) async {
    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      // Pick image file (allow SVG too)
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'svg', 'heif', 'heic'],
        allowMultiple: false,
      );

      // Close loading dialog
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        final filePath = file.path;

        if (filePath != null) {
          // Copy file to app documents directory for persistence
          final directory = await getApplicationDocumentsDirectory();
          final ext = (file.extension ?? '').toLowerCase();
          final fileName =
              'business_logo_${DateTime.now().millisecondsSinceEpoch}.${ext.isEmpty ? 'png' : ext}';
          final logoFile = File('${directory.path}/$fileName');

          // Copy the selected file to our app directory
          await File(filePath).copy(logoFile.path);

          // Update the value with the new file path
          value.value = logoFile.path;
          await SettingsService.setBusinessLogo(logoFile.path);

          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Logo uploaded successfully'),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
      }
    } catch (e) {
      // Close loading dialog if still open
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error uploading logo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _handleMenuAction(BuildContext context, WidgetRef ref, String action) {
    switch (action) {
      case 'export_settings':
        _exportSettings(context);
        break;
      case 'import_settings':
        _importSettings(context);
        break;
      // Data import/export moved to app drawer screen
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
    if (settings.containsKey('timeBasedTheme')) {
      await SettingsService.setTimeBasedTheme(settings['timeBasedTheme']);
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

  // Note: data import/export actions have been moved to the dedicated
  // Import/Export screen accessible from the main app drawer.
  Future<void> _uploadPendingAttachments(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Uploading pending attachments...'),
            ],
          ),
        ),
      );

      final imageAttachmentService = ref.read(imageAttachmentServiceProvider);
      final ordersDao = ref.read(ordersDaoProvider);

      final orders = await ordersDao.getAllOrders();
      int uploadedCount = 0;
      for (final order in orders) {
        final attachments = await ordersDao.getAttachmentsForOrder(order.id);
        final pending = attachments.where((a) => !a.uploaded).toList();
        if (pending.isNotEmpty) {
          await imageAttachmentService.uploadPendingAttachments(order.id);
          uploadedCount += pending.length;
        }
      }

      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Uploaded $uploadedCount pending attachments'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _checkPendingAttachments(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      final ordersDao = ref.read(ordersDaoProvider);
      final orders = await ordersDao.getAllOrders();

      int total = 0;
      int pendingCount = 0;
      final details = <String>[];
      for (final order in orders) {
        final attachments = await ordersDao.getAttachmentsForOrder(order.id);
        total += attachments.length;
        final pending = attachments.where((a) => !a.uploaded).toList();
        pendingCount += pending.length;
        if (pending.isNotEmpty) {
          details.add('Order ${order.orderNumber}: ${pending.length} pending');
          for (final a in pending) {
            details.add('  - ${a.fileName} (${a.syncStatus})');
          }
        }
      }

      if (context.mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Pending Attachments Report'),
            content: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Total Attachments: $total'),
                  Text('Pending Attachments: $pendingCount'),
                  const SizedBox(height: 16),
                  if (details.isNotEmpty) ...[
                    const Text(
                      'Details:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ...details.map((d) => Text(d)),
                  ] else
                    const Text('No pending attachments found'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error checking attachments: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(authServiceProvider).signOut();
      if (context.mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const LoginScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error signing out: $e')));
      }
    }
  }
}
