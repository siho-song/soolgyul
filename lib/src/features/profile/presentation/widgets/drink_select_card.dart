import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_press_scale.dart';
import '../../data/drink_interest_catalog.dart';

/// A 주종 on its own colour, its bottle rising from the tile's bottom edge;
/// chosen, it is edged in brown and checked.
class DrinkSelectCard extends StatelessWidget {
  const DrinkSelectCard({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final DrinkInterestOption option;
  final bool selected;
  final VoidCallback onTap;

  static const _radius = BorderRadius.all(
    Radius.circular(AppRadii.compactCard),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '${option.label} ${selected ? '선택 해제' : '주종 선택'}',
    excludeSemantics: true,
    onTap: onTap,
    child: AppPressScale(
      builder: (context, onPressedChanged) => Material(
        key: ValueKey<String>('profile-drink-${option.label}'),
        color: switch (option.value) {
          DrinkType.wine => AppColors.lineupWine,
          DrinkType.whisky => AppColors.lineupWhisky,
          DrinkType.sake => AppColors.lineupSake,
          DrinkType.koreanTraditional => AppColors.lineupTraditional,
        },
        borderRadius: _radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onHighlightChanged: onPressedChanged,
          child: Stack(
            children: <Widget>[
              Positioned(
                right: AppSpacing.md,
                bottom: -AppSpacing.s6,
                child: Image.asset(
                  option.picture,
                  width: 56,
                  height: 56,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              Positioned(
                left: AppSpacing.lg,
                top: AppSpacing.md,
                child: Text(option.label, style: AppTextStyles.feedBottleName),
              ),
              if (selected) ...<Widget>[
                const Positioned(
                  left: AppSpacing.s14,
                  bottom: AppSpacing.s10,
                  child: AppIcon(
                    AppIconAsset.checkMark,
                    size: 18,
                    color: AppColors.actionPrimary,
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: _radius,
                      border: Border.all(
                        color: AppColors.actionPrimary,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
