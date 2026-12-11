import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_segments.dart';
import '../../catalog/data/catalog_drink.dart';
import '../data/fit_judgments.dart';
import '../data/taste_fit_verdict.dart';
import 'widgets/taste_fit_badge.dart';

const String labelResultsMoreLabel = '더 찍기';
const String labelResultsSearchLabel = '검색';

/// The buttons under the line of a page that found nothing.
const String labelResultsRetakeLabel = '다시 찍기';
const String labelResultsSearchByNameLabel = '이름으로 검색';
const String labelResultsRankTitle = '잘 맞는 술 순위';

/// Under the title of the ranking: what it leaves out.
const String labelResultsRankNote = '찾지 못했거나 기록한 적 없는 주종의 술은\n빼고 보여 드려요.';

/// When drinks were found but none of a kind the member has recorded.
const String labelResultsUnjudgedTitle = '판정할 수 있는 술이 없어요';
const String labelResultsUnjudgedNote = '기록한 적 있는 주종의 술만 판정할 수 있어요.';

/// The finds under three tabs ([LabelResultsScreen.tabbed]). A tab has no
/// title: one line under the tabs says what it holds.
const String labelResultsRankNoteGrouped = '취향에 맞는 순으로 모았어요.';
// One line does not hold the next two on a phone: broken after 주종이라,
// with no comma there since the line ends.
const String labelResultsGuessNote = '아직 기록이 없는 주종이라\n다른 술 취향을 바탕으로 뽑아봤어요.';
const String labelResultsNoGroundNote = '아직 기록이 없는 주종이라\n지금 정보만으로는 확인할 수 없어요.';

/// What an empty tab says.
const String labelResultsNoJudgedNote = '확인된 술이 없어요.';
const String labelResultsNoGuessedNote = '추측해 본 술이 없어요.';
const String labelResultsNoUnjudgedNote = '확인하지 못한 술이 없어요.';

/// A tab of the finds: judged from the member's records of the drink's own
/// kind, guessed from their records of other kinds, or neither.
enum LabelResultsGroup {
  judged('확인'),
  guessed('추측'),
  unjudged('미확인');

  const LabelResultsGroup(this.tab);
  final String tab;
}

/// Under the count while some bottles' answers are still out.
String labelResultsCheckingNote(int bottles) => '$bottles병은 아직 확인하고 있어요.';
const String labelResultsCheckingTitle = '술을 확인하고 있어요';
const String labelResultsCheckingWait = '조금만 기다려 주세요.';
const String labelResultsNoneTitle = '술을 찾지 못했어요';

/// The camera's page when a label was read and the catalog does not carry
/// its drink yet.
const String labelResultsPreparingTitle = '아직 준비 중인 제품이에요';
const String labelResultsPreparingNote = '금방 채워 넣을게요.';

/// The camera's page when no photo gave any words to look for.
const String labelResultsUnreadTitle = '라벨을 인식하지 못했어요';
const String labelResultsUnreadNote = '술 이름이 있는 앞면 라벨이 보이게 다시 찍어 주세요.';
const String labelResultsNoneNote = '술 이름이 있는 앞면 라벨이 보이게 다시 찍거나\n이름으로 검색해 보세요.';

/// The drinks the photos showed, on a screen of their own: only the ones
/// with a fit face, ranked best first, under a line that says what is left
/// out (drinks of a kind the reader has not recorded, and names no drink
/// was found for). 더 찍기 and 검색 stand at the top left and the ✕ that
/// closes the finds at the top right; a list opened again ([closeAsBack])
/// has only a back arrow at the top left. A page that found nothing has
/// them as buttons under its line instead, the header keeping only the way
/// out. A row opens the drink's fit page.
class LabelResultsScreen extends StatelessWidget {
  const LabelResultsScreen({
    required this.rows,
    required this.leftOut,
    required this.onClose,
    required this.onSelect,
    this.onMore,
    this.onSearch,
    this.closeAsBack = false,
    this.checking = 0,
    this.moreLabel = labelResultsMoreLabel,
    this.moreIcon = AppIconAsset.camera,
    this.retakeLabel = labelResultsRetakeLabel,
    this.noneTitle = labelResultsNoneTitle,
    this.noneNote = labelResultsNoneNote,
    this.failure,
    this.guessRows = const <FitListRowView>[],
    this.unjudgedRows,
    this.tabbed = false,
    this.tabs = true,
    this.firstTab,
    this.title,
    super.key,
  });

  /// What the list is, beside the back arrow; `null` for the finds of a
  /// photo, which need no name.
  final String? title;

  /// The finds under tabs: [rows] under 확인, [guessRows] (guessed from
  /// records of other kinds, the likeliest fit first) under 추측, both
  /// placed in their order, and [unjudgedRows] (no verdict and no guess)
  /// under 미확인. Without it the page lists [rows] alone.
  final bool tabbed;

