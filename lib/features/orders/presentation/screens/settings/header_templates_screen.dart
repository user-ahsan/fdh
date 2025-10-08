import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import '../../../../../shared/services/core/settings_service.dart';

class HeaderTemplatesScreen extends StatefulWidget {
  const HeaderTemplatesScreen({super.key});

  @override
  State<HeaderTemplatesScreen> createState() => _HeaderTemplatesScreenState();
}

class _HeaderTemplatesScreenState extends State<HeaderTemplatesScreen> {
  String? _currentHeaderPath;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentHeader();
  }

  void _loadCurrentHeader() {
    setState(() {
      _currentHeaderPath = SettingsService.pdfHeaderPath;
    });
  }

  Future<void> _uploadPdfHeader() async {
    try {
      setState(() {
        _isLoading = true;
      });

      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: false,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.path != null) {
          // Copy the file to app documents directory
          final appDir = Directory.systemTemp;
          final fileName =
              'header_${DateTime.now().millisecondsSinceEpoch}.pdf';
          final targetFile = File('${appDir.path}/$fileName');

          await File(file.path!).copy(targetFile.path);

          // Upload to cloud storage
          final cloudUrl = await SettingsService.uploadPdfHeaderToCloud(
            targetFile.path,
          );

          if (cloudUrl != null) {
            // Save the cloud URL to settings
            await SettingsService.setPdfHeaderPath(cloudUrl);

            setState(() {
              _currentHeaderPath = cloudUrl;
            });

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('PDF header uploaded and synced successfully'),
                  backgroundColor: Colors.green,
                ),
              );
            }
          } else {
            // Fallback to local storage if cloud upload fails
            await SettingsService.setPdfHeaderPath(targetFile.path);

            setState(() {
              _currentHeaderPath = targetFile.path;
            });

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'PDF header uploaded locally (cloud sync failed)',
                  ),
                  backgroundColor: Colors.orange,
                ),
              );
            }
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error uploading PDF: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _removePdfHeader() async {
    try {
      // Remove the file if it exists
      if (_currentHeaderPath != null && _currentHeaderPath!.isNotEmpty) {
        final file = File(_currentHeaderPath!);
        if (await file.exists()) {
          await file.delete();
        }
      }

      // Clear the setting
      await SettingsService.setPdfHeaderPath('');

      setState(() {
        _currentHeaderPath = '';
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PDF header removed successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error removing PDF: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF Header'),
        actions: [
          if (_currentHeaderPath != null && _currentHeaderPath!.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: _removePdfHeader,
              tooltip: 'Remove Header',
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PDF Header Upload',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Upload a PDF file to use as a custom header for your receipts and invoices.',
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    if (_currentHeaderPath != null &&
                        _currentHeaderPath!.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Header PDF Uploaded',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Text(
                                    _currentHeaderPath!.split('/').last,
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    ElevatedButton.icon(
                      onPressed: _isLoading ? null : _uploadPdfHeader,
                      icon: _isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_file),
                      label: Text(
                        _isLoading ? 'Uploading...' : 'Upload PDF Header',
                      ),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Instructions',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '• Upload a PDF file that will be used as the header for all printed receipts\n'
                      '• The PDF should contain your business logo, name, and contact information\n'
                      '• Recommended size: A4 width (210mm) with appropriate height\n'
                      '• The header will be automatically scaled to fit the receipt width',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
