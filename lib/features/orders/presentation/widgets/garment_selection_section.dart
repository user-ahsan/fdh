import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';

/// Garment selection section with chip-based selection
/// 
/// Features:
/// - Chip-based garment type selection
/// - Quantity per garment type
/// - No measurements (order-level only)
/// - Clean, modern chip UI
/// - Sherwani accessories logic
/// - Comprehensive logging
class GarmentSelectionSection extends HookWidget {
  final Set<String> selectedGarmentIds;
  final ValueChanged<Set<String>> onChanged;
  final Map<String, int> quantities;
  final ValueChanged<Map<String, int>> onQuantitiesChanged;

  const GarmentSelectionSection({
    Key? key,
    required this.selectedGarmentIds,
    required this.onChanged,
    required this.quantities,
    required this.onQuantitiesChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    DetailedLogger.ui('GarmentSelectionSection built', metadata: {
      'selectedCount': selectedGarmentIds.length,
      'selectedIds': selectedGarmentIds.toList(),
    });

    final allTypes = useMemoized(
      () => SettingsService.getActiveGarmentTypes(),
      const [],
    );

    final sherwaniAccessories = useState<Set<String>>(<String>{});

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Garments',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Select Garments',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        _buildGarmentChips(context, allTypes, sherwaniAccessories),
        const SizedBox(height: 16),
        _buildQuantityFields(context, allTypes),
      ],
    );
  }

  Widget _buildGarmentChips(
    BuildContext context,
    List<GarmentType> allTypes,
    ValueNotifier<Set<String>> sherwaniAccessories,
  ) {
    final List<Widget> chips = [];

    for (final type in allTypes) {
      final selected = selectedGarmentIds.contains(type.id);
      
      chips.add(
        FilterChip(
          selected: selected,
          label: Text(type.displayName),
          onSelected: (value) => _onGarmentSelected(type, value),
          shape: StadiumBorder(
            side: BorderSide(color: Theme.of(context).colorScheme.outline),
          ),
        ),
      );

      // Add Sherwani accessories if Sherwani is selected
      if (type.name == 'sherwani' && selected) {
        chips.add(
          _buildSherwaniAccessories(context, sherwaniAccessories),
        );
      }
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: chips,
    );
  }

  Widget _buildSherwaniAccessories(
    BuildContext context,
    ValueNotifier<Set<String>> sherwaniAccessories,
  ) {
    final accessories = ['Turban', 'Inner Suit', 'Shawl', 'Shoes', 'Khussa'];
    
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: accessories.map((accessory) {
        final selected = sherwaniAccessories.value.contains(accessory);
        
        return FilterChip(
          label: Text(accessory),
          selected: selected,
          onSelected: (value) {
            final next = Set<String>.from(sherwaniAccessories.value);
            if (value) {
              next.add(accessory);
            } else {
              next.remove(accessory);
            }
            sherwaniAccessories.value = next;
            
            DetailedLogger.ui('Sherwani accessory selected', metadata: {
              'accessory': accessory,
              'selected': value,
            });
          },
        );
      }).toList(),
    );
  }

  Widget _buildQuantityFields(BuildContext context, List<GarmentType> allTypes) {
    final selectedTypes = allTypes.where((type) => 
      selectedGarmentIds.contains(type.id)
    ).toList();

    if (selectedTypes.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quantities',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: selectedTypes.map((type) => 
            _buildQuantityField(context, type)
          ).toList(),
        ),
      ],
    );
  }

  Widget _buildQuantityField(BuildContext context, GarmentType type) {
    final quantity = quantities[type.id] ?? 1;
    
    return SizedBox(
      width: 120,
      child: TextFormField(
        initialValue: quantity.toString(),
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: type.displayName,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 8,
          ),
        ),
        validator: (value) {
          final qty = int.tryParse(value ?? '');
          if (qty == null || qty < 1) {
            return 'Min 1';
          }
          return null;
        },
        onChanged: (value) {
          final qty = int.tryParse(value) ?? 1;
          final nextQuantities = Map<String, int>.from(quantities);
          nextQuantities[type.id] = qty;
          onQuantitiesChanged(nextQuantities);
          
          DetailedLogger.ui('Garment quantity changed', metadata: {
            'garmentType': type.name,
            'quantity': qty,
          });
        },
      ),
    );
  }

  void _onGarmentSelected(GarmentType type, bool selected) {
    final next = Set<String>.from(selectedGarmentIds);
    
    if (selected) {
      next.add(type.id);
      // Initialize quantity if not set
      if (!quantities.containsKey(type.id)) {
        final nextQuantities = Map<String, int>.from(quantities);
        nextQuantities[type.id] = 1;
        onQuantitiesChanged(nextQuantities);
      }
    } else {
      next.remove(type.id);
      // Remove quantity
      final nextQuantities = Map<String, int>.from(quantities);
      nextQuantities.remove(type.id);
      onQuantitiesChanged(nextQuantities);
    }
    
    onChanged(next);
    
    DetailedLogger.ui('Garment selection changed', metadata: {
      'garmentType': type.name,
      'selected': selected,
      'totalSelected': next.length,
    });
  }
}
