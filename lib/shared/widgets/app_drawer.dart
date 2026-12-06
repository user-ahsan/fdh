import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../features/analytics/presentation/screens/analytics_dashboard_screen.dart';
import '../../shared/constants/app_theme.dart';
import '../../features/orders/presentation/screens/settings/profile_screen.dart';
import '../../features/orders/presentation/screens/settings/settings_screen.dart';
import '../../features/orders/presentation/screens/tools/tools_screen.dart';
import '../../shared/providers/providers.dart';
import '../services/core/connectivity_service.dart';
import '../services/core/settings_service.dart';
import 'app_logo_widget.dart';
import 'corruption_alert_widget.dart';

// Removed ExportImportScreen navigation per request
// No imports of screens that would create circular dependencies

class AppDrawer extends HookConsumerWidget {
  const AppDrawer({
    super.key,
    this.onSelectActiveTab,
    this.onSelectCompletedTab,
    this.onGoToActiveOrders,
    this.onGoToCompletedOrders,
    this.onSyncNow,
    this.onNewOrder,
  });
  final VoidCallback? onSelectActiveTab;
  final VoidCallback? onSelectCompletedTab;
  final VoidCallback? onGoToActiveOrders;
  final VoidCallback? onGoToCompletedOrders;
  final Future<void> Function()? onSyncNow;
  final VoidCallback? onNewOrder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final connectivityAsync = ref.watch(connectivityStatusProvider);
    final connectivity = connectivityAsync.valueOrNull ?? true;
    final dbStatusAsync = ref.watch(databaseSyncStatusProvider);
    final lastSyncTime = ref.watch(lastSyncTimeProvider);
    final isCloudReachable =
        connectivity &&
        dbStatusAsync.maybeWhen(
          data: (s) => s == 'connected' || s == 'synced' || s == 'pending',
          orElse: () => false,
        );
    final businessName = SettingsService.businessName;
    final logoPath = SettingsService.businessLogo;

    // Listen to connectivity changes and auto-update UI when connection is restored
    useEffect(() {
      final subscription = ConnectivityService.connectionStream.listen((
        isConnected,
      ) {
        if (isConnected) {
          // Trigger provider refresh to update UI when connection is restored
          ref.invalidate(databaseSyncStatusProvider);
          ref.invalidate(connectivityStatusProvider);
          ref.invalidate(lastSyncTimeProvider);
        }
      });
      return subscription.cancel;
    }, []);

