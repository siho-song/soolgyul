import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_filter_chip.dart';
import '../../../../widgets/app_tap_slop.dart';

/// Every 주종 in the order a search's chips list them after 전체: the
/// member's 관심 주종 first, in their order, then the rest in the catalog's
/// order.
List<DrinkType> drinkKindsInterestsFirst(Iterable<DrinkType> interests) {
  final first = <DrinkType>{...interests};
  return <DrinkType>[
    ...first,
    for (final kind in DrinkType.values)
      if (!first.contains(kind)) kind,
  ];
}

/// 전체 and one chip for each 주종 under a search field; the chosen one keeps
/// the 자주 찾는 술 and the search's answers to that 주종, 전체 (null) to
/// none. A search starts on 전체.
class DrinkKindTabs extends StatelessWidget {
  const DrinkKindTabs({
    required this.kinds,
    required this.selected,
    required this.onSelected,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  /// In the order shown ([drinkKindsInterestsFirst]).
  final List<DrinkType> kinds;

  /// null for 전체.
  final DrinkType? selected;
  final ValueChanged<DrinkType?> onSelected;

  /// Around the chips inside the row's scroll.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => AppTapSlop(
    slop: AppFilterChip.rowTapSlop,
    along: Axis.horizontal,
    child: SingleChildScrollView(
      key: const ValueKey<String>('drink-kind-tabs'),
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: <Widget>[
          for (final (index, kind) in <DrinkType?>[
            null,
            ...kinds,
          ].indexed) ...<Widget>[
            if (index > 0) const SizedBox(width: AppSpacing.sm),
            AppFilterChip(
              key: ValueKey<String>('drink-kind-${kind?.key ?? 'all'}'),
              label: kind?.label ?? '전체',
              selected: kind == selected,
              filled: true,
              // The chosen chip stays chosen when tapped again.
              onPressed: () {
                if (kind != selected) onSelected(kind);
              },
            ),
          ],
        ],
      ),
    ),
  );
}
