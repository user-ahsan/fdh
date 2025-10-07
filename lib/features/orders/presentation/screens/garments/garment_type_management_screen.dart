import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/services/core/app_initialization_service.dart';
import '../../../../../shared/services/core/detailed_logger.dart';
import '../../../../sync/data/garment_type_sync_service.dart';
import '../../../../../shared/models/garment_type.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/widgets/measurement_fields_editor.dart';

class GarmentTypeManagementScreen extends HookConsumerWidget {
  const GarmentTypeManagementScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final garmentTypes = useState<List<GarmentType>>(
      SettingsService.getAllGarmentTypes(),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Garment Types'),
        actions: [
          Consumer(
            builder: (context, ref, child) {
              return IconButton(
                icon: const Icon(Icons.cloud_sync),
                onPressed: () =>
                    _syncAllGarmentTypes(context, ref, garmentTypes),
                tooltip: 'Sync All to Database',
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _showAddGarmentTypeDialog(context, garmentTypes),
          ),
        ],
      ),
      body: ListView.builder(
        itemCount: garmentTypes.value.length,
        itemBuilder: (context, index) {
          final garmentType = garmentTypes.value[index];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: garmentType.isBuiltIn
                    ? Colors.blue
                    : Colors.green,
                child: Text(
                  garmentType.displayName[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              title: Row(
                children: [
                  Expanded(child: Text(garmentType.displayName)),
                  if (!garmentType.isBuiltIn)
                    Consumer(
                      builder: (context, ref, child) {
                        final syncStatusAsync = ref.watch(
                          garmentTypeSyncStatusProvider(garmentType.id),
                        );
                        return syncStatusAsync.when(
                          data: (status) => _buildSyncStatusIcon(status),
                          loading: () => const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          error: (_, __) => const Icon(
                            Icons.error,
                            color: Colors.red,
                            size: 16,
                          ),
                        );
                      },
                    ),
                ],
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    garmentType.measurementFields
                        .map(
                          (field) =>
                              garmentType.measurementLabels[field] ?? field,
                        )
                        .join(', '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!garmentType.isBuiltIn)
                    Consumer(
                      builder: (context, ref, child) {
                        final syncStatusAsync = ref.watch(
                          garmentTypeSyncStatusProvider(garmentType.id),
                        );
                        return syncStatusAsync.when(
                          data: (status) => Row(
                            children: [
                              Text(
                                status.displayName,
                                style: TextStyle(
                                  color: status.color,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (status == GarmentTypeSyncStatus.error) ...[
                                const SizedBox(width: 4),
                                GestureDetector(
                                  onTap: () =>
                                      _showErrorDetails(context, garmentType),
                                  child: Icon(
                                    Icons.info_outline,
                                    color: status.color,
                                    size: 14,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          loading: () => const Text(
                            'Checking sync status...',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                          error: (error, __) => Row(
                            children: [
                              const Text(
                                'Sync status error',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.red,
                                ),
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: () => _showErrorDetails(
                                  context,
                                  garmentType,
                                  error.toString(),
                                ),
                                child: const Icon(
                                  Icons.info_outline,
                                  color: Colors.red,
                                  size: 14,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!garmentType.isBuiltIn) ...[
                    Consumer(
                      builder: (context, ref, child) {
                        final syncStatusAsync = ref.watch(
                          garmentTypeSyncStatusProvider(garmentType.id),
                        );
                        return syncStatusAsync.when(
                          data: (status) => IconButton(
                            icon: Icon(_getSyncButtonIcon(status)),
                            onPressed: () => _syncGarmentType(
                              context,
                              ref,
                              garmentType,
                              garmentTypes,
                            ),
                            tooltip: _getSyncButtonTooltip(status),
                          ),
                          loading: () => const IconButton(
                            icon: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            onPressed: null,
                            tooltip: 'Checking sync status...',
                          ),
                          error: (_, __) => IconButton(
                            icon: const Icon(Icons.refresh),
                            onPressed: () => _syncGarmentType(
                              context,
                              ref,
                              garmentType,
                              garmentTypes,
                            ),
                            tooltip: 'Retry Sync',
                          ),
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _showEditGarmentTypeDialog(
                        context,
                        garmentType,
                        garmentTypes,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete),
                      onPressed: () => _showDeleteConfirmation(
                        context,
                        garmentType,
                        garmentTypes,
                      ),
                    ),
                  ] else ...[
                    IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: () => _showEditBuiltInGarmentTypeDialog(
                        context,
                        garmentType,
                        garmentTypes,
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        garmentType.isActive
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () => _toggleGarmentTypeActive(
                        context,
                        garmentType,
                        garmentTypes,
                      ),
                    ),
                  ],
                ],
              ),
              onTap: () => _showGarmentTypeDetails(context, garmentType),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSyncStatusIcon(GarmentTypeSyncStatus status) {
    return Icon(_getSyncStatusIconData(status), color: status.color, size: 16);
  }

  IconData _getSyncStatusIconData(GarmentTypeSyncStatus status) {
    switch (status) {
      case GarmentTypeSyncStatus.synced:
        return Icons.check_circle;
      case GarmentTypeSyncStatus.notSynced:
        return Icons.sync_problem;
      case GarmentTypeSyncStatus.notAuthenticated:
        return Icons.lock;
      case GarmentTypeSyncStatus.error:
        return Icons.error;
      case GarmentTypeSyncStatus.syncing:
        return Icons.sync;
    }
  }

  IconData _getSyncButtonIcon(GarmentTypeSyncStatus status) {
    switch (status) {
      case GarmentTypeSyncStatus.synced:
        return Icons.cloud_done;
      case GarmentTypeSyncStatus.notSynced:
        return Icons.cloud_sync;
      case GarmentTypeSyncStatus.notAuthenticated:
        return Icons.cloud_off;
      case GarmentTypeSyncStatus.error:
        return Icons.refresh;
      case GarmentTypeSyncStatus.syncing:
        return Icons.sync;
    }
  }

  String _getSyncButtonTooltip(GarmentTypeSyncStatus status) {
    switch (status) {
      case GarmentTypeSyncStatus.synced:
        return 'Already synced - Click to re-sync';
      case GarmentTypeSyncStatus.notSynced:
        return 'Sync to Database';
      case GarmentTypeSyncStatus.notAuthenticated:
        return 'Login required to sync';
      case GarmentTypeSyncStatus.error:
        return 'Sync failed - Click to retry';
      case GarmentTypeSyncStatus.syncing:
        return 'Syncing...';
    }
  }

  void _showErrorDetails(
    BuildContext context,
    GarmentType garmentType, [
    String? errorMessage,
  ]) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Sync Error - ${garmentType.displayName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'The following error occurred while syncing this garment type:',
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                border: Border.all(color: Colors.red.shade200),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                errorMessage ?? 'Unknown error occurred',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Possible solutions:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('• Check your internet connection'),
            const Text('• Make sure you are logged in'),
            const Text('• Try syncing again'),
            const Text('• Contact support if the problem persists'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              // Trigger retry sync
              // This will be handled by the parent widget
            },
            child: const Text('Retry Sync'),
          ),
        ],
      ),
    );
  }

  Future<void> _syncGarmentType(
    BuildContext context,
    WidgetRef ref,
    GarmentType garmentType,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) async {
    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      final syncService = ref.read(garmentTypeSyncServiceProvider);
      final result = await syncService.syncGarmentType(garmentType);

      // Close loading dialog
      Navigator.of(context).pop();

      if (result.success) {
        // Refresh the sync status
        ref.invalidate(garmentTypeSyncStatusProvider(garmentType.id));

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${garmentType.displayName} synced successfully'),
            backgroundColor: Colors.green,
            action: SnackBarAction(
              label: 'View',
              onPressed: () => _showErrorDetails(
                context,
                garmentType,
                'Successfully synced to database',
              ),
            ),
          ),
        );
      } else {
        // Show detailed error dialog
        _showErrorDetails(context, garmentType, result.displayError);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to sync ${garmentType.displayName}: ${result.errorCode ?? 'Unknown error'}',
            ),
            backgroundColor: Colors.red,
            action: SnackBarAction(
              label: 'Details',
              onPressed: () =>
                  _showErrorDetails(context, garmentType, result.displayError),
            ),
          ),
        );
      }
    } catch (e) {
      // Close loading dialog if still open
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error syncing ${garmentType.displayName}: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _syncAllGarmentTypes(
    BuildContext context,
    WidgetRef ref,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) async {
    try {
      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Syncing all garment types...'),
            ],
          ),
        ),
      );

      final syncService = ref.read(garmentTypeSyncServiceProvider);
      final results = await syncService.syncAllCustomGarmentTypes();

      // Close loading dialog
      Navigator.of(context).pop();

      // Count results
      final successCount = results.where((r) => r.success).length;
      final failureCount = results.length - successCount;
      final failedResults = results.where((r) => !r.success).toList();

      // Refresh all sync statuses
      ref.invalidate(allGarmentTypeSyncStatusesProvider);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sync completed: $successCount successful, $failureCount failed',
            ),
            backgroundColor: failureCount > 0 ? Colors.orange : Colors.green,
            duration: const Duration(seconds: 3),
            action: failureCount > 0
                ? SnackBarAction(
                    label: 'View Errors',
                    onPressed: () =>
                        _showBulkSyncErrors(context, failedResults),
                  )
                : null,
          ),
        );
      }
    } catch (e) {
      // Close loading dialog if still open
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error syncing garment types: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showBulkSyncErrors(
    BuildContext context,
    List<GarmentTypeSyncResult> failedResults,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Sync Errors (${failedResults.length} failed)'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: failedResults.length,
            itemBuilder: (context, index) {
              final result = failedResults[index];
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  title: Text(result.garmentType.displayName),
                  subtitle: Text(
                    result.errorCode ?? 'Unknown error',
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.info_outline),
                    onPressed: () => _showErrorDetails(
                      context,
                      result.garmentType,
                      result.displayError,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              // Could add retry all functionality here
            },
            child: const Text('Retry All'),
          ),
        ],
      ),
    );
  }

  void _showAddGarmentTypeDialog(
    BuildContext context,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            _GarmentTypeEditorScreen(garmentTypes: garmentTypes),
      ),
    );
  }

  void _showEditGarmentTypeDialog(
    BuildContext context,
    GarmentType garmentType,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _GarmentTypeEditorScreen(
          garmentTypes: garmentTypes,
          existingGarmentType: garmentType,
        ),
      ),
    );
  }

  void _showEditBuiltInGarmentTypeDialog(
    BuildContext context,
    GarmentType garmentType,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) {
    final measurementFields = ValueNotifier<List<String>>(
      List<String>.from(garmentType.measurementFields),
    );
    final measurementLabels = ValueNotifier<Map<String, String>>(
      Map<String, String>.from(garmentType.measurementLabels),
    );

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Edit ${garmentType.displayName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Built-in garment types can only have their measurement fields customized.',
                  style: TextStyle(fontStyle: FontStyle.italic),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Measurement Fields:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...measurementFields.value
                    .map(
                      (field) => ListTile(
                        title: Text(field),
                        subtitle: Text(measurementLabels.value[field] ?? field),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete),
                          onPressed: () {
                            setState(() {
                              final updated = List<String>.from(
                                measurementFields.value,
                              );
                              updated.remove(field);
                              measurementFields.value = updated;
                              final updatedLabels = Map<String, String>.from(
                                measurementLabels.value,
                              );
                              updatedLabels.remove(field);
                              measurementLabels.value = updatedLabels;
                            });
                          },
                        ),
                      ),
                    )
                    .toList(),
                ElevatedButton(
                  onPressed: () => _addMeasurementField(
                    context,
                    measurementFields,
                    measurementLabels,
                    setState,
                  ),
                  child: const Text('Add Measurement Field'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => _updateBuiltInGarmentType(
                context,
                garmentType,
                measurementFields.value,
                measurementLabels.value,
                garmentTypes,
              ),
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  void _showGarmentTypeDetails(BuildContext context, GarmentType garmentType) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(garmentType.displayName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Name: ${garmentType.name}'),
            Text('Type: ${garmentType.isBuiltIn ? 'Built-in' : 'Custom'}'),
            Text('Status: ${garmentType.isActive ? 'Active' : 'Inactive'}'),
            const SizedBox(height: 16),
            const Text(
              'Measurement Fields:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...garmentType.measurementFields
                .map(
                  (field) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '• ${garmentType.measurementLabels[field] ?? field}',
                    ),
                  ),
                )
                .toList(),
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

  void _addMeasurementField(
    BuildContext context,
    ValueNotifier<List<String>> measurementFields,
    ValueNotifier<Map<String, String>> measurementLabels,
    StateSetter setState,
  ) {
    final fieldController = TextEditingController();
    final labelController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Measurement Field'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: fieldController,
              decoration: const InputDecoration(
                labelText: 'Field Name (e.g., chest)',
                border: OutlineInputBorder(),
                helperText: 'Used internally (lowercase, no spaces)',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: labelController,
              decoration: const InputDecoration(
                labelText: 'Display Label (e.g., Chest (inches))',
                border: OutlineInputBorder(),
                helperText: 'Shown to users',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final field = fieldController.text
                  .trim()
                  .toLowerCase()
                  .replaceAll(' ', '_');
              final label = labelController.text.trim();
              if (field.isNotEmpty && label.isNotEmpty) {
                setState(() {
                  measurementFields.value.add(field);
                  measurementLabels.value[field] = label;
                });
                Navigator.of(context).pop();
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateBuiltInGarmentType(
    BuildContext context,
    GarmentType garmentType,
    List<String> measurementFields,
    Map<String, String> measurementLabels,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) async {
    try {
      // For built-in types, we can only update their measurement fields
      // by creating a custom override
      final customType = GarmentType.create(
        name: garmentType.name,
        displayName: garmentType.displayName,
        measurementFields: measurementFields,
        measurementLabels: measurementLabels,
        sortOrder: garmentType.sortOrder,
      );

      await SettingsService.addCustomGarmentType(customType);
      garmentTypes.value = SettingsService.getAllGarmentTypes();

      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Garment type updated successfully')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating garment type: $e')),
        );
      }
    }
  }

  Future<void> _toggleGarmentTypeActive(
    BuildContext context,
    GarmentType garmentType,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) async {
    try {
      final updatedType = garmentType.copyWith(isActive: !garmentType.isActive);

      if (garmentType.isBuiltIn) {
        // For built-in types, create a custom override
        await SettingsService.addCustomGarmentType(updatedType);
      } else {
        // For custom types, update directly
        await SettingsService.updateCustomGarmentType(
          garmentType.name,
          updatedType,
        );
      }

      garmentTypes.value = SettingsService.getAllGarmentTypes();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Garment type ${updatedType.isActive ? 'activated' : 'deactivated'}',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating garment type: $e')),
        );
      }
    }
  }

  void _showDeleteConfirmation(
    BuildContext context,
    GarmentType garmentType,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Garment Type'),
        content: Text(
          'Are you sure you want to delete "${garmentType.displayName}"? '
          'All existing garments of this type will be converted to "Other" type.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await _deleteGarmentType(context, garmentType, garmentTypes);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteGarmentType(
    BuildContext context,
    GarmentType garmentType,
    ValueNotifier<List<GarmentType>> garmentTypes,
  ) async {
    try {
      // Capture messenger before any async and dialog pops to avoid deactivated context
      final messenger = ScaffoldMessenger.maybeOf(context);
      // Handle existing garments before deleting
      await AppInitializationService().deleteGarmentType(garmentType.id);

      // Remove from local list
      garmentTypes.value = garmentTypes.value
          .where((type) => type.id != garmentType.id)
          .toList();
      SettingsService.setCustomGarmentTypes(garmentTypes.value);

      if (messenger != null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Garment type deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Error deleting garment type: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

class _GarmentTypeEditorScreen extends StatefulWidget {
  final ValueNotifier<List<GarmentType>> garmentTypes;
  final GarmentType? existingGarmentType;

  const _GarmentTypeEditorScreen({
    Key? key,
    required this.garmentTypes,
    this.existingGarmentType,
  }) : super(key: key);

  @override
  State<_GarmentTypeEditorScreen> createState() =>
      _GarmentTypeEditorScreenState();
}

class _GarmentTypeEditorScreenState extends State<_GarmentTypeEditorScreen> {
  late TextEditingController displayNameController;
  // sort order removed from editor; still preserved for existing types
  late TextEditingController newFieldLabelController;
  late List<String> measurementFields;
  late Map<String, String> measurementLabels;
  // active toggle removed from editor; preserve existing value

  @override
  void initState() {
    super.initState();
    if (widget.existingGarmentType != null) {
      displayNameController = TextEditingController(
        text: widget.existingGarmentType!.displayName,
      );
      newFieldLabelController = TextEditingController();
      measurementFields = List.from(
        widget.existingGarmentType!.measurementFields,
      );
      measurementLabels = Map.from(
        widget.existingGarmentType!.measurementLabels,
      );
      // preserve existing flags/sort implicitly
    } else {
      displayNameController = TextEditingController();
      newFieldLabelController = TextEditingController();
      measurementFields = ['chest', 'waist', 'shoulder'];
      measurementLabels = {
        'chest': 'Chest (inches)',
        'waist': 'Waist (inches)',
        'shoulder': 'Shoulder (inches)',
      };
      // default flags handled on create
    }
  }

  @override
  void dispose() {
    displayNameController.dispose();
    newFieldLabelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existingGarmentType != null
              ? 'Edit Garment Type'
              : 'Add Garment Type',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: _saveGarmentType,
            child: Text(widget.existingGarmentType != null ? 'Update' : 'Save'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            TextField(
              controller: displayNameController,
              decoration: const InputDecoration(
                labelText: 'Garment Type Name (e.g., Kurta)',
                border: OutlineInputBorder(),
                helperText: 'Shown to users',
              ),
            ),
            const SizedBox(height: 12),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Measurement Fields:',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox.shrink(),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: newFieldLabelController,
                    decoration: const InputDecoration(
                      labelText:
                          'New measurement field label (e.g., Chest (inches))',
                      border: OutlineInputBorder(),
                      helperText: 'Adds a new measurement field',
                    ),
                    onSubmitted: (_) => _handleAddFieldInline(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _handleAddFieldInline,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: measurementFields.length,
              onReorder: _onReorder,
              buildDefaultDragHandles: false,
              itemBuilder: (context, index) {
                final field = measurementFields[index];
                final label = measurementLabels[field] ?? '';
                final labelController = TextEditingController(text: label);
                return Card(
                  key: ValueKey(field),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: labelController,
                            decoration: const InputDecoration(
                              labelText: 'Display Label',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (value) => setState(() {
                              final currentKey = measurementFields[index];
                              measurementLabels[currentKey] = value.trim();
                              // auto-rename key from label
                              final newKeyBase = _normalizeKey(value);
                              if (newKeyBase.isEmpty) return;
                              final newKey = _makeUniqueRenameKey(
                                index,
                                newKeyBase,
                              );
                              if (newKey != currentKey) {
                                measurementFields[index] = newKey;
                                final old = measurementLabels.remove(
                                  currentKey,
                                );
                                if (old != null)
                                  measurementLabels[newKey] = old;
                              }
                            }),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _removeMeasurementField(field),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 24),
            const Text(
              'Live Preview',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            MeasurementFieldsEditor(
              garmentType: GarmentType(
                id: widget.existingGarmentType?.id ?? 'preview',
                name: _slugify(
                  displayNameController.text.trim().isEmpty
                      ? 'preview'
                      : displayNameController.text.trim(),
                ),
                displayName: displayNameController.text.trim().isEmpty
                    ? 'Preview'
                    : displayNameController.text.trim(),
                measurementFields: List<String>.from(measurementFields),
                measurementLabels: Map<String, String>.from(measurementLabels),
                isBuiltIn: false,
                isActive: true,
                sortOrder: 0,
              ),
              measurements: const <String, String>{},
              onMeasurementsChanged: (_) {},
            ),
          ],
        ),
      ),
    );
  }

  void _handleAddFieldInline() {
    final label = newFieldLabelController.text.trim();
    if (label.isEmpty) {
      DetailedLogger.warning('Attempted to add empty measurement field label');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a display label'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final baseKey = _normalizeKey(label);
    if (baseKey.isEmpty) {
      DetailedLogger.warning('Invalid measurement field label', metadata: {'label': label});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invalid label'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final key = _makeUniqueKey(baseKey);
    
    DetailedLogger.businessLogic('Adding measurement field', data: {
      'label': label,
      'baseKey': baseKey,
      'finalKey': key,
      'currentFieldsCount': measurementFields.length,
    });
    
    setState(() {
      measurementFields.add(key);
      measurementLabels[key] = label;
      newFieldLabelController.clear();
    });
    
    DetailedLogger.success('Measurement field added successfully', metadata: {
      'key': key,
      'label': label,
      'newFieldsCount': measurementFields.length,
    });
  }

  void _removeMeasurementField(String field) {
    final label = measurementLabels[field];
    
    DetailedLogger.businessLogic('Removing measurement field', data: {
      'field': field,
      'label': label,
      'currentFieldsCount': measurementFields.length,
    });
    
    setState(() {
      measurementFields.remove(field);
      measurementLabels.remove(field);
    });
    
    DetailedLogger.success('Measurement field removed successfully', metadata: {
      'field': field,
      'label': label,
      'newFieldsCount': measurementFields.length,
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    final movedField = measurementFields[oldIndex];
    final movedLabel = measurementLabels[movedField];
    
    DetailedLogger.businessLogic('Reordering measurement field', data: {
      'field': movedField,
      'label': movedLabel,
      'oldIndex': oldIndex,
      'newIndex': newIndex,
    });
    
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final moved = measurementFields.removeAt(oldIndex);
      measurementFields.insert(newIndex, moved);
    });
    
    DetailedLogger.success('Measurement field reordered successfully', metadata: {
      'field': movedField,
      'label': movedLabel,
      'finalIndex': newIndex,
    });
  }

  // removed: keys are auto-derived from labels

  String _normalizeKey(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
  }

  String _makeUniqueKey(String base) {
    if (!measurementFields.contains(base)) return base;
    int i = 2;
    while (true) {
      final candidate = '${base}_$i';
      if (!measurementFields.contains(candidate)) return candidate;
      i++;
    }
  }

  String _makeUniqueRenameKey(int index, String base) {
    if (!measurementFields.asMap().entries.any(
      (e) => e.key != index && e.value == base,
    )) {
      return base;
    }
    int i = 2;
    while (true) {
      final candidate = '${base}_$i';
      final existsElsewhere = measurementFields.asMap().entries.any(
        (e) => e.key != index && e.value == candidate,
      );
      if (!existsElsewhere) return candidate;
      i++;
    }
  }

  String _slugify(String input) {
    final s = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return s.isEmpty ? 'garment' : s;
  }

  Future<void> _saveGarmentType() async {
    final displayName = displayNameController.text.trim();
    final name = _slugify(displayName);

    // Basic validations
    if (name.isEmpty || displayName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in all required fields'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Normalize and unique-check fields
    final normalized = <String>[];
    final Map<String, String> normalizedLabels = {};
    for (final key in measurementFields) {
      final nk = _normalizeKey(key);
      if (nk.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Measurement field keys cannot be empty'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      if (normalized.contains(nk)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Duplicate measurement key "$nk"'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      normalized.add(nk);
      final label = measurementLabels[key] ?? key;
      normalizedLabels[nk] = label.trim().isEmpty ? nk : label.trim();
    }

    GarmentType? savedGarmentType;

    if (widget.existingGarmentType != null) {
      // Update existing garment type
      final oldType = widget.existingGarmentType!;
      final updatedGarmentType = oldType.copyWith(
        name: name,
        displayName: displayName,
        measurementFields: normalized,
        measurementLabels: normalizedLabels,
      );

      final index = widget.garmentTypes.value.indexWhere(
        (gt) => gt.id == widget.existingGarmentType!.id,
      );
      if (index != -1) {
        widget.garmentTypes.value = List.from(widget.garmentTypes.value);
        widget.garmentTypes.value[index] = updatedGarmentType;
        SettingsService.setCustomGarmentTypes(widget.garmentTypes.value);
        savedGarmentType = updatedGarmentType;

        // Handle changes in existing garments
        // Handle garment type changes
        await AppInitializationService().handleGarmentTypeChange(
          oldType,
          updatedGarmentType,
        );
      }
    } else {
      // Create new garment type
      final newGarmentType = GarmentType.create(
        name: name,
        displayName: displayName,
        measurementFields: normalized,
        measurementLabels: normalizedLabels,
      );

      widget.garmentTypes.value = [
        ...widget.garmentTypes.value,
        newGarmentType,
      ];
      SettingsService.setCustomGarmentTypes(widget.garmentTypes.value);
      savedGarmentType = newGarmentType;
    }

    // Auto-sync to database if authenticated
    if (savedGarmentType != null) {
      try {
        final syncService = GarmentTypeSyncService();
        final result = await syncService.syncGarmentType(savedGarmentType);

        if (result.success) {
          // Refresh the sync status in the parent screen
          if (context.mounted) {
            // Invalidate the sync status provider to refresh the UI
            // This will be handled by the parent screen
          }
        }
      } catch (e) {
        // Sync failed, but don't block the save operation
        print('Auto-sync failed: $e');
      }
    }

    if (context.mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.existingGarmentType != null
                ? 'Garment type updated successfully'
                : 'Garment type added successfully',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  }
}