    return Drawer(
      child: Column(
        children: [
          DrawerHeader(
            decoration: const BoxDecoration(color: Colors.blue),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (logoPath.isNotEmpty) AppLogoSmall(logoPath: logoPath),
                  if (logoPath.isNotEmpty) const SizedBox(height: 4),
                  Flexible(
                    child: Text(
                      (businessName.isNotEmpty
                          ? businessName
                          : 'Order Management'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Flexible(
                    child: Text(
                      user?.email ?? 'Guest',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        isCloudReachable ? Icons.cloud_done : Icons.cloud_off,
                        size: 14,
                        color: isCloudReachable
                            ? Colors.greenAccent
                            : Colors.redAccent,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          isCloudReachable ? 'Online' : 'Offline',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (lastSyncTime != null)
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Last sync: ${_formatDateTime(lastSyncTime)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                const CorruptionAlertWidget(),
                // ZIP Import/Export (reuse existing utilities)
                ListTile(
                  leading: const Icon(Icons.upload_file),
                  title: const Text('Import Data (ZIP)'),
                  onTap: () async {
                    Navigator.of(context).pop();
                    await _importZip(context, ref);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.folder_zip),
                  title: const Text('Export Data (ZIP)'),
                  onTap: () async {
                    Navigator.of(context).pop();
                    await _exportZip(context, ref);
                  },
                ),
                const Divider(),

                // Data & Tools (Export/Import screen removed)
                ListTile(
                  leading: const Icon(Icons.build),
                  title: const Text('Tools'),
                  onTap: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const ToolsScreen(),
                      ),
                    );
                  },
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final status = ref.watch(syncStatusProvider);
                    final dbStatus = ref.watch(databaseSyncStatusProvider);
                    final isOnline = dbStatus.maybeWhen(
                      data: (s) =>
                          s == 'connected' || s == 'synced' || s == 'pending',
                      orElse: () => false,
                    );
                    return ListTile(
                      leading: Icon(
                        isOnline ? Icons.cloud_sync : Icons.cloud_off,
                        color: isOnline ? null : Colors.red,
                      ),
                      title: const Text('Sync Now'),
                      trailing: _syncTrailing(status),
                      onTap: () async {
                        Navigator.of(context).pop();
                        var success = false;
                        if (onSyncNow != null) {
                          try {
                            await onSyncNow!();
                            success = ref.read(syncStatusProvider) == 'synced';
                          } catch (_) {
                            success = false;
                          }
                        } else {
                          success = await _defaultSyncFlow(context, ref);
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                success
                                    ? 'Database sync completed successfully'
                                    : 'Database sync failed or skipped',
                              ),
                              backgroundColor: success
                                  ? Colors.green
                                  : Colors.red,
                            ),
                          );
                        }
                      },
                    );
                  },
                ),

                // Analytics Dashboard (below Tools, before Sync)
                ListTile(
                  leading: const Icon(Icons.analytics),
                  title: const Text('Analytics Dashboard'),
                  onTap: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const AnalyticsDashboardScreen(),
                      ),
                    );
                  },
                ),
                const Divider(),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('Settings'),
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const SettingsScreen()),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Profile'),
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const ProfileScreen()),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Sign Out'),
            onTap: () async {
              Navigator.of(context).pop();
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

  Widget _syncTrailing(String status) {
    switch (status) {
      case 'synced':
        return const Chip(
          label: Text('Synced'),
          backgroundColor: Colors.greenAccent,
        );
      case 'syncing':
        // Use a non-blocking, non-spinning indicator to avoid jank
        return const Icon(Icons.waves, color: FdhColors.warning, size: 28);
      case 'failed':
        return const Chip(
          label: Text('Failed'),
          backgroundColor: Colors.redAccent,
        );
      default:
        return const Chip(label: Text('Pending'));
    }
  }

  String _formatDateTime(DateTime dateTime) {
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${localTime.day}/${localTime.month}/${localTime.year} ${localTime.hour}:${localTime.minute.toString().padLeft(2, '0')}';
  }

  Future<bool> _defaultSyncFlow(BuildContext context, WidgetRef ref) async {
    BuildContext? dialogContext;
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          dialogContext = ctx;
          return const Center(child: CircularProgressIndicator());
        },
      );

      ref.read(syncStatusProvider.notifier).state = 'syncing';

      final result = await ref
          .read(syncServiceProvider)
          .syncPendingOrdersWithResult();

      ref.read(syncStatusProvider.notifier).state = result
          ? 'synced'
          : 'failed';
      if (result) {
        ref.read(lastSyncTimeProvider.notifier).state = DateTime.now();
      }

      // Close dialog using its own context
      if (dialogContext != null && dialogContext!.mounted) {
        Navigator.of(dialogContext!).pop();
      } else if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      return result;
    } catch (e) {
      // Close dialog using its own context
      if (dialogContext != null && dialogContext!.mounted) {
        Navigator.of(dialogContext!).pop();
      } else if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      ref.read(syncStatusProvider.notifier).state = 'failed';
      return false;
    }
  }

  Future<void> _exportZip(BuildContext context, WidgetRef ref) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final svc = ref.read(exportImportServiceProvider);
      await svc.exportAsZipWithImages();
      if (!context.mounted) return;
      if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data exported successfully (ZIP)'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Export failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _importZip(BuildContext context, WidgetRef ref) async {
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );
      final svc = ref.read(exportImportServiceProvider);
      final result = await svc.importFromFile();
      if (context.mounted) {
        Navigator.of(context).pop();
        final msg =
            'Imported: ${result.importedOrders}, Skipped: ${result.skippedOrders}, Images: ${result.importedImages}${result.hasErrors ? ' (errors: ${result.errors.length})' : ''}';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
