import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/kept_text.dart';
import 'drink_result_photo.dart';

/// The white card a list of drinks lies on, its rows parted by their own
/// room and no lines.
class DrinkListCard extends StatelessWidget {
  const DrinkListCard({required this.children, super.key});

  static const decoration = BoxDecoration(
    color: AppColors.surfaceCard,
    borderRadius: BorderRadius.all(Radius.circular(AppRadii.listCard)),
    border: Border.fromBorderSide(BorderSide(color: AppColors.borderSubtle)),
    boxShadow: AppShadows.card,
  );
  static const padding = EdgeInsets.all(AppSpacing.sm);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: decoration,
    padding: padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// One drink of a [DrinkListCard]: its photo or its 주종's picture, the
/// name on as many lines as it takes, and one line of facts.
class DrinkListRow extends StatelessWidget {
  const DrinkListRow({
    required this.name,
    required this.facts,
    required this.photoUrl,
    required this.kind,
    required this.onTap,
    this.selected = false,
    this.trailing,
    this.footer,
    super.key,
  });

  final String name;
  final String facts;
  final String? photoUrl;

  /// The 주종 whose picture stands in for a missing photo.
  final DrinkType? kind;
  final VoidCallback onTap;

  /// Edges the row in brown, and checks it when it has no [trailing].
  final bool selected;
  final Widget? trailing;

  /// Under the row, inside its edge.
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Material(
      color: selected ? AppColors.selectedSoft : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.compactCard),
        side: selected
            ? const BorderSide(color: AppColors.actionPrimary, width: 1.5)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Taking focus here would hand it back to the search field once
          // the page comes back.
          InkWell(
            canRequestFocus: false,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s10,
                vertical: 11,
              ),
              child: Row(
                children: <Widget>[
                  DrinkResultPhoto.tile(url: photoUrl, kind: kind),
                  const SizedBox(width: AppSpacing.s14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        KeptText(name, style: AppTextStyles.drinkListName),
                        if (facts.isNotEmpty) ...<Widget>[
                          const SizedBox(height: AppSpacing.xxs),
                          Text(facts, style: AppTextStyles.drinkListFacts),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null || selected) ...<Widget>[
                    const SizedBox(width: AppSpacing.sm),
                    trailing ?? const _SelectedMark(),
                  ],
                ],
              ),
            ),
          ),
          if (footer case final footer?)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s10,
                0,
                AppSpacing.s10,
                AppSpacing.md,
              ),
              child: Align(alignment: Alignment.centerLeft, child: footer),
            ),
        ],
      ),
    ),
  );
}

class _SelectedMark extends StatelessWidget {
  const _SelectedMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: AppColors.actionPrimary,
    ),
    child: const Center(
      child: AppIcon(
        AppIconAsset.checkMark,
        size: AppSizes.iconXs,
        color: AppColors.textOnPrimary,
      ),
    ),
  );
}
