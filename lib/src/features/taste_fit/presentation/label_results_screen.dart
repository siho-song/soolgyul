import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_paper.dart';
import '../../catalog/data/catalog_drink.dart';
import '../data/taste_fit_verdict.dart';
import 'widgets/taste_fit_badge.dart';

const String labelResultsMoreLabel = '더 찍기';
const String labelResultsSearchLabel = '검색';
const String labelResultsRankTitle = '잘 맞는 술 순위';

/// Under the title of the ranking: what it leaves out.
const String labelResultsRankNote = '주종의 기록이 없거나 찾지 못한 상품들을 제외한 기록이에요.';

/// When drinks were found but none of a kind the member has recorded.
const String labelResultsUnjudgedTitle = '판정할 수 있는 술이 없어요';
const String labelResultsUnjudgedNote = '기록한 적 있는 주종의 술만 판정할 수 있어요.';

/// Under the count while some bottles' answers are still out.
String labelResultsCheckingNote(int bottles) => '$bottles병은 아직 확인하고 있어요.';
const String labelResultsCheckingTitle = '술을 확인하고 있어요';
const String labelResultsCheckingWait = '조금만 기다려 주세요.';
const String labelResultsNoneTitle = '술을 찾지 못했어요';
const String labelResultsNoneNote = '라벨이 잘 보이게 가까이에서 다시 찍거나\n이름으로 검색해 보세요.';

/// [finds] best fit first, each with its face; drinks of one face keep the
/// order they are in. A drink without a face is left out.
List<(CatalogDrink, TasteFitBadge)> labelFindsRanked(
  List<CatalogDrink> finds,
  TasteFitResponse? fit,
) {
  if (fit == null || !fit.hasCards) {
    return const <(CatalogDrink, TasteFitBadge)>[];
  }
  final faced = <(int, CatalogDrink, TasteFitBadge)>[
    for (final (index, drink) in finds.indexed)
      if (fit.verdictFor(drink.id)?.badge case final badge?
          when badge != TasteFitBadge.noInfo)
        (index, drink, badge),
  ];
  faced.sort((a, b) {
    final byFit = a.$3.index.compareTo(b.$3.index);
    return byFit != 0 ? byFit : a.$1.compareTo(b.$1);
  });
  return <(CatalogDrink, TasteFitBadge)>[
    for (final (_, drink, badge) in faced) (drink, badge),
  ];
}

/// The drinks the photos showed, on a screen of their own: only the ones
/// with a fit face, ranked best first, under a line that says what is left
/// out (drinks of a kind the reader has not recorded, and names no drink
/// was found for). 더 찍기 and 검색 stand at the top left and the ✕ that
/// closes the finds at the top right; a list opened again ([closeAsBack])
/// has only a back arrow at the top left. A row opens the drink's fit page.
class LabelResultsScreen extends StatelessWidget {
  const LabelResultsScreen({
    required this.finds,
    required this.fit,
    required this.onClose,
    required this.onSelect,
    this.onMore,
    this.onSearch,
    this.closeAsBack = false,
    this.checking = 0,
    this.moreLabel = labelResultsMoreLabel,
    this.moreIcon = AppIconAsset.camera,
    this.noneNote = labelResultsNoneNote,
    super.key,
  });

  /// The chip that adds more photos.
  final String moreLabel;
  final AppIconAsset moreIcon;

  /// What to do when nothing was found.
  final String noneNote;

  /// The bottles whose answer is still out; they join the list, or drop
  /// from this count, as their answers come.
  final int checking;

  /// In the order found.
  final List<CatalogDrink> finds;
  final TasteFitResponse? fit;

  /// `null` hides the chip: a judgment opened again from 최근 판정한 술
  /// takes no more photos and no name search.
  final VoidCallback? onMore;
  final VoidCallback? onSearch;
  final VoidCallback onClose;

  /// [onClose] is a back arrow at the top left instead of the ✕.
  final bool closeAsBack;
  final ValueChanged<CatalogDrink> onSelect;

