import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../constants/measurement_fields.dart';
import '../services/core/detailed_logger.dart';

/// Production-grade order-level measurements editor
///
/// Features:
/// - Two-column responsive layout (Shirt | Pant/Trouser)
/// - Sequential focus management
/// - Rebuild prevention using useRef
/// - Numeric input for all fields except Shoulder and Turban (alphanumeric)
/// - Comprehensive logging
class OrderMeasurementsEditor extends HookWidget {
  final Map<String, String> initialMeasurements;
  final ValueChanged<Map<String, String>> onChanged;
  final Map<String, FocusNode>? externalFocusNodes;

  const OrderMeasurementsEditor({
    Key? key,
    required this.initialMeasurements,
    required this.onChanged,
    this.externalFocusNodes,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui(
      'OrderMeasurementsEditor built',
      metadata: {
        'initialMeasurementsCount': initialMeasurements.length,
        'hasExternalFocusNodes': externalFocusNodes != null,
      },
    );

    // Store controllers and focus nodes in ref to prevent rebuilds
    final controllers = useRef<Map<String, TextEditingController>>({});
    final focusNodes = useRef<Map<String, FocusNode>>({});

    // Initialize controllers and focus nodes
    useEffect(() {
      final ctrlMap = controllers.value;
      final focusMap = focusNodes.value;

      // Initialize controllers for all measurement fields
      for (final field in allMeasurementFields) {
        if (!ctrlMap.containsKey(field)) {
          ctrlMap[field] = TextEditingController(
            text: initialMeasurements[field] ?? '',
          );
        } else {
          // Update text if it changed externally
          final currentText = ctrlMap[field]!.text;
          final newText = initialMeasurements[field] ?? '';
          if (currentText != newText) {
            ctrlMap[field]!.text = newText;
          }
        }

        // Initialize focus nodes
        if (!focusMap.containsKey(field)) {
          focusMap[field] = externalFocusNodes?[field] ?? FocusNode();
        }
      }

      return null;
    }, [initialMeasurements]);

    // Dispose controllers on unmount
    useEffect(() {
      return () {
        for (final controller in controllers.value.values) {
          controller.dispose();
        }
        for (final focusNode in focusNodes.value.values) {
          if (externalFocusNodes == null ||
              !externalFocusNodes!.values.contains(focusNode)) {
            focusNode.dispose();
          }
        }
      };
    }, []);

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
              return _buildNarrowLayout(context, controllers, focusNodes);
            } else {
              return _buildWideLayout(context, controllers, focusNodes);
            }
          },
        ),
      ],
    );
  }

  Widget _buildNarrowLayout(
    BuildContext context,
    ObjectRef<Map<String, TextEditingController>> controllers,
    ObjectRef<Map<String, FocusNode>> focusNodes,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildMeasurementGroup(
          context,
          'Shirt',
          shirtMeasurementFields,
          Colors.blue,
          controllers,
          focusNodes,
        ),
        const SizedBox(height: 24),
        _buildMeasurementGroup(
          context,
          'Pant/Trouser',
          pantMeasurementFields,
          Colors.green,
          controllers,
          focusNodes,
        ),
      ],
    );
  }

  Widget _buildWideLayout(
    BuildContext context,
    ObjectRef<Map<String, TextEditingController>> controllers,
    ObjectRef<Map<String, FocusNode>> focusNodes,
  ) {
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
              controllers,
              focusNodes,
            ),
          ),
          const SizedBox(width: 24),
          Container(width: 1, color: Theme.of(context).dividerColor),
          const SizedBox(width: 24),
          Expanded(
            child: _buildMeasurementGroup(
              context,
              'Pant/Trouser',
              pantMeasurementFields,
              Colors.green,
              controllers,
              focusNodes,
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
    ObjectRef<Map<String, TextEditingController>> controllers,
    ObjectRef<Map<String, FocusNode>> focusNodes,
  ) {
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
        ...fields.map(
          (field) =>
              _buildMeasurementField(context, field, controllers, focusNodes),
        ),
      ],
    );
  }

  Widget _buildMeasurementField(
    BuildContext context,
    String field,
    ObjectRef<Map<String, TextEditingController>> controllers,
    ObjectRef<Map<String, FocusNode>> focusNodes,
  ) {
    final controller = controllers.value[field]!;
    final focusNode = focusNodes.value[field]!;
    final label = measurementLabels[field] ?? field;

    // Only Shoulder and Turban allow alphanumeric input
    final isAlphanumeric = field == 'Shoulder' || field == 'Turban';
    final keyboardType = isAlphanumeric
        ? TextInputType.text
        : const TextInputType.numberWithOptions(decimal: true);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboardType,
        textInputAction: _getTextInputAction(field),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
        onChanged: (value) => _onFieldChanged(field, value),
        onFieldSubmitted: (value) => _onFieldSubmitted(field, focusNodes),
      ),
    );
  }

  List<String> get allMeasurementFields {
    return [...shirtMeasurementFields, ...pantMeasurementFields];
  }

  TextInputAction _getTextInputAction(String field) {
    final allFields = allMeasurementFields;
    final currentIndex = allFields.indexOf(field);

    if (currentIndex < allFields.length - 1) {
      return TextInputAction.next;
    } else {
      return TextInputAction.done;
    }
  }

  void _onFieldChanged(String field, String value) {
    final updatedMeasurements = Map<String, String>.from(initialMeasurements);

    if (value.trim().isEmpty) {
      updatedMeasurements.remove(field);
      DetailedLogger.ui(
        'Measurement field cleared',
        metadata: {'field': field, 'previousValue': initialMeasurements[field]},
      );
    } else {
      updatedMeasurements[field] = value.trim();
      DetailedLogger.ui(
        'Measurement field updated',
        metadata: {
          'field': field,
          'value': value.trim(),
          'previousValue': initialMeasurements[field],
        },
      );
    }

    DetailedLogger.businessLogic(
      'Measurements changed',
      data: {
        'field': field,
        'value': value.trim(),
        'totalFields': updatedMeasurements.length,
      },
    );

    onChanged(updatedMeasurements);
  }

  void _onFieldSubmitted(
    String field,
    ObjectRef<Map<String, FocusNode>> focusNodes,
  ) {
    final allFields = allMeasurementFields;
    final currentIndex = allFields.indexOf(field);

    if (currentIndex < allFields.length - 1) {
      final nextField = allFields[currentIndex + 1];
      final nextFocusNode = focusNodes.value[nextField];

      DetailedLogger.ui(
        'Focus moved to next field',
        metadata: {'fromField': field, 'toField': nextField},
      );

      nextFocusNode?.requestFocus();
    } else {
      DetailedLogger.ui(
        'Last measurement field submitted',
        metadata: {'field': field},
      );

      // Unfocus to hide keyboard
      focusNodes.value[field]?.unfocus();
    }
  }
}
