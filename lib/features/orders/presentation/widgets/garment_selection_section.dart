import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/constants/ui_constants.dart';

/// Garment selection section with chip-based selection
///
/// Features:
/// - Chip-based garment type selection
/// - Quantity per garment type
/// - No measurements (order-level only)
/// - Clean, modern chip UI
/// - Sherwani accessories logic
/// - Comprehensive logging
/// - Professional card design with summary badge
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
    DetailedLogger.ui(
      'GarmentSelectionSection built',
      metadata: {
        'selectedCount': selectedGarmentIds.length,
        'selectedIds': selectedGarmentIds.toList(),
      },
    );

    final allTypes = useMemoized(
      () => SettingsService.getActiveGarmentTypes(),
      const [],
    );

    final sherwaniAccessories = useState<Set<String>>(<String>{});

    final totalGarments = quantities.values.fold<int>(
      0,
      (sum, qty) => sum + qty,
    );

    return Card(
      elevation: UIConstants.elevationSm,
      shape: RoundedRectangleBorder(borderRadius: UIConstants.cardBorderRadius),
      child: Padding(
        padding: UIConstants.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(UIConstants.spacingSm),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(UIConstants.radius),
                  ),
                  child: Icon(
                    Icons.checkroom,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: UIConstants.spacingMd),
                Text('Garments', style: UITextStyles.sectionHeader(context)),
                const Spacer(),
                if (selectedGarmentIds.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: UIConstants.spacingMd,
                      vertical: UIConstants.spacingXs,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(
                        UIConstants.radiusFull,
                      ),
                    ),
                    child: Text(
                      '$totalGarments item${totalGarments != 1 ? 's' : ''}',
                      style: UITextStyles.bodySmall(context).copyWith(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontWeight: UIConstants.fontWeightSemiBold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            Text(
              'Select Garments',
              style: UITextStyles.bodyMedium(
                context,
              ).copyWith(fontWeight: UIConstants.fontWeightSemiBold),
            ),
            const SizedBox(height: UIConstants.spacingSm),
            _buildGarmentChips(context, allTypes, sherwaniAccessories),
            if (selectedGarmentIds.isNotEmpty) ...[
              const SizedBox(height: UIConstants.spacing),
              _buildQuantityFields(context, allTypes),
            ],
          ],
        ),
      ),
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
          label: Text(
            type.displayName,
            style: UITextStyles.bodyMedium(context).copyWith(
              fontWeight: selected
                  ? UIConstants.fontWeightSemiBold
                  : UIConstants.fontWeightNormal,
            ),
          ),
          onSelected: (value) => _onGarmentSelected(type, value),
          selectedColor: Theme.of(context).colorScheme.primaryContainer,
          checkmarkColor: Theme.of(context).colorScheme.primary,
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(UIConstants.radiusFull),
            side: BorderSide(
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outline,
              width: selected
                  ? UIConstants.borderWidthThick
                  : UIConstants.borderWidth,
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: UIConstants.spacingMd,
            vertical: UIConstants.spacingSm,
          ),
          elevation: selected
              ? UIConstants.elevationXs
              : UIConstants.elevationNone,
        ),
      );

      // Add Sherwani accessories if Sherwani is selected
      if (type.name == 'sherwani' && selected) {
        chips.add(_buildSherwaniAccessories(context, sherwaniAccessories));
      }
    }

    return Wrap(
      spacing: UIConstants.spacingSm,
      runSpacing: UIConstants.spacingSm,
      children: chips,
    );
  }

  Widget _buildSherwaniAccessories(
    BuildContext context,
    ValueNotifier<Set<String>> sherwaniAccessories,
  ) {
    final accessories = ['Turban', 'Inner Suit', 'Shawl', 'Shoes', 'Khussa'];

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: UIConstants.spacingSm),
      padding: UIConstants.paddingMd,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
        borderRadius: BorderRadius.circular(UIConstants.radius),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: UIConstants.borderWidthThin,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.add_circle_outline,
                size: UIConstants.iconSizeXs,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: UIConstants.spacingXs),
              Text(
                'Sherwani Accessories',
                style: UITextStyles.bodySmall(context).copyWith(
                  fontWeight: UIConstants.fontWeightSemiBold,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.spacingSm),
          Wrap(
            spacing: UIConstants.spacingXs,
            runSpacing: UIConstants.spacingXs,
            children: accessories.map((accessory) {
              final selected = sherwaniAccessories.value.contains(accessory);

              return FilterChip(
                label: Text(
                  accessory,
                  style: UITextStyles.bodySmall(context).copyWith(
                    fontWeight: selected
                        ? UIConstants.fontWeightMedium
                        : UIConstants.fontWeightNormal,
                  ),
                ),
                selected: selected,
                selectedColor: Theme.of(context).colorScheme.secondaryContainer,
                checkmarkColor: Theme.of(context).colorScheme.secondary,
                backgroundColor: Theme.of(context).colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(UIConstants.radiusFull),
                  side: BorderSide(
                    color: selected
                        ? Theme.of(context).colorScheme.secondary
                        : Theme.of(
                            context,
                          ).colorScheme.outline.withOpacity(0.5),
                    width: selected
                        ? UIConstants.borderWidth
                        : UIConstants.borderWidthThin,
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: UIConstants.spacingMd,
                  vertical: UIConstants.spacingXs,
                ),
                onSelected: (value) {
                  final next = Set<String>.from(sherwaniAccessories.value);
                  if (value) {
                    next.add(accessory);
                  } else {
                    next.remove(accessory);
                  }
                  sherwaniAccessories.value = next;

                  DetailedLogger.ui(
                    'Sherwani accessory selected',
                    metadata: {'accessory': accessory, 'selected': value},
                  );
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildQuantityFields(
    BuildContext context,
    List<GarmentType> allTypes,
  ) {
    final selectedTypes = allTypes
        .where((type) => selectedGarmentIds.contains(type.id))
        .toList();

    if (selectedTypes.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: UIConstants.paddingMd,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.3),
        borderRadius: BorderRadius.circular(UIConstants.radius),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: UIConstants.borderWidthThin,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quantities',
            style: UITextStyles.bodyMedium(
              context,
            ).copyWith(fontWeight: UIConstants.fontWeightSemiBold),
          ),
          const SizedBox(height: UIConstants.spacingMd),
          Wrap(
            spacing: UIConstants.spacingMd,
            runSpacing: UIConstants.spacingMd,
            children: selectedTypes
                .map((type) => _buildQuantityField(context, type))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildQuantityField(BuildContext context, GarmentType type) {
    final quantity = quantities[type.id] ?? 1;

    return Container(
      constraints: const BoxConstraints(minWidth: 140),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(UIConstants.radius),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline,
          width: UIConstants.borderWidthThin,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              UIConstants.spacingMd,
              UIConstants.spacingSm,
              UIConstants.spacingMd,
              UIConstants.spacingXs,
            ),
            child: Text(
              type.displayName,
              style: UITextStyles.bodySmall(context).copyWith(
                fontWeight: UIConstants.fontWeightMedium,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: quantity > 1
                    ? () {
                        final nextQuantities = Map<String, int>.from(
                          quantities,
                        );
                        nextQuantities[type.id] = quantity - 1;
                        onQuantitiesChanged(nextQuantities);

                        DetailedLogger.ui(
                          'Garment quantity decreased',
                          metadata: {
                            'garmentType': type.name,
                            'quantity': quantity - 1,
                          },
                        );
                      }
                    : null,
                child: Container(
                  width: UIConstants.minTouchTarget,
                  height: UIConstants.minTouchTarget,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                        width: UIConstants.borderWidthThin,
                      ),
                    ),
                  ),
                  child: Icon(
                    Icons.remove,
                    size: UIConstants.iconSizeSm,
                    color: quantity > 1
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  height: UIConstants.minTouchTarget,
                  alignment: Alignment.center,
                  child: Text(
                    quantity.toString(),
                    style: UITextStyles.bodyMedium(context).copyWith(
                      fontWeight: UIConstants.fontWeightBold,
                      fontSize: UIConstants.fontSizeLg,
                    ),
                  ),
                ),
              ),
              InkWell(
                onTap: () {
                  final nextQuantities = Map<String, int>.from(quantities);
                  nextQuantities[type.id] = quantity + 1;
                  onQuantitiesChanged(nextQuantities);

                  DetailedLogger.ui(
                    'Garment quantity increased',
                    metadata: {
                      'garmentType': type.name,
                      'quantity': quantity + 1,
                    },
                  );
                },
                child: Container(
                  width: UIConstants.minTouchTarget,
                  height: UIConstants.minTouchTarget,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                        width: UIConstants.borderWidthThin,
                      ),
                    ),
                  ),
                  child: Icon(
                    Icons.add,
                    size: UIConstants.iconSizeSm,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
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

    DetailedLogger.ui(
      'Garment selection changed',
      metadata: {
        'garmentType': type.name,
        'selected': selected,
        'totalSelected': next.length,
      },
    );
  }
}
