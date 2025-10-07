import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/services/core/settings_service.dart';

class DefaultMeasurementsScreen extends HookConsumerWidget {
  const DefaultMeasurementsScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final defaultMeasurements = useState<Map<String, String>>(
      SettingsService.defaultMeasurements,
    );
    final measurementUnits = useState(SettingsService.measurementUnits);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Default Measurements'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: () =>
                _saveDefaultMeasurements(context, defaultMeasurements.value),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Measurement Units',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: measurementUnits.value,
                    decoration: const InputDecoration(
                      labelText: 'Units',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'inches', child: Text('Inches')),
                      DropdownMenuItem(
                        value: 'centimeters',
                        child: Text('Centimeters'),
                      ),
                      DropdownMenuItem(
                        value: 'millimeters',
                        child: Text('Millimeters'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        measurementUnits.value = value;
                        SettingsService.setMeasurementUnits(value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Default Measurement Values',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Set default values for common measurements. These will be pre-filled when creating new orders.',
                    style: TextStyle(color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  ..._buildMeasurementFields(
                    context,
                    defaultMeasurements,
                    measurementUnits.value,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildMeasurementFields(
    BuildContext context,
    ValueNotifier<Map<String, String>> defaultMeasurements,
    String units,
  ) {
    final commonFields = [
      'chest',
      'waist',
      'shoulder',
      'arm_length',
      'neck',
      'length',
      'sleeve_length',
      'thigh',
      'bottom_round',
      'knee_width',
      'inseam',
      'turban',
    ];

    final fieldLabels = {
      'chest': 'Chest',
      'waist': 'Waist',
      'shoulder': 'Shoulder',
      'arm_length': 'Arm Length',
      'neck': 'Neck',
      'length': 'Length',
      'sleeve_length': 'Sleeve Length',
      'thigh': 'Thigh',
      'bottom_round': 'Bottom Round',
      'knee_width': 'Knee Width',
      'inseam': 'Inseam',
      'turban': 'Turban',
    };

    // Fields that accept alphanumeric input
    final alphanumericFields = {'shoulder', 'turban'};

    return commonFields.map((field) {
      final controller = TextEditingController(
        text: defaultMeasurements.value[field] ?? '',
      );

      final isAlphanumeric = alphanumericFields.contains(field);

      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: fieldLabels[field] ?? field,
            border: const OutlineInputBorder(),
            suffixText: units,
            helperText:
                'Default value for ${fieldLabels[field]?.toLowerCase() ?? field}',
          ),
          keyboardType: isAlphanumeric
              ? TextInputType.text
              : const TextInputType.numberWithOptions(decimal: true),
          onChanged: (value) {
            final updated = Map<String, String>.from(defaultMeasurements.value);
            if (value.trim().isEmpty) {
              updated.remove(field);
            } else {
              updated[field] = value.trim();
            }
            defaultMeasurements.value = updated;
          },
        ),
      );
    }).toList();
  }

  Future<void> _saveDefaultMeasurements(
    BuildContext context,
    Map<String, String> measurements,
  ) async {
    try {
      await SettingsService.setDefaultMeasurements(measurements);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Default measurements saved successfully'),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving measurements: $e')),
        );
      }
    }
  }
}
