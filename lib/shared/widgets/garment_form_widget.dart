import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../features/orders/data/db/app_database.dart';

class GarmentFormWidget extends HookConsumerWidget {
  final Garment? initialGarment;
  final Function(Garment) onSave;
  final VoidCallback? onCancel;
  final bool isEditing;

  const GarmentFormWidget({
    Key? key,
    this.initialGarment,
    required this.onSave,
    this.onCancel,
    this.isEditing = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final typeController = useTextEditingController(
      text: initialGarment?.type ?? '',
    );
    final quantityController = useTextEditingController(
      text: initialGarment?.quantity.toString() ?? '1',
    );
    final measurementsController = useTextEditingController(
      text: initialGarment?.measurements ?? '',
    );
    final notesController = useTextEditingController(
      text: initialGarment?.notes ?? '',
    );

    // Validation states
    final typeError = useState<String?>(null);
    final quantityError = useState<String?>(null);
    final measurementsError = useState<String?>(null);

    // Common garment types
    final commonTypes = [
      'Shirt',
      'Pants',
      'Suit',
      'Blazer',
      'Dress',
      'Skirt',
      'Coat',
      'Vest',
      'Trousers',
      'Jacket',
      'Kurta',
      'Sherwani',
      'Waistcoat',
      'Tuxedo',
      'Formal Shirt',
    ];

    // Measurement presets
    final measurementPresets = {
      'Shirt': [
        'Chest',
        'Waist',
        'Shoulder',
        'Sleeve Length',
        'Neck',
        'Shirt Length',
      ],
      'Pants': [
        'Waist',
        'Hip',
        'Inseam',
        'Outseam',
        'Thigh',
        'Knee',
        'Calf',
        'Ankle',
      ],
      'Suit': [
        'Chest',
        'Waist',
        'Shoulder',
        'Sleeve Length',
        'Jacket Length',
        'Trouser Waist',
        'Trouser Inseam',
        'Trouser Outseam',
      ],
      'Dress': [
        'Bust',
        'Waist',
        'Hip',
        'Shoulder',
        'Sleeve Length',
        'Dress Length',
        'Neck',
      ],
    };

    // Get measurement fields for selected type
    final selectedType = useState(typeController.text);
    final measurementFields = measurementPresets[selectedType.value] ?? [];

    // Validation functions
    void validateType(String value) {
      if (value.trim().isEmpty) {
        typeError.value = 'Garment type is required';
      } else if (value.trim().length < 2) {
        typeError.value = 'Garment type must be at least 2 characters';
      } else if (value.trim().length > 50) {
        typeError.value = 'Garment type must be less than 50 characters';
      } else {
        typeError.value = null;
      }
    }

    void validateQuantity(String value) {
      final quantity = int.tryParse(value);
      if (quantity == null) {
        quantityError.value = 'Quantity must be a valid number';
      } else if (quantity < 1) {
        quantityError.value = 'Quantity must be at least 1';
      } else if (quantity > 100) {
        quantityError.value = 'Quantity must be less than 100';
      } else {
        quantityError.value = null;
      }
    }

    void validateMeasurements(String value) {
      if (value.trim().isEmpty) {
        measurementsError.value = 'Measurements are required';
      } else if (value.trim().length < 10) {
        measurementsError.value = 'Please provide detailed measurements';
      } else {
        measurementsError.value = null;
      }
    }

    // Save function
    void saveGarment() {
      // Clear previous errors
      typeError.value = null;
      quantityError.value = null;
      measurementsError.value = null;

      // Validate all fields
      validateType(typeController.text);
      validateQuantity(quantityController.text);
      validateMeasurements(measurementsController.text);

      // Check if form is valid
      if (typeError.value == null &&
          quantityError.value == null &&
          measurementsError.value == null) {
        final garment = Garment(
          id: initialGarment?.id ?? '',
          orderId: initialGarment?.orderId ?? '',
          type: typeController.text.trim(),
          quantity: int.parse(quantityController.text),
          measurements: measurementsController.text.trim(),
          notes: notesController.text.trim().isEmpty
              ? null
              : notesController.text.trim(),
          createdAt: initialGarment?.createdAt ?? DateTime.now(),
          updatedAt: DateTime.now(),
        );

        onSave(garment);
      }
    }

    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Icon(
                isEditing ? Icons.edit : Icons.add,
                color: Theme.of(context).primaryColor,
              ),
              const SizedBox(width: 8),
              Text(
                isEditing ? 'Edit Garment' : 'Add Garment',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const Spacer(),
              if (onCancel != null)
                IconButton(onPressed: onCancel, icon: const Icon(Icons.close)),
            ],
          ),
          const SizedBox(height: 16),

          // Garment Type
          TextFormField(
            controller: typeController,
            decoration: InputDecoration(
              labelText: 'Garment Type *',
              hintText: 'e.g., Shirt, Pants, Suit',
              errorText: typeError.value,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.category),
            ),
            onChanged: validateType,
            textCapitalization: TextCapitalization.words,
            maxLength: 50,
          ),
          const SizedBox(height: 8),

