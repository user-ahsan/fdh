import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../shared/constants/ui_constants.dart';

class DockTab {
  final IconData icon;
  final String label;
  final bool isCenter;

  const DockTab({
    required this.icon,
    required this.label,
    this.isCenter = false,
  });
}

class BottomDockWidget extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback? onCenterAction;
  final List<DockTab> tabs;

  const BottomDockWidget({
    Key? key,
    required this.selectedIndex,
    required this.onTabSelected,
    this.onCenterAction,
    required this.tabs,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Container(
          margin: const EdgeInsets.symmetric(
            horizontal: UIConstants.spacing,
            vertical: UIConstants.spacing,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(UIConstants.radiusXl),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 12,
                offset: const Offset(0, 4),
                spreadRadius: 0,
              ),
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 6,
                offset: const Offset(0, 2),
                spreadRadius: 0,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(UIConstants.radiusXl),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final centerTabIndex = tabs.indexWhere((tab) => tab.isCenter);
                final sideTabWidth = constraints.maxWidth / tabs.length;
                final pillWidth = sideTabWidth * 0.7;

                // Calculate pill offset for side tabs only
                double pillOffset = 0;
                if (selectedIndex < centerTabIndex) {
                  pillOffset =
                      selectedIndex * sideTabWidth +
                      (sideTabWidth - pillWidth) / 2;
                } else if (selectedIndex > centerTabIndex) {
                  pillOffset =
                      (selectedIndex - 1) * sideTabWidth +
                      (sideTabWidth - pillWidth) / 2;
                }

                return Stack(
                  children: [
                    // Animated pill indicator (only for side tabs)
                    if (selectedIndex != centerTabIndex)
                      AnimatedPositioned(
                        duration: UIConstants.duration,
                        curve: Curves.easeInOut,
                        top: UIConstants.spacingSm,
                        left: pillOffset,
                        child: Container(
                          width: pillWidth,
                          height: 3,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(
                              UIConstants.radiusFull,
                            ),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: UIConstants.spacingMd,
                        horizontal: UIConstants.spacingXs,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: List.generate(
                          tabs.length,
                          (index) => Expanded(
                            child: _buildTab(
                              context,
                              tabs[index],
                              index,
                              selectedIndex == index,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTab(
    BuildContext context,
    DockTab tab,
    int index,
    bool isSelected,
  ) {
    final colorScheme = Theme.of(context).colorScheme;

    if (tab.isCenter) {
      // Center action button styling
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onCenterAction?.call();
          },
          borderRadius: BorderRadius.circular(UIConstants.radiusFull),
          child: Container(
            padding: const EdgeInsets.symmetric(
              vertical: UIConstants.spacingSm,
              horizontal: UIConstants.spacingXs,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: UIConstants.iconSizeLg,
                  height: UIConstants.iconSizeLg,
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: colorScheme.primary.withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    tab.icon,
                    size: UIConstants.iconSize,
                    color: colorScheme.onPrimary,
                  ),
                ),
                const SizedBox(height: UIConstants.spacingXs),
                Text(
                  tab.label,
                  style: TextStyle(
                    fontSize: UIConstants.fontSizeSm,
                    fontWeight: UIConstants.fontWeightSemiBold,
                    color: colorScheme.primary,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );
    } else {
      // Regular tab styling
      final color = isSelected
          ? colorScheme.primary
          : colorScheme.onSurfaceVariant.withOpacity(0.6);

      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTabSelected(index);
          },
          borderRadius: BorderRadius.circular(UIConstants.radiusLg),
          child: Container(
            padding: const EdgeInsets.symmetric(
              vertical: UIConstants.spacingSm,
              horizontal: UIConstants.spacingXs,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(tab.icon, size: UIConstants.iconSize, color: color),
                const SizedBox(height: UIConstants.spacingXs),
                Text(
                  tab.label,
                  style: TextStyle(
                    fontSize: UIConstants.fontSizeSm,
                    fontWeight: isSelected
                        ? UIConstants.fontWeightSemiBold
                        : UIConstants.fontWeightMedium,
                    color: color,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );
    }
  }
}
