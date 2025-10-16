import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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
        }

        // Initialize focus nodes
        if (!focusMap.containsKey(field)) {
          focusMap[field] = externalFocusNodes?[field] ?? FocusNode();
        }
      }

      return null;
    }, []); // Remove initialMeasurements dependency

    // Update controller text after build is complete
    useEffect(() {
      void updateControllers() {
        final ctrlMap = controllers.value;

        for (final field in allMeasurementFields) {
          if (ctrlMap.containsKey(field)) {
            // Update text if it changed externally
            final currentText = ctrlMap[field]!.text;
            final newText = initialMeasurements[field] ?? '';
            if (currentText != newText) {
              // Use value setter instead of text setter to avoid triggering listeners during build
              ctrlMap[field]!.value = ctrlMap[field]!.value.copyWith(
                text: newText,
                selection: TextSelection.collapsed(offset: newText.length),
              );
            }
          }
        }
      }

      // Update immediately if build is complete, otherwise schedule for after build
      if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.idle) {
        updateControllers();
      } else {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => updateControllers(),
        );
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

    return Card(
      elevation: 1.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8.0),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8.0),
                  ),
                  child: Icon(
                    Icons.straighten,
                    size: 20.0,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12.0),
                Text(
                  'Measurements',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 18.0,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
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
        ),
      ),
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
          controllers,
          focusNodes,
        ),
        const SizedBox(height: 20),
        Divider(
          height: 1,
          thickness: 1,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        const SizedBox(height: 20),
        _buildMeasurementGroup(
          context,
          'Pant/Trouser',
          pantMeasurementFields,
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
              controllers,
              focusNodes,
            ),
          ),
          const SizedBox(width: 20),
          VerticalDivider(
            width: 1,
            thickness: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          const SizedBox(width: 20),
          Expanded(
            child: _buildMeasurementGroup(
              context,
              'Pant/Trouser',
              pantMeasurementFields,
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
    ObjectRef<Map<String, TextEditingController>> controllers,
    ObjectRef<Map<String, FocusNode>> focusNodes,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: Theme.of(context).colorScheme.primary,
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

    final alphanumericFields = {'Shoulder', 'Turban'};
    final isAlphanumeric = alphanumericFields.contains(field);
    final keyboardType = isAlphanumeric
        ? TextInputType.text
        : const TextInputType.numberWithOptions(decimal: true);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 100,
            child: TextFormField(
              controller: controller,
              focusNode: focusNode,
              keyboardType: keyboardType,
              textInputAction: _getTextInputAction(field),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
              validator: (value) {
                if (value != null && value.length > 100) {
                  return 'Value too long (max 100 chars)';
                }
                return null;
              },
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8.0),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8.0),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 2.0,
                  ),
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 12,
                ),
                isDense: true,
              ),
              onChanged: (value) => _onFieldChanged(field, value),
              onFieldSubmitted: (value) => _onFieldSubmitted(field, focusNodes),
            ),
          ),
        ],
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

    // Defer the onChanged callback to avoid setState during build
    Future.microtask(() => onChanged(updatedMeasurements));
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
