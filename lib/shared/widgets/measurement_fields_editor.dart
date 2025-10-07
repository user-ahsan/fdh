import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../models/garment_type.dart';
import '../services/core/detailed_logger.dart';

class MeasurementFieldsEditor extends HookWidget {
  final GarmentType garmentType;
  final Map<String, String> measurements;
  final ValueChanged<Map<String, String>> onMeasurementsChanged;
  final String? measurementUnits;

  const MeasurementFieldsEditor({
    Key? key,
    required this.garmentType,
    required this.measurements,
    required this.onMeasurementsChanged,
    this.measurementUnits = 'inches',
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Keep a stable map of controllers and reconcile whenever fields change
    final controllersRef = useRef<Map<String, TextEditingController>>({});

    // Reconcile controllers when fields change (add missing, remove disposed)
    useEffect(() {
      final map = controllersRef.value;
      final fields = garmentType.measurementFields;

      // Remove controllers for fields no longer present
      final toRemove = map.keys.where((k) => !fields.contains(k)).toList();
      for (final k in toRemove) {
        map[k]?.dispose();
        map.remove(k);
      }

      // Add controllers for new fields and seed with existing value
      for (final f in fields) {
        map.putIfAbsent(
          f,
          () => TextEditingController(text: measurements[f] ?? ''),
        );
      }

      // Update texts from provided measurements (preview-safe)
      for (final f in fields) {
        final desired = measurements[f] ?? '';
        final c = map[f]!;
        if (c.text != desired) c.text = desired;
      }

      // No cleanup here; controllers are disposed on unmount below
      return null;
    }, [garmentType.measurementFields, measurements]);

    // Dispose all controllers on unmount
    useEffect(() {
      return () {
        for (final controller in controllersRef.value.values) {
          controller.dispose();
        }
      };
    }, []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Measurements for ${garmentType.displayName}',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ...garmentType.measurementFields.map((field) {
          final controller = controllersRef.value[field] ??=
              TextEditingController(text: measurements[field] ?? '');
          return _buildMeasurementField(
            context,
            field,
            garmentType.measurementLabels[field] ?? field,
            controller,
          );
        }),
      ],
    );
  }

  Widget _buildMeasurementField(
    BuildContext context,
    String field,
    String label,
    TextEditingController controller,
  ) {
    final alphanumericFields = {'shoulder', 'turban'};
    final isAlphanumeric = alphanumericFields.contains(field);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixText: measurementUnits,
          helperText: 'Enter measurement in $measurementUnits',
        ),
        keyboardType: isAlphanumeric
            ? TextInputType.text
            : const TextInputType.numberWithOptions(decimal: true),
        onChanged: (value) {
          final updatedMeasurements = Map<String, String>.from(measurements);
          final oldValue = measurements[field];

          if (value.trim().isEmpty) {
            updatedMeasurements.remove(field);
            DetailedLogger.ui(
              'Measurement field cleared',
              metadata: {
                'field': field,
                'garmentType': garmentType.name,
                'oldValue': oldValue,
              },
            );
          } else {
            updatedMeasurements[field] = value.trim();
            DetailedLogger.ui(
              'Measurement field updated',
              metadata: {
                'field': field,
                'garmentType': garmentType.name,
                'oldValue': oldValue,
                'newValue': value.trim(),
              },
            );
          }

          DetailedLogger.businessLogic(
            'Measurements changed for ${garmentType.displayName}',
            data: {
              'field': field,
              'value': value.trim(),
              'totalFields': updatedMeasurements.length,
              'garmentType': garmentType.name,
            },
          );

          onMeasurementsChanged(updatedMeasurements);
        },
      ),
    );
  }
}
