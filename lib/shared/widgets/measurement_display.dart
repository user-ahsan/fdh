import 'package:flutter/material.dart';
import '../constants/measurement_fields.dart';
import '../services/core/detailed_logger.dart';

/// Read-only measurement display widget for order detail screen
/// 
/// Features:
/// - Two-column responsive layout (Shirt | Pant/Trouser)
/// - Only shows non-empty values
/// - Clean formatting: "Label: Value"
/// - Grouped by Shirt/Pant sections
class MeasurementDisplay extends StatelessWidget {
  final Map<String, String> measurements;

  const MeasurementDisplay({
    Key? key,
    required this.measurements,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui('MeasurementDisplay built', metadata: {
      'measurementsCount': measurements.length,
      'fields': measurements.keys.toList(),
    });

    if (measurements.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Measurements',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 700;
            
            if (isNarrow) {
              return _buildNarrowLayout(context);
            } else {
              return _buildWideLayout(context);
            }
          },
        ),
      ],
    );
  }

  Widget _buildNarrowLayout(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildMeasurementGroup(
          context,
          'Shirt',
          shirtMeasurementFields,
          Colors.blue,
        ),
        const SizedBox(height: 24),
        _buildMeasurementGroup(
          context,
          'Pant/Trouser',
          pantMeasurementFields,
          Colors.green,
        ),
      ],
    );
  }

  Widget _buildWideLayout(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _buildMeasurementGroup(
              context,
              'Shirt',
              shirtMeasurementFields,
              Colors.blue,
            ),
          ),
          const SizedBox(width: 24),
          Container(
            width: 1,
            color: Theme.of(context).dividerColor,
          ),
          const SizedBox(width: 24),
          Expanded(
            child: _buildMeasurementGroup(
              context,
              'Pant/Trouser',
              pantMeasurementFields,
              Colors.green,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMeasurementGroup(
    BuildContext context,
    String title,
    List<String> fields,
    Color accentColor,
  ) {
    // Filter fields to only show those with values
    final fieldsWithValues = fields.where((field) => 
      measurements.containsKey(field) && 
      measurements[field]!.isNotEmpty
    ).toList();

    if (fieldsWithValues.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: accentColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: accentColor.withOpacity(0.3)),
          ),
          child: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: accentColor,
              fontSize: 16,
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...fieldsWithValues.map((field) => _buildMeasurementRow(context, field)),
      ],
    );
  }

  Widget _buildMeasurementRow(BuildContext context, String field) {
    final value = measurements[field]!;
    final label = measurementLabels[field] ?? field;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
