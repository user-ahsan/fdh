import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/core/settings_service.dart';
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/constants/ui_constants.dart';

/// Professional garment selection with tap to increment
///
/// Features:
/// - Tap to select/increment quantity (×1 → ×2 → ×3...)
/// - Shows "Garment ×quantity" on chip
/// - Long press to deselect/remove garment
/// - No quantity pills - just tap to increment!
/// - Sherwani accessories support
/// - Smooth animations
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
                      '$totalGarments',
                      style: UITextStyles.bodySmall(context).copyWith(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontWeight: UIConstants.fontWeightBold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: UIConstants.spacing),
            _buildGarmentChips(context, allTypes, sherwaniAccessories),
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
      final quantity = quantities[type.id] ?? 1;

      chips.add(
        GestureDetector(
          onTap: () => _onGarmentTapped(type, selected),
          onLongPress: selected ? () => _onGarmentLongPress(type) : null,
          child: AnimatedContainer(
            duration: UIConstants.duration,
            padding: const EdgeInsets.symmetric(
              horizontal: UIConstants.spacingMd,
              vertical: UIConstants.spacingSm,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(UIConstants.radiusFull),
              border: Border.all(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
                width: selected
                    ? UIConstants.borderWidthThick
                    : UIConstants.borderWidth,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(
                    Icons.check_circle,
                    size: UIConstants.iconSizeXs,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: UIConstants.spacingXs),
                ],
                Text(
                  selected
                      ? '${type.displayName} ×$quantity'
                      : type.displayName,
                  style: UITextStyles.bodyMedium(context).copyWith(
                    fontWeight: selected
                        ? UIConstants.fontWeightSemiBold
                        : UIConstants.fontWeightNormal,
                    color: selected
                        ? Theme.of(context).colorScheme.onPrimaryContainer
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      if (type.name == 'sherwani' && selected) {
        chips.add(_buildSherwaniAccessories(context, sherwaniAccessories));
      }
    }

    return Wrap(
      spacing: UIConstants.spacingMd,
      runSpacing: UIConstants.spacingMd,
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
      margin: const EdgeInsets.only(top: UIConstants.spacingXs),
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

              return GestureDetector(
                onTap: () {
                  final next = Set<String>.from(sherwaniAccessories.value);
                  if (selected) {
                    next.remove(accessory);
                  } else {
                    next.add(accessory);
                  }
                  sherwaniAccessories.value = next;

                  DetailedLogger.ui(
                    'Sherwani accessory toggled',
                    metadata: {'accessory': accessory, 'selected': !selected},
                  );
                },
                child: AnimatedContainer(
                  duration: UIConstants.durationFast,
                  padding: const EdgeInsets.symmetric(
                    horizontal: UIConstants.spacingMd,
                    vertical: UIConstants.spacingXs,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(UIConstants.radiusFull),
                    border: Border.all(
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
                  child: Text(
                    accessory,
                    style: UITextStyles.bodySmall(context).copyWith(
                      fontWeight: selected
                          ? UIConstants.fontWeightMedium
                          : UIConstants.fontWeightNormal,
                      color: selected
                          ? Theme.of(context).colorScheme.onSecondaryContainer
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  void _onGarmentTapped(GarmentType type, bool currentlySelected) {
    if (!currentlySelected) {
      final next = Set<String>.from(selectedGarmentIds);
      next.add(type.id);

      final nextQuantities = Map<String, int>.from(quantities);
      nextQuantities[type.id] = 1;

      onChanged(next);
      onQuantitiesChanged(nextQuantities);

      DetailedLogger.ui(
        'Garment selected',
        metadata: {'garmentType': type.name, 'quantity': 1},
      );
    } else {
      final currentQuantity = quantities[type.id] ?? 1;
      final nextQuantity = currentQuantity + 1;

      final nextQuantities = Map<String, int>.from(quantities);
      nextQuantities[type.id] = nextQuantity;
      onQuantitiesChanged(nextQuantities);

      DetailedLogger.ui(
        'Quantity incremented',
        metadata: {'garmentType': type.name, 'quantity': nextQuantity},
      );
    }
  }

  void _onGarmentLongPress(GarmentType type) {
    final next = Set<String>.from(selectedGarmentIds);
    next.remove(type.id);

    final nextQuantities = Map<String, int>.from(quantities);
    nextQuantities.remove(type.id);

    onChanged(next);
    onQuantitiesChanged(nextQuantities);

    DetailedLogger.ui(
      'Garment deselected via long press',
      metadata: {'garmentType': type.name, 'remainingSelected': next.length},
    );
  }
}
