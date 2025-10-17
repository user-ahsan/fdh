import 'package:flutter/material.dart';

import '../../../../../shared/models/garment_type.dart';

class GarmentTypeManagementScreen extends StatelessWidget {
  const GarmentTypeManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final builtInTypes = GarmentType.values;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Garment Types'),
      ),
      body: ListView.builder(
        itemCount: builtInTypes.length,
        itemBuilder: (context, index) {
          final garmentType = builtInTypes[index];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListTile(
              title: Text(
                garmentType.displayName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'Built-in • ${garmentType.measurementFields.length} measurement fields',
              ),
              trailing: const Icon(Icons.info_outline),
              onTap: () => _showGarmentTypeDetails(context, garmentType),
            ),
          );
        },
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
            const Text('Type: Built-in'),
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
                ),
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
}