  @override
  Widget build(BuildContext context) {
    final ranked = labelFindsRanked(finds, fit);
    return AppPaperScaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: 48,
              child: Row(
                children: <Widget>[
                  if (closeAsBack) ...<Widget>[
                    const SizedBox(width: AppSpacing.sm),
                    AppIconButton(
                      key: const ValueKey<String>('label-results-back'),
                      tooltip: '이전 화면으로 이동',
                      onPressed: onClose,
                      child: const AppIcon(
                        AppIconAsset.previous,
                        size: AppSizes.iconLg,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ] else
                    const SizedBox(width: AppSpacing.sheetX),
                  if (onMore case final more?) ...<Widget>[
                    AppChip(
                      key: const ValueKey<String>('label-results-more'),
                      label: moreLabel,
                      leadingIcon: moreIcon,
                      variant: AppChipVariant.outline,
                      tone: AppChipTone.neutral,
                      onPressed: more,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  if (onSearch case final search?)
                    AppChip(
                      key: const ValueKey<String>('label-results-search'),
                      label: labelResultsSearchLabel,
                      leadingIcon: AppIconAsset.search,
                      variant: AppChipVariant.outline,
                      tone: AppChipTone.neutral,
                      onPressed: search,
                    ),
                  const Spacer(),
                  if (!closeAsBack) ...<Widget>[
                    AppIconButton(
                      key: const ValueKey<String>('label-results-close'),
                      tooltip: '닫기',
                      onPressed: onClose,
                      child: const AppIcon(
                        AppIconAsset.close,
                        size: AppSizes.iconLg,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ranked.isEmpty
                  ? _NothingFound(
                      checking: checking > 0,
                      title: finds.isEmpty
                          ? labelResultsNoneTitle
                          : labelResultsUnjudgedTitle,
                      note: finds.isEmpty ? noneNote : labelResultsUnjudgedNote,
                    )
                  : ListView(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.sheetX,
                        AppSpacing.xxl,
                        AppSpacing.sheetX,
                        AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: <Widget>[
                        const Text(
                          labelResultsRankTitle,
                          style: AppTextStyles.sheetTitle,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        const Text(
                          labelResultsRankNote,
                          key: ValueKey<String>('label-results-note'),
                          style: AppTextStyles.sheetBody,
                        ),
                        if (checking > 0) ...<Widget>[
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            key: const ValueKey<String>(
                              'label-results-checking',
                            ),
                            children: <Widget>[
                              const _Checking(),
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                labelResultsCheckingNote(checking),
                                style: AppTextStyles.sheetBody,
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: AppSpacing.lg),
                        _Rows(
                          key: const ValueKey<String>('label-results-ranked'),
                          rows: <_FindRow>[
                            for (final (index, (drink, badge))
                                in ranked.indexed)
                              _FindRow(
                                drink: drink,
                                // One find has nothing to be placed among.
                                place: ranked.length > 1 ? index + 1 : null,
                                badge: badge,
                                onTap: () => onSelect(drink),
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The page when the photos gave no drink: what happened and what to do,
/// with 더 찍기 and 검색 in the header above it.
class _NothingFound extends StatelessWidget {
  const _NothingFound({
    required this.checking,
    required this.title,
    required this.note,
  });

  /// Whether some bottles' answers are still out.
  final bool checking;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.sheetX,
      0,
      AppSpacing.sheetX,
      AppSpacing.massive,
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (checking) ...const <Widget>[
          Center(child: _Checking()),
          SizedBox(height: AppSpacing.md),
        ],
        Text(
          checking ? labelResultsCheckingTitle : title,
          textAlign: TextAlign.center,
          style: AppTextStyles.sheetTitle,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          checking ? labelResultsCheckingWait : note,
          textAlign: TextAlign.center,
          style: AppTextStyles.sheetBody,
        ),
      ],
    ),
  );
}

/// The small turning ring beside what is still being checked.
class _Checking extends StatelessWidget {
  const _Checking();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 14,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: AppColors.textSecondary,
    ),
  );
}

/// Rows on the page with no box, a thin line between them, running to the
/// page's sides as search results do.
class _Rows extends StatelessWidget {
  const _Rows({required this.rows, super.key});

  final List<_FindRow> rows;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (final (index, row) in rows.indexed) ...<Widget>[
        if (index != 0) const Divider(height: 1, color: AppColors.borderSubtle),
        row,
      ],
    ],
  );
}

/// One find: its place among the ranked, then name and kind · strength,
/// then the face. The best of the finds wears its 1 on the app's wine when
/// its face is the smile.
class _FindRow extends StatelessWidget {
  const _FindRow({
    required this.drink,
    required this.place,
    required this.badge,
    required this.onTap,
  });

  final CatalogDrink drink;
  final int? place;
  final TasteFitBadge? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final facts = <String>[?drink.styleLabel, ?drink.abvLabel].join(' · ');
    final place = this.place;
    final badge = this.badge;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey<String>('label-find:${drink.id}'),
        canRequestFocus: false,
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Row(
            children: <Widget>[
              if (place != null) ...<Widget>[
                _Place(place, best: place == 1 && badge == TasteFitBadge.star),
                const SizedBox(width: AppSpacing.s10),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      drink.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.menuItemTitle,
                    ),
                    if (facts.isNotEmpty)
                      Text(
                        facts,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (badge != null) TasteFitRowBadge(badge),
            ],
          ),
        ),
      ),
    );
  }
}

/// A find's place among the ranked finds, at the left of its row.
class _Place extends StatelessWidget {
  const _Place(this.place, {required this.best});

  final int place;
  final bool best;

  static const _width = 20.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _width,
      child: Center(
        child: best
            ? Container(
                width: _width,
                height: _width,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.actionPrimary,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$place',
                  style: AppTextStyles.labelSmall.copyWith(color: Colors.white),
                ),
              )
            : Text('$place', style: AppTextStyles.bodyLarge),
      ),
    );
  }
}
