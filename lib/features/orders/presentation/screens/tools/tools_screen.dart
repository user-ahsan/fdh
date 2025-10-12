import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:io';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path_pkg;

import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/services/media/file_picker_service.dart';
import '../../../../../shared/services/printing/image_header_analyzer.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../../shared/providers/providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// Import/Export moved to app drawer
// Garment type management hidden (available for future use)
// ignore: unused_import
import '../garments/garment_type_management_screen.dart';

class ToolsScreen extends StatefulHookConsumerWidget {
  const ToolsScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends ConsumerState<ToolsScreen> {
  StreamSubscription<SettingsChangeEvent>? _settingsSubscription;

  @override
  void initState() {
    super.initState();
    // Listen for settings changes to refresh UI
    _settingsSubscription = SettingsService.settingsChanges
        .where(
          (event) =>
              event.key == 'business_logo' || event.key == 'pdf_header_path',
        )
        .listen((_) {
          if (mounted) {
            setState(() {
              // Trigger rebuild to show new images
            });
          }
        });
  }

  @override
  void dispose() {
    _settingsSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tools')),
      body: ListView(
        children: [
          _section('Data Management'),
          // Export/Import Data moved to drawer
          // Export/Import Settings removed per request
          // Garment Types & Measurements hidden (available for future use)
          _nav(
            context,
            'Delete ALL Data (Local + Cloud)',
            'Deletes all orders, garments, attachments, and garment types (incl. defaults) locally and in Supabase',
            Icons.delete_forever,
            () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Delete ALL data?'),
                  content: const Text(
                    'This will permanently delete all orders, garments, and attachments locally and in the cloud. This cannot be undone.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.delete),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(true),
                      label: const Text('Delete'),
                    ),
                  ],
                ),
              );
              if (confirmed != true) return;

              try {
                // Delete remote attachments (best-effort)
                await ref
                    .read(imageAttachmentServiceProvider)
                    .deleteAllRemoteAttachments();

                // Delete cloud orders (owner scoped)
                final sp = ref.read(supabaseClientProvider);
                final session = sp.auth.currentSession;
                if (session != null) {
                  try {
                    // Delete cloud garment types (owner)
                    await sp
                        .from('garment_types')
                        .delete()
                        .eq('owner', session.user.id);
                    // Attempt clearing built-ins if owned null (best effort; RLS may block)
                    try {
                      await sp
                          .from('garment_types')
                          .delete()
                          .isFilter('owner', null)
                          .eq('is_built_in', true);
                    } catch (_) {}
                    await sp
                        .from('orders')
                        .delete()
                        .eq('owner', session.user.id);
                  } on PostgrestException catch (e) {
                    if (e.code == '42501') {
                      // Fallback to soft-delete when hard delete is forbidden by RLS
                      await sp
                          .from('orders')
                          .update({'deleted': true})
                          .eq('owner', session.user.id);
                    } else {
                      rethrow;
                    }
                  }
                }

                // Delete local DB data
                await ref.read(ordersDaoProvider).deleteAllOrdersAndRelated();
                // Clear local garment type caches and disable built-ins
                await SettingsService.setCachedRemoteGarmentTypes([]);
                await SettingsService.setCustomGarmentTypes([]);
                await SettingsService.setBuiltInsEnabled(false);

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'All data deleted (orders, attachments, garment types)',
                      ),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Delete failed: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
          ),
          const Divider(),
          _section('Business Profile'),
          _businessProfileSection(context),
          const Divider(),
          _section('Diagnostics'),
          _nav(
            context,
            'Force Pull Files from Cloud',
            'Manually pull business logo and header from cloud storage',
            Icons.cloud_download,
            () async {
              try {
                await SettingsService.pullFilesFromRemote();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Files pulled from cloud'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Failed to pull files: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
          ),
          _nav(
            context,
            'Retry Failed Downloads',
            'Retry downloading files that previously failed',
            Icons.refresh,
            () async {
              try {
                await SettingsService.retryFailedFileDownloads();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Retry completed'),
                      backgroundColor: Colors.blue,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Retry failed: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _section(String title) => Padding(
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

  Widget _nav(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );

  Widget _businessProfileSection(BuildContext context) {
    final nameController = TextEditingController(
      text: SettingsService.businessName,
    );
    final logoPath = ValueNotifier<String>(SettingsService.businessLogo);
    final jobSheetLogoEnabled = ValueNotifier<bool>(
      SettingsService.jobSheetLogo,
    );
    final headerPath = ValueNotifier<String>(SettingsService.pdfHeaderPath);
    final startCounterController = TextEditingController(
      text: SettingsService.getOrderStartCounterForYear(
        DateTime.now().year,
      ).toString(),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: 'Business Name',
              prefixIcon: Icon(Icons.store),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(
            valueListenable: logoPath,
            builder: (context, path, _) {
              return Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: path.isEmpty
                        ? const Icon(Icons.image, color: Colors.grey)
                        : path.startsWith('http')
                        ? _buildCloudImage(
                            path,
                          ) // Show loading/placeholder for cloud URLs
                        : Image.file(
                            File(path),
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.broken_image),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          path.isEmpty
                              ? 'No logo selected'
                              : path.split('/').last,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.grey),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            ElevatedButton.icon(
                              icon: const Icon(Icons.upload_file),
                              label: const Text('Upload Logo'),
                              onPressed: () async {
                                try {
                                  final res = await FilePickerService.pickFiles(
                                    type: FileType.custom,
                                    allowedExtensions: [
                                      'png',
                                      'jpg',
                                      'jpeg',
                                      'svg',
                                      'heif',
                                      'heic',
                                    ],
                                  );
                                  final file = res?.files.first;
                                  if (file != null && file.path != null) {
                                    // Copy logo to persistent storage like headers
                                    final appDir =
                                        await getApplicationDocumentsDirectory();
                                    final ext = (file.extension ?? '')
                                        .toLowerCase();
                                    final fileName =
                                        'business_logo_${DateTime.now().millisecondsSinceEpoch}.${ext.isEmpty ? 'png' : ext}';
                                    final targetFile = File(
                                      path_pkg.join(appDir.path, fileName),
                                    );

                                    print(
                                      '[ToolsScreen] Copying logo to persistent storage: ${targetFile.path}',
                                    );
                                    await File(
                                      file.path!,
                                    ).copy(targetFile.path);

                                    logoPath.value = targetFile.path;
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Error selecting logo: $e',
                                        ),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                }
                              },
                            ),
                            const SizedBox(width: 8),
                            if (path.isNotEmpty)
                              OutlinedButton.icon(
                                icon: const Icon(Icons.delete_outline),
                                label: const Text('Remove'),
                                onPressed: () {
                                  logoPath.value = '';
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<bool>(
            valueListenable: jobSheetLogoEnabled,
            builder: (context, enabled, _) {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show logo on job sheets'),
                value: enabled,
                onChanged: (v) => jobSheetLogoEnabled.value = v,
              );
            },
          ),
          const SizedBox(height: 16),
          const Text(
            'PDF Header',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<String>(
            valueListenable: headerPath,
            builder: (context, path, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (path.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        border: Border.all(color: Colors.green.shade200),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: Colors.green.shade600,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              path.split('/').last,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        icon: const Icon(Icons.picture_as_pdf),
                        label: Text(
                          path.isEmpty ? 'Upload Header' : 'Replace Header',
                        ),
                        onPressed: () async {
                          try {
                            print(
                              '[ToolsScreen] Opening file picker for header',
                            );

                            final result = await FilePicker.platform.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['png', 'jpg', 'jpeg', 'svg'],
                              allowMultiple: false,
                            );

                            if (result != null && result.files.isNotEmpty) {
                              final file = result.files.first;
                              if (file.path != null) {
                                print(
                                  '[ToolsScreen] File selected: ${file.path}',
                                );

                                final appDir =
                                    await getApplicationDocumentsDirectory();
                                final filePath = file.path!;
                                final ext = filePath.substring(
                                  filePath.lastIndexOf('.'),
                                );
                                final fileName =
                                    'header_${DateTime.now().millisecondsSinceEpoch}$ext';
                                final targetFile = File(
                                  path_pkg.join(appDir.path, fileName),
                                );

                                print(
                                  '[ToolsScreen] Copying to persistent storage: ${targetFile.path}',
                                );
                                await File(file.path!).copy(targetFile.path);

                                print(
                                  '[ToolsScreen] Saving to settings (offline-first)',
                                );
                                await SettingsService.setPdfHeaderPath(
                                  targetFile.path,
                                );
                                headerPath.value = targetFile.path;

                                // Analyze image and show recommendations
                                if (context.mounted) {
                                  showDialog(
                                    context: context,
                                    barrierDismissible: false,
                                    builder: (context) => const AlertDialog(
                                      content: Row(
                                        children: [
                                          CircularProgressIndicator(),
                                          SizedBox(width: 16),
                                          Text('Analyzing image...'),
                                        ],
                                      ),
                                    ),
                                  );
                                }

                                final analysis =
                                    await ImageHeaderAnalyzer.analyzeImage(
                                      targetFile.path,
                                    );

                                if (context.mounted) {
                                  Navigator.of(context).pop();

                                  if (analysis != null) {
                                    _showImageAnalysisDialog(context, analysis);
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Header saved successfully!',
                                        ),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                  }
                                }
                              }
                            }
                          } catch (e) {
                            print('[ToolsScreen] Error selecting header: $e');

                            if (context.mounted) {
                              Navigator.of(
                                context,
                                rootNavigator: true,
                              ).popUntil((route) => route.isFirst);

                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Error selecting header: $e'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      if (path.isNotEmpty)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Remove'),
                          onPressed: () {
                            headerPath.value = '';
                          },
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: startCounterController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Order start number (this year)',
              prefixIcon: Icon(Icons.numbers),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.save),
              label: const Text('Save'),
              onPressed: () async {
                print('[ToolsScreen] Saving business profile (offline-first)');

                await SettingsService.setBusinessName(
                  nameController.text.trim(),
                );
                await SettingsService.setBusinessLogo(logoPath.value);
                await SettingsService.setJobSheetLogo(
                  jobSheetLogoEnabled.value,
                );
                await SettingsService.setPdfHeaderPath(headerPath.value);

                final parsed = int.tryParse(startCounterController.text.trim());
                if (parsed != null && parsed > 0) {
                  await SettingsService.setOrderStartCounterForYear(
                    DateTime.now().year,
                    parsed,
                  );
                }

                print('[ToolsScreen] Business profile saved locally');

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Saved locally'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }

                final isConnected = await _checkConnectivity();
                if (isConnected) {
                  print(
                    '[ToolsScreen] Network available, starting background sync',
                  );

                  // Sync settings first to ensure remote has latest data
                  await SettingsService.syncToRemote();

                  _syncToCloudInBackground(logoPath, headerPath, context);
                } else {
                  print('[ToolsScreen] Offline mode, sync will happen later');
                  // Still sync settings to ensure local changes are saved
                  await SettingsService.syncToRemote();
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> _checkConnectivity() async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return false;

    try {
      await Supabase.instance.client
          .from('orders')
          .select('id')
          .limit(1)
          .timeout(const Duration(seconds: 3));
      return true;
    } catch (_) {
      return false;
    }
  }

  void _syncToCloudInBackground(
    ValueNotifier<String> logoPath,
    ValueNotifier<String> headerPath,
    BuildContext context,
  ) async {
    bool logoSuccess = true;
    bool headerSuccess = true;

    try {
      if (logoPath.value.isNotEmpty && !logoPath.value.startsWith('http')) {
        print('[ToolsScreen] Uploading logo to cloud in background');
        final String? cloudUrl =
            await SettingsService.uploadBusinessLogoToCloud(
              logoPath.value,
            ).timeout(const Duration(seconds: 30));
        logoSuccess = cloudUrl != null;
        print(
          '[ToolsScreen] Logo upload result: ${logoSuccess ? "success" : "failed"}',
        );

        // If upload successful, update the logo path with the cloud URL
        if (logoSuccess) {
          print('[ToolsScreen] Updating logo path with cloud URL: $cloudUrl');
          await SettingsService.setBusinessLogo(cloudUrl);

          // Update the ValueNotifier so the UI reflects the change immediately
          logoPath.value = cloudUrl;
        }
      }

      if (headerPath.value.isNotEmpty && !headerPath.value.startsWith('http')) {
        print('[ToolsScreen] Uploading header to cloud in background');
        final String? cloudUrl = await SettingsService.uploadHeaderToCloud(
          headerPath.value,
        ).timeout(const Duration(seconds: 30));
        headerSuccess = cloudUrl != null;
        print(
          '[ToolsScreen] Header upload result: ${headerSuccess ? "success" : "failed"}',
        );

        // If upload successful, update the header path with the cloud URL
        if (headerSuccess) {
          print('[ToolsScreen] Updating header path with cloud URL: $cloudUrl');
          await SettingsService.setPdfHeaderPath(cloudUrl);

          // Update the ValueNotifier so the UI reflects the change immediately
          headerPath.value = cloudUrl;
        }
      }

      // Ensure settings are synced to remote after file uploads
      print('[ToolsScreen] Ensuring settings are synced to remote');
      await SettingsService.syncToRemote().timeout(const Duration(seconds: 10));
    } catch (e) {
      print('[ToolsScreen] Sync error: $e');
      logoSuccess = false;
      headerSuccess = false;
    }

    if (context.mounted) {
      if (logoSuccess && headerSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Synced to cloud successfully'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      } else {
        String errorMessage = 'Cloud sync incomplete';
        if (!logoSuccess && !headerSuccess) {
          errorMessage = 'Failed to sync logo and header to cloud';
        } else if (!logoSuccess) {
          errorMessage = 'Failed to sync logo to cloud';
        } else if (!headerSuccess) {
          errorMessage = 'Failed to sync header to cloud';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$errorMessage. Check storage bucket configuration.'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Help',
              onPressed: () => _showStorageSetupHelp(context),
            ),
          ),
        );
      }
    }
  }

  void _showStorageSetupHelp(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Storage Setup Required'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(SettingsService.getStorageSetupInstructions())],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  // Build image widget for cloud URLs (shows loading state)
  Widget _buildCloudImage(String cloudUrl) {
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
        color: Colors.grey.shade100,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cloud_download, size: 20, color: Colors.grey.shade600),
          const SizedBox(height: 2),
          Text(
            'Syncing...',
            style: TextStyle(fontSize: 8, color: Colors.grey.shade600),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _showImageAnalysisDialog(
    BuildContext context,
    ImageAnalysisResult analysis,
  ) {
    final qualityColor = analysis.quality == ImageQuality.excellent
        ? Colors.green
        : analysis.quality == ImageQuality.good
        ? Colors.blue
        : analysis.quality == ImageQuality.acceptable
        ? Colors.orange
        : Colors.red;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(
              analysis.quality == ImageQuality.excellent ||
                      analysis.quality == ImageQuality.good
                  ? Icons.check_circle
                  : Icons.warning,
              color: qualityColor,
            ),
            const SizedBox(width: 8),
            const Text('Header Image Analysis'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: qualityColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: qualityColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quality: ${analysis.qualityDescription}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: qualityColor,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(analysis.summaryText),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Analysis:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              ...analysis.recommendations.map(
                (rec) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    rec,
                    style: TextStyle(
                      fontSize: 13,
                      color: rec.startsWith('❌')
                          ? Colors.red
                          : rec.startsWith('⚠️')
                          ? Colors.orange
                          : rec.startsWith('✅')
                          ? Colors.green
                          : null,
                    ),
                  ),
                ),
              ),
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
}
