import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import 'taste_kind_picture.dart';

/// The 주종 of 내 술 취향, each with its picture; one without a record is
/// drawn faint but opens all the same.
class TasteKindTabs extends StatelessWidget {
  const TasteKindTabs({
    required this.kinds,
    required this.recorded,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<DrinkType> kinds;
  final Set<DrinkType> recorded;
  final DrinkType selected;
  final ValueChanged<DrinkType> onSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.socialX,
        AppSpacing.sm,
        AppSpacing.socialX,
        0,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: constraints.maxWidth - AppSpacing.socialX * 2,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            for (final (index, kind) in kinds.indexed)
              Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : AppSpacing.xs),
                child: _Tab(
                  kind: kind,
                  faint: !recorded.contains(kind),
                  selected: kind == selected,
                  onPressed: () => onSelected(kind),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.kind,
    required this.faint,
    required this.selected,
    required this.onPressed,
  });

  final DrinkType kind;
  final bool faint;
  final bool selected;
  final VoidCallback onPressed;

  static const _picture = 25.0;
  static const _faint = .5;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? kind.ground : AppColors.surfaceCard,
      shape: StadiumBorder(
        side: selected
            ? const BorderSide(color: AppColors.actionPrimary, width: 1.5)
            : const BorderSide(color: AppColors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey<String>('taste-kind:${kind.key}'),
        onTap: onPressed,
        child: SizedBox(
          height: AppSizes.minimumTapTarget,
          child: Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.sm,
              right: AppSpacing.md,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Opacity(
                  opacity: faint ? _faint : 1,
                  child: TasteKindPicture(kind: kind, size: _picture),
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  kind.label,
                  style: AppTextStyles.questionCardTitle.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? AppColors.textPrimary
                        : AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