  /// A [tabbed] page without its tabs: the groups that have a drink one
  /// after another in one list, each under its line.
  final bool tabs;
  final List<FitListRowView> guessRows;

  /// `null` for a list that leaves no drink unjudged: it has no 미확인 tab.
  final List<FitListRowView>? unjudgedRows;

  /// The tab a tabbed page opens on; null opens the first that has a drink.
  final LabelResultsGroup? firstTab;

  /// Stands in the page's place when the fits could not be asked, with
  /// its retry; `null` while there is no such failure.
  final Widget? failure;

  /// The chip that adds more photos.
  final String moreLabel;
  final AppIconAsset moreIcon;

  /// [onMore] as the button of a page that found nothing.
  final String retakeLabel;

  /// What to do when nothing was found.
  final String noneTitle;
  final String noneNote;

  /// The bottles whose answer is still out; they join the list, or drop
  /// from this count, as their answers come.
  final int checking;

  /// The drinks with a face, in the server's order: the best fit first.
  final List<FitListRowView> rows;

  /// Drinks were found that [rows] leave out.
  final bool leftOut;

  /// `null` hides the chip. A judgment opened again ([closeAsBack]) shows
  /// neither chip, since it takes no more photos and no name search into
  /// its list; when it found nothing they are the buttons that start anew.
  final VoidCallback? onMore;
  final VoidCallback? onSearch;
  final VoidCallback onClose;

  /// [onClose] is a back arrow at the top left instead of the ✕.
  final bool closeAsBack;
  final ValueChanged<FitListRowView> onSelect;

  /// No drink at all to list, and no failure standing in their place.
  bool get _foundNothing =>
      failure == null &&
      rows.isEmpty &&
      (!tabbed || (guessRows.isEmpty && (unjudgedRows?.isEmpty ?? true)));

