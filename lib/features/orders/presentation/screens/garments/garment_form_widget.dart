import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../../shared/models/order.dart' as models;
import '../../../../../shared/models/garment_type.dart';
import '../../../../../shared/services/validation/validation_service.dart';
import '../../../../../shared/services/core/settings_service.dart';

class GarmentFormWidget extends HookConsumerWidget {
  final models.Garment? garment; // If provided, this is an edit operation

  const GarmentFormWidget({Key? key, this.garment}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final selectedType = useState<GarmentType>(
      garment != null ? garment!.type : GarmentType.sherwani,
    );
    final garmentTypes = useMemoized(() {
      final base = SettingsService.getActiveGarmentTypes();
      // De-duplicate by id to avoid Dropdown collisions
      final Map<String, GarmentType> byId = {for (final t in base) t.id: t};
      return byId.values.toList();
    }, [/* no deps; SettingsService is static */]);

    useEffect(() {
      // Ensure selectedType exists in deduped list
      final exists = garmentTypes.any((t) => t.id == selectedType.value.id);
      if (!exists && garmentTypes.isNotEmpty) {
        selectedType.value = garmentTypes.first;
      }
      return null;
    }, [garmentTypes]);
    final quantityController = useTextEditingController(
      text: garment?.quantity.toString() ?? '1',
    );
    final notesController = useTextEditingController(
      text: garment?.notes ?? '',
    );
    final sherwaniAccessories = useState<Set<String>>(<String>{});
    final measurements = useState<Map<String, String>>(<String, String>{});
    final isLoading = useState(false);

    return Scaffold(
      appBar: AppBar(
        title: Text(garment != null ? 'Edit Garment' : 'Add Garment'),
        actions: [
          TextButton(
            onPressed: isLoading.value
                ? null
                : () => _saveGarment(
                    context,
                    formKey,
                    selectedType,
                    quantityController,
                    notesController,
                    measurements,
                    sherwaniAccessories,
                    isLoading,
                  ),
            child: const Text('Save'),
          ),
        ],
      ),
      body: Form(
        key: formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Garment Type Selection
              _buildSectionHeader('Garment Type'),
              const SizedBox(height: 16),

              DropdownButtonFormField<GarmentType>(
                value: garmentTypes.firstWhere(
                  (t) => t.id == selectedType.value.id,
                  orElse: () => selectedType.value,
                ),
                decoration: const InputDecoration(
                  labelText: 'Type *',
                  border: OutlineInputBorder(),
                ),
                items: garmentTypes.map((type) {
                  return DropdownMenuItem(
                    value: type,
                    child: Text(type.displayName),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) {
                    selectedType.value = value;
                    // Reset measurements when type changes
                    measurements.value = {};
                  }
                },
                validator: (value) {
                  if (value == null) {
                    return 'Please select a garment type';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // Quantity
              _buildSectionHeader('Quantity'),
              const SizedBox(height: 16),

              ValidatedTextFormField(
                fieldType: FieldType.quantity,
                controller: quantityController,
              ),
              const SizedBox(height: 24),

              // Sherwani accessories (optional)
              if (selectedType.value.name == 'sherwani') ...[
                _buildSectionHeader('Accessories (optional)'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      [
                        'Turban', // corrected spelling for "turbine"
                        'Inner Suit',
                        'Shawl',
                        'Shoes',
                        'Khussa',
                      ].map((label) {
                        final selected = sherwaniAccessories.value.contains(
                          label,
                        );
                        return FilterChip(
                          label: Text(label),
                          selected: selected,
                          onSelected: (v) {
                            final next = Set<String>.from(
                              sherwaniAccessories.value,
                            );
                            if (v) {
                              next.add(label);
                            } else {
                              next.remove(label);
                            }
                            sherwaniAccessories.value = next;
                          },
                        );
                      }).toList(),
                ),
                const SizedBox(height: 24),
              ],

              // Measurements table
              _buildSectionHeader('Measurements'),
              const SizedBox(height: 12),
              const _MeasurementsTable(),
              const SizedBox(height: 24),

              // Notes
              _buildSectionHeader('Notes'),
              const SizedBox(height: 16),

              ValidatedTextFormField(
                fieldType: FieldType.garmentNotes,
                controller: notesController,
                isRequired: false,
                maxLines: 3,
                // Remove placeholder text for garment notes
                hint: '',
              ),
              const SizedBox(height: 32),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: isLoading.value
                          ? null
                          : () => _saveGarment(
                              context,
                              formKey,
                              selectedType,
                              quantityController,
                              notesController,
                              measurements,
                              sherwaniAccessories,
                              isLoading,
                            ),
                      child: isLoading.value
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save Garment'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.blue,
      ),
    );
  }

  // Measurements removed

  Future<void> _saveGarment(
    BuildContext context,
    GlobalKey<FormState> formKey,
    ValueNotifier<GarmentType> selectedType,
    TextEditingController quantityController,
    TextEditingController notesController,
    ValueNotifier<Map<String, String>> measurements,
    ValueNotifier<Set<String>> sherwaniAccessories,
    ValueNotifier<bool> isLoading,
  ) async {
    if (!formKey.currentState!.validate()) {
      return;
    }

    isLoading.value = true;

    try {
      final quantity = int.parse(quantityController.text.trim());
      final notes = notesController.text.trim().isEmpty
          ? null
          : notesController.text.trim();

      final garment = models.Garment(
        id: this.garment?.id ?? const Uuid().v4(),
        orderId: this.garment?.orderId ?? '',
        type: selectedType.value,
        quantity: quantity,
        measurements: measurements.value,
        notes: _composeNotes(
          notes,
          selectedType.value,
          sherwaniAccessories.value,
        ),
      );

      Navigator.of(context).pop(garment);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error saving garment: $e')));
    } finally {
      isLoading.value = false;
    }
  }

  String? _composeNotes(
    String? base,
    GarmentType type,
    Set<String> accessories,
  ) {
    if (type.name != 'sherwani')
      return (base == null || base.isEmpty) ? null : base;
    final acc = accessories.toList();
    if (acc.isEmpty) return (base == null || base.isEmpty) ? null : base;
    final prefix = 'Accessories: ${acc.join(', ')}';
    if (base == null || base.isEmpty) return prefix;
    return '$prefix\n$base';
  }
}

class _MeasurementsTable extends StatelessWidget {
  const _MeasurementsTable({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final textStyle = const TextStyle(fontSize: 14);

    double _maxLabelWidth(List<String> labels) {
      double max = 0;
      final TextDirection dir = Directionality.of(context);
      for (final label in labels) {
        final tp = TextPainter(
          text: TextSpan(text: label, style: textStyle),
          textDirection: dir,
          maxLines: 1,
        )..layout();
        if (tp.width > max) max = tp.width;
      }
      return max;
    }

    Widget row(String key, String label, double labelWidth) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(label, style: textStyle),
      );
    }

    // Define fields per column
    const leftDefs = [
      ['sherwani_length', 'Shiarwani Length'],
      ['coat_length', 'Coat Length'],
      ['waistcoat_length', 'Waiscoat Length'],
      ['kurta_length', 'kurta Length'],
      ['shoulder', 'Shoulder'],
      ['arm', 'Arm'],
      ['chest', 'Chest'],
      ['under_chest', 'UnderChest'],
      ['belly', 'Belly'],
      ['hip', 'Hip'],
      ['cross_back', 'Crossback'],
      ['neck', 'Neck'],
    ];

    const rightDefs = [
      ['trouser_length', 'Length'],
      ['waist', 'Waist'],
      ['thigh', 'Thigh'],
      ['knee', 'Knee'],
      ['lower_leg', 'Lower leg'],
      ['bottom', 'bottom'],
      ['turban', 'Turbin'],
      ['shoe', 'Shoe'],
    ];

    final leftLabelWidth = _maxLabelWidth(leftDefs.map((e) => e[1]).toList());
    final rightLabelWidth = _maxLabelWidth(rightDefs.map((e) => e[1]).toList());

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool narrow = constraints.maxWidth < 700;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Shirt',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              for (final def in leftDefs) row(def[0], def[1], leftLabelWidth),
              const SizedBox(height: 16),
              const Divider(thickness: 1),
              const SizedBox(height: 16),
              const Text(
                'Pant/Trouser',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              for (final def in rightDefs) row(def[0], def[1], rightLabelWidth),
            ],
          );
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left column: Shirt
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Shirt',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final def in leftDefs)
                      row(def[0], def[1], leftLabelWidth),
                  ],
                ),
              ),
              // Divider full height
              const VerticalDivider(width: 24, thickness: 1),
              // Right column: Pant/Trouser
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pant/Trouser',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final def in rightDefs)
                      row(def[0], def[1], rightLabelWidth),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
