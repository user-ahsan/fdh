import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../models/garment_type.dart';
import '../services/core/settings_service.dart';

class GarmentTypeSelector extends HookWidget {
  final GarmentType? selectedType;
  final ValueChanged<GarmentType?> onTypeChanged;
  final bool showBuiltInTypes;

  const GarmentTypeSelector({
    Key? key,
    this.selectedType,
    required this.onTypeChanged,
    this.showBuiltInTypes = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final garmentTypes = useMemoized(() {
      final base = showBuiltInTypes
          ? SettingsService.getActiveGarmentTypes()
          : SettingsService.customGarmentTypes;
      // De-duplicate by id to avoid DropdownButton value collisions
      final Map<String, GarmentType> byId = {for (final t in base) t.id: t};
      return byId.values.toList();
    }, [showBuiltInTypes]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Garment Type',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<GarmentType>(
          value: selectedType == null
              ? null
              : garmentTypes.firstWhere(
                  (t) => t.id == selectedType!.id,
                  orElse: () => selectedType!,
                ),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Choose a garment type',
          ),
          items: garmentTypes.map((type) {
            return DropdownMenuItem<GarmentType>(
              value: type,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: type.isBuiltIn
                        ? Colors.blue
                        : Colors.green,
                    child: Text(
                      type.displayName[0].toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          type.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        Text(
                          '${type.measurementFields.length} measurements',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (type.isBuiltIn)
                    const Icon(Icons.star, size: 16, color: Colors.amber),
                ],
              ),
            );
          }).toList(),
          onChanged: onTypeChanged,
          validator: (value) {
            if (value == null) {
              return 'Please select a garment type';
            }
            return null;
          },
        ),
        if (selectedType != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey[300]!),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Measurement Fields:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: selectedType!.measurementFields.map((field) {
                    return Chip(
                      label: Text(
                        selectedType!.measurementLabels[field] ?? field,
                        style: const TextStyle(fontSize: 12),
                      ),
                      backgroundColor: Colors.blue[50],
                      side: BorderSide(color: Colors.blue[200]!),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