  @override
  Widget build(BuildContext context) {
    // A page that found nothing has the ways on under its line.
    final chips = !closeAsBack && !_foundNothing;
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
                  if (onMore case final more? when chips) ...<Widget>[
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
                  if (onSearch case final search? when chips)
                    AppChip(
                      key: const ValueKey<String>('label-results-search'),
                      label: labelResultsSearchLabel,
                      leadingIcon: AppIconAsset.search,
                      variant: AppChipVariant.outline,
                      tone: AppChipTone.neutral,
                      onPressed: search,
                    ),
                  if (title case final title?)
                    Expanded(
                      child: Text(
                        title,
                        key: const ValueKey<String>('label-results-title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.appHeaderTitle,
                      ),
                    )
                  else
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
            // With no drink at all there is nothing to put under tabs: the
            // page says what happened, as it does today.
            if (tabbed &&
                (rows.isNotEmpty ||
                    guessRows.isNotEmpty ||
                    (unjudgedRows?.isNotEmpty ?? false)))
              Expanded(
                child: _Tabs(
                  tabs: tabs,
                  checking: checking,
                  firstTab: firstTab,
                  groups: <LabelResultsGroup, List<FitListRowView>>{
                    LabelResultsGroup.judged: rows,
                    LabelResultsGroup.guessed: guessRows,
                    LabelResultsGroup.unjudged: ?unjudgedRows,
                  },
                  onSelect: onSelect,
                ),
              )
            else
              Expanded(
                child: rows.isEmpty && failure != null
                    ? Center(child: failure)
                    : rows.isEmpty
                    ? _NothingFound(
                        checking: checking > 0,
                        title: leftOut ? labelResultsUnjudgedTitle : noneTitle,
                        note: leftOut ? labelResultsUnjudgedNote : noneNote,
                        retakeLabel: retakeLabel,
                        retakeIcon: moreIcon,
                        onRetake: onMore,
                        onSearch: onSearch,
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
                              for (final (index, row) in rows.indexed)
                                _FindRow(
                                  drink: row.drink,
                                  // One find has nothing to be placed among.
                                  place: rows.length > 1 ? index + 1 : null,
                                  badge: row.verdict.badge,
                                  onTap: () => onSelect(row),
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
/// with the buttons that do it under the line once nothing is still being
/// checked.
class _NothingFound extends StatelessWidget {
  const _NothingFound({
    required this.checking,
    required this.title,
    required this.note,
    required this.retakeLabel,
    required this.retakeIcon,
    required this.onRetake,
    required this.onSearch,
  });

  /// Whether some bottles' answers are still out.
  final bool checking;
  final String title;
  final String note;
  final String retakeLabel;
  final AppIconAsset retakeIcon;
  final VoidCallback? onRetake;
  final VoidCallback? onSearch;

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
        if (!checking && (onRetake != null || onSearch != null))
          const SizedBox(height: AppSpacing.xxl),
        if (onRetake case final retake? when !checking)
          AppButton(
            key: const ValueKey<String>('label-results-none-retake'),
            label: retakeLabel,
            leadingIcon: retakeIcon,
            onPressed: retake,
          ),
        if (onRetake != null && onSearch != null && !checking)
          const SizedBox(height: AppSpacing.sm),
        if (onSearch case final search? when !checking)
          AppButton(
            key: const ValueKey<String>('label-results-none-search'),
            label: labelResultsSearchByNameLabel,
            leadingIcon: AppIconAsset.search,
            variant: AppButtonVariant.secondary,
            onPressed: search,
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

/// The finds under the tabs of their [groups], each with its count; the
/// tabs always stand, and one without a drink says so. Without [tabs], the
/// groups that have a drink stand one after another.
class _Tabs extends StatefulWidget {
  const _Tabs({
    required this.groups,
    required this.onSelect,
    required this.checking,
    required this.tabs,
    this.firstTab,
  });

  final bool tabs;

  /// The photos whose answer is still out.
  final int checking;
  final Map<LabelResultsGroup, List<FitListRowView>> groups;
  final LabelResultsGroup? firstTab;
  final ValueChanged<FitListRowView> onSelect;

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  /// The page opens on the first tab that has a drink.
  late LabelResultsGroup _tab =
      widget.firstTab ??
      widget.groups.entries
          .firstWhere(
            (entry) => entry.value.isNotEmpty,
            orElse: () => widget.groups.entries.first,
          )
          .key;

  static String _emptyOf(LabelResultsGroup group) => switch (group) {
    LabelResultsGroup.judged => labelResultsNoJudgedNote,
    LabelResultsGroup.guessed => labelResultsNoGuessedNote,
    LabelResultsGroup.unjudged => labelResultsNoUnjudgedNote,
  };

  static String _noteOf(LabelResultsGroup group) => switch (group) {
    LabelResultsGroup.judged => labelResultsRankNoteGrouped,
    LabelResultsGroup.guessed => labelResultsGuessNote,
    LabelResultsGroup.unjudged => labelResultsNoGroundNote,
  };

  /// What stands under the tabs for [group].
  List<Widget> _body(LabelResultsGroup group) {
    final rows = widget.groups[group]!;
    // The judged and the guessed come best fit first and are placed in
    // that order; a drink that could not be checked has no place.
    final ranked = group != LabelResultsGroup.unjudged;
    // While photos are still being read: under the rows, in the middle,
    // the turning ring on a line of its own and the count under it.
    final checking = <Widget>[
      if (widget.checking > 0) ...<Widget>[
        const SizedBox(height: AppSpacing.xxl),
        const Center(child: _Checking()),
        const SizedBox(height: AppSpacing.sm),
        Text(
          labelResultsCheckingNote(widget.checking),
          textAlign: TextAlign.center,
          style: AppTextStyles.sheetBody,
        ),
      ],
    ];
    if (rows.isEmpty) {
      return <Widget>[
        const SizedBox(height: AppSpacing.massive),
        Text(
          _emptyOf(group),
          textAlign: TextAlign.center,
          style: AppTextStyles.sheetBody,
        ),
        ...checking,
      ];
    }
    return <Widget>[
      Text(_noteOf(group), style: AppTextStyles.sheetBody),
      const SizedBox(height: AppSpacing.lg),
      _Rows(
        rows: <_FindRow>[
          for (final (index, row) in rows.indexed)
            _FindRow(
              drink: row.drink,
              place: ranked && rows.length > 1 ? index + 1 : null,
              // A guess wears the face of the verdict it leans to.
              badge: group == LabelResultsGroup.unjudged
                  ? null
                  : row.verdict.badge,
              onTap: () => widget.onSelect(row),
            ),
        ],
      ),
      ...checking,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final padding = EdgeInsets.fromLTRB(
      AppSpacing.sheetX,
      AppSpacing.md,
      AppSpacing.sheetX,
      AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
    );
    if (!widget.tabs) {
      final shown = <LabelResultsGroup>[
        for (final MapEntry(key: group, value: rows) in widget.groups.entries)
          if (rows.isNotEmpty) group,
      ];
      return ListView(
        padding: padding,
        children: <Widget>[
          for (final (index, group) in shown.indexed) ...<Widget>[
            if (index != 0) const SizedBox(height: AppSpacing.xxl),
            ..._body(group),
          ],
        ],
      );
    }
    return ListView(
      padding: padding,
      children: <Widget>[
        AppSegments<LabelResultsGroup>(
          options: widget.groups.keys.toList(),
          selected: _tab,
          label: (group) => '${group.tab} ${widget.groups[group]!.length}',
          onChanged: (group) => setState(() => _tab = group),
        ),
        const SizedBox(height: AppSpacing.xl),
        ..._body(_tab),
      ],
    );
  }
}
