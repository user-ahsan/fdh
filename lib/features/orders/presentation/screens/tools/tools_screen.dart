import 'package:flutter/material.dart';
import 'dart:io';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/services/media/file_picker_service.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../../shared/providers/providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// Import/Export moved to app drawer
// Garment type management hidden (available for future use)
// ignore: unused_import
import '../garments/garment_type_management_screen.dart';

class ToolsScreen extends HookConsumerWidget {
  const ToolsScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          // Diagnostics removed per request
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
    final printLogoEnabled = ValueNotifier<bool>(SettingsService.printLogo);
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
                                  if (file?.path != null) {
                                    logoPath.value = file!.path!;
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
            valueListenable: printLogoEnabled,
            builder: (context, enabled, _) {
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show logo on receipts'),
                value: enabled,
                onChanged: (v) => printLogoEnabled.value = v,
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
                          path.isEmpty ? 'Upload PDF Header' : 'Replace Header',
                        ),
                        onPressed: () async {
                          try {
                            final result = await FilePicker.platform.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['pdf'],
                              allowMultiple: false,
                            );
                            if (result != null && result.files.isNotEmpty) {
                              final file = result.files.first;
                              if (file.path != null) {
                                final appDir = Directory.systemTemp;
                                final fileName =
                                    'header_${DateTime.now().millisecondsSinceEpoch}.pdf';
                                final targetFile = File(
                                  '${appDir.path}/$fileName',
                                );
                                await File(file.path!).copy(targetFile.path);
                                headerPath.value = targetFile.path;
                              }
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Error selecting PDF: $e'),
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
                final isConnected = await _checkConnectivity();

                await SettingsService.setBusinessName(
                  nameController.text.trim(),
                );
                await SettingsService.setBusinessLogo(logoPath.value);
                await SettingsService.setPrintLogo(printLogoEnabled.value);
                await SettingsService.setPdfHeaderPath(headerPath.value);

                final parsed = int.tryParse(startCounterController.text.trim());
                if (parsed != null && parsed > 0) {
                  await SettingsService.setOrderStartCounterForYear(
                    DateTime.now().year,
                    parsed,
                  );
                }

                if (isConnected) {
                  bool logoSuccess = true;
                  bool headerSuccess = true;

                  if (logoPath.value.isNotEmpty &&
                      !logoPath.value.startsWith('http')) {
                    final cloudUrl =
                        await SettingsService.uploadBusinessLogoToCloud(
                          logoPath.value,
                        );
                    logoSuccess = cloudUrl != null;
                  }

                  if (headerPath.value.isNotEmpty &&
                      !headerPath.value.startsWith('http')) {
                    final cloudUrl =
                        await SettingsService.uploadPdfHeaderToCloud(
                          headerPath.value,
                        );
                    headerSuccess = cloudUrl != null;
                  }

                  if (context.mounted) {
                    if (logoSuccess && headerSuccess) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Business profile saved and synced to cloud',
                          ),
                          backgroundColor: Colors.green,
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Saved locally, some files failed to sync',
                          ),
                          backgroundColor: Colors.orange,
                        ),
                      );
                    }
                  }
                } else {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Saved locally. Will sync when connected.',
                        ),
                        backgroundColor: Colors.orange,
                      ),
                    );
                  }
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
}