          // Common types suggestions
          if (typeController.text.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: commonTypes
                  .where(
                    (type) => type.toLowerCase().contains(
                      typeController.text.toLowerCase(),
                    ),
                  )
                  .take(5)
                  .map(
                    (type) => ActionChip(
                      label: Text(type),
                      onPressed: () {
                        typeController.text = type;
                        selectedType.value = type;
                        validateType(type);
                      },
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: 16),

          // Quantity
          TextFormField(
            controller: quantityController,
            decoration: InputDecoration(
              labelText: 'Quantity *',
              hintText: '1',
              errorText: quantityError.value,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.numbers),
            ),
            keyboardType: TextInputType.number,
            onChanged: validateQuantity,
          ),
          const SizedBox(height: 16),

          // Measurements
          TextFormField(
            controller: measurementsController,
            decoration: InputDecoration(
              labelText: 'Measurements *',
              hintText: 'Enter detailed measurements',
              errorText: measurementsError.value,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.straighten),
            ),
            maxLines: 3,
            onChanged: validateMeasurements,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 8),

          // Measurement presets
          if (measurementFields.isNotEmpty) ...[
            Text(
              'Common measurements for ${selectedType.value}:',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: measurementFields
                  .map(
                    (field) => Chip(
                      label: Text(field),
                      onDeleted: () {
                        final currentText = measurementsController.text;
                        final newText = currentText.isEmpty
                            ? '$field: '
                            : '$currentText\n$field: ';
                        measurementsController.text = newText;
                        validateMeasurements(newText);
                      },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
          ],

          // Notes
          TextFormField(
            controller: notesController,
            decoration: const InputDecoration(
              labelText: 'Notes (Optional)',
              hintText: 'Additional notes or special instructions',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.note),
            ),
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 24),

          // Action buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (onCancel != null)
                TextButton(onPressed: onCancel, child: const Text('Cancel')),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: saveGarment,
                child: Text(isEditing ? 'Update' : 'Add'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Quick measurement input widget
class QuickMeasurementInput extends HookConsumerWidget {
  final List<String> measurementFields;
  final Function(Map<String, String>) onMeasurementsChanged;

  const QuickMeasurementInput({
    Key? key,
    required this.measurementFields,
    required this.onMeasurementsChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final measurements = useState<Map<String, String>>({});

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Measurement Input',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        ...measurementFields.map(
          (field) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(width: 120, child: Text(field)),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    decoration: InputDecoration(
                      hintText: 'Enter ${field.toLowerCase()}',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (value) {
                      measurements.value = {
                        ...measurements.value,
                        field: value,
                      };
                      onMeasurementsChanged(measurements.value);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Text('inches', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// Garment type selector widget
class GarmentTypeSelector extends HookConsumerWidget {
  final String? selectedType;
  final Function(String) onTypeSelected;
  final List<String> customTypes;

  const GarmentTypeSelector({
    Key? key,
    this.selectedType,
    required this.onTypeSelected,
    this.customTypes = const [],
  }) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final commonTypes = [
      'Shirt',
      'Pants',
      'Suit',
      'Blazer',
      'Dress',
      'Skirt',
      'Coat',
      'Vest',
      'Trousers',
      'Jacket',
      'Kurta',
      'Sherwani',
      'Waistcoat',
      'Tuxedo',
      'Formal Shirt',
    ];

    final allTypes = [...commonTypes, ...customTypes];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Garment Type',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: allTypes
              .map(
                (type) => FilterChip(
                  label: Text(type),
                  selected: selectedType == type,
                  onSelected: (selected) {
                    if (selected) {
                      onTypeSelected(type);
                    }
                  },
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}
