import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_sheet.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../../core/catalog/drink_type.dart';
import '../../recording/presentation/widgets/drink_result_photo.dart';
import '../../recording/presentation/widgets/drink_search_results.dart';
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
const String labelResultsRankNote = '찾지 못했거나 기록한 적 없는 종류의 술은\n빼고 보여 드려요.';

/// When drinks were found but none of a kind the member has recorded.
const String labelResultsUnjudgedTitle = '판정할 수 있는 술이 없어요';
const String labelResultsUnjudgedNote = '기록한 적 있는 종류의 술만 판정할 수 있어요.';

/// The finds under two tabs ([LabelResultsScreen.tabbed]). A tab has no
/// title: under 추측 one line says what it holds, and what could not even be
/// guessed stands at its bottom under a line of its own; 확인 goes straight
/// to its rows.
// One line does not hold the next two on a phone: broken after the first
// clause, with no comma there since the line ends. 종류, not 주종: a white
// is guessed for a member who has recorded only reds.
const String labelResultsGuessNote = '아직 기록이 없는 종류라\n다른 술 취향을 바탕으로 뽑아봤어요.';
const String labelResultsNoGroundNote = '아직 기록이 없는 주종이라\n지금 정보만으로는 확인할 수 없어요.';

/// At the bottom of the list of a member without a card.
const String labelResultsRecordLabel = '기록하기';

/// What an empty tab says.
const String labelResultsNoJudgedNote = '확인된 술이 없어요.';
const String labelResultsNoGuessedNote = '추측해 본 술이 없어요.';

/// Over the names a menu printed that several bottles go by.
const String labelResultsOneOfNote = '이름만으로는 어느 병인지 알 수 없어요.\n눌러서 병을 골라 주세요.';

/// Under such a name, in the place of a drink's kind and strength; and on
/// the row of the drink picked for one, to press for the other bottles.
String labelResultsOneOfCount(int bottles) => '$bottles병 중 하나';

/// On the sheet that lists the bottles of one such name.
const String labelResultsOneOfSheetNote =
    '같은 이름으로 불리는 병이 여럿이에요.\n메뉴의 술과 같은 병을 골라 주세요.';

/// On that sheet when one of the bottles was picked and is listed.
const String labelResultsOneOfPickedSheetNote =
    '같은 이름으로 불리는 병이 여럿이라\n한 병을 골라 보여 드렸어요.\n메뉴의 술이 다른 병이면 골라 주세요.';

/// A group of the finds: judged from the member's records of the drink's
/// own kind, guessed from their records of other kinds, or neither. The last
/// has no tab: it stands at the bottom of 추측.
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
    this.header,
    this.tabs = true,
    this.firstTab,
    this.title,
    this.names = const <FitListNameView>[],
    this.onChoose,
    this.noCardsNote,
    this.onStartRecord,
    super.key,
  });

  /// What a member without a card is told over the drinks found on a
  /// [tabbed] page, which then stand in one list with no face, place or
  /// tab: nothing can be judged for them yet. `null` for a member with a
  /// card.
  final String? noCardsNote;

  /// 기록하기, kept at the bottom of the screen under the list of a member
  /// without a card; `null` shows no button.
  final VoidCallback? onStartRecord;

  /// What the list is, beside the back arrow; `null` for the finds of a
  /// photo, which need no name.
  final String? title;

  /// The names a menu printed that several bottles go by, on a tabbed
  /// page, each where the server placed it: on the row of the drink picked
  /// for it, among the drinks of 확인 or 추측 with the one face its bottles
  /// wear, or at the bottom of 추측. A name opens the sheet of its
  /// bottles, and the one chosen there is handed to [onChoose].
  final List<FitListNameView> names;
  final void Function(FitListNameView name, FitListRowView bottle)? onChoose;

  /// The finds under tabs: [rows] under 확인, [guessRows] (guessed from
  /// records of other kinds, the likeliest fit first) under 추측, both
  /// placed in their order, and [unjudgedRows] (no verdict and no guess)
  /// at the bottom of 추측.
  /// Without it the page lists [rows] alone.
  final bool tabbed;

  /// What sits under the top bar, above the list (a lineup's price bands).
  final Widget? header;

  /// A [tabbed] page without its tabs: the groups that have a drink one
  /// after another in one list, each under its line.
  final bool tabs;
  final List<FitListRowView> guessRows;

  /// `null` for a list that leaves no drink unjudged.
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
      (!tabbed ||
          (guessRows.isEmpty &&
              (unjudgedRows?.isEmpty ?? true) &&
              names.isEmpty));

  /// Opens the sheet of [name]'s bottles; the one pressed goes to
  /// [onChoose].
  static Future<void> _openBottles(
    BuildContext context,
    FitListNameView name,
    void Function(FitListNameView name, FitListRowView bottle)? onChoose,
  ) async {
    final chosen = await showAppSheet<FitListRowView>(
      context: context,
      builder: (context) => _NameSheet(name),
    );
    if (chosen != null) onChoose?.call(name, chosen);
  }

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
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  // The title in the middle of the bar, clear of the back
                  // button on either side.
                  if (title case final title?)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm + AppSizes.headerButton,
                      ),
                      child: Center(
                        child: Text(
                          title,
                          key: const ValueKey<String>('label-results-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.appHeaderTitle,
                        ),
                      ),
                    ),
                  Row(
                    children: <Widget>[
                      if (closeAsBack) ...<Widget>[
                        const SizedBox(width: AppSpacing.sm),
                        AppIconButton(
                          glass: true,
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
                      const Spacer(),
                      if (!closeAsBack) ...<Widget>[
                        AppIconButton(
                          glass: true,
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
                ],
              ),
            ),
            ?header,
            // With no drink at all there is nothing to put under tabs: the
            // page says what happened, as it does today.
            if (tabbed &&
                (rows.isNotEmpty ||
                    guessRows.isNotEmpty ||
                    (unjudgedRows?.isNotEmpty ?? false) ||
                    names.isNotEmpty))
              Expanded(
                child: _Tabs(
                  tabs: tabs,
                  checking: checking,
                  firstTab: firstTab,
                  names: names,
                  onChoose: onChoose,
                  noCardsNote: noCardsNote,
                  onStartRecord: onStartRecord,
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
                            rows: <Widget>[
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

  final List<Widget> rows;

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

/// The white card the rows of a page without tabs lie on.
class _ListCard extends StatelessWidget {
  const _ListCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(AppRadii.listCard),
      border: Border.all(color: AppColors.borderSubtle),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s14,
        vertical: AppSpacing.s6,
      ),
      child: child,
    ),
  );
}

/// One find: its place among the ranked, then name and kind · strength,
/// then the face. The best of the finds wears its 1 on the app's wine when
/// its face is the smile. A find picked for a name several bottles go by
/// says so before its face, and that opens the other bottles.
class _FindRow extends StatelessWidget {
  const _FindRow({
    required this.drink,
    required this.place,
    required this.badge,
    required this.onTap,
    this.oneOf,
    this.onChoose,
    this.photo = false,
    this.roomy = false,
  });

  final CatalogDrink drink;

  /// The row of a [_ListCard]: a little taller, with no photo.
  final bool roomy;

  /// The row of a tab's card: taller, with the bottle's photo.
  final bool photo;
  final int? place;
  final TasteFitBadge? badge;
  final VoidCallback onTap;

  /// The name the menu printed that this drink was picked for.
  final FitListNameView? oneOf;
  final void Function(FitListNameView name, FitListRowView bottle)? onChoose;

  static const _rowHeight = 56.0;
  static const _roomyRowHeight = 70.0;
  static const _photoRowHeight = 84.0;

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
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: photo
                ? _photoRowHeight
                : roomy
                ? _roomyRowHeight
                : _rowHeight,
          ),
          child: Row(
            children: <Widget>[
              if (place != null) ...<Widget>[
                _Place(place, best: place == 1 && badge == TasteFitBadge.star),
                const SizedBox(width: AppSpacing.s10),
              ],
              if (photo) ...<Widget>[
                DrinkResultPhoto.tile(
                  url: drink.photoUrl,
                  kind: DrinkType.fromKey(drink.categoryKey),
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      drink.displayName,
                      maxLines: photo ? 2 : 1,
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
              if (oneOf case final name?) ...<Widget>[
                AppChip(
                  key: ValueKey<String>('label-one-of:${drink.id}'),
                  label: labelResultsOneOfCount(name.bottles.length),
                  variant: AppChipVariant.outline,
                  size: AppChipSize.compact,
                  tone: AppChipTone.neutral,
                  onPressed: () =>
                      LabelResultsScreen._openBottles(context, name, onChoose),
                ),
                if (badge != null) const SizedBox(width: AppSpacing.sm),
              ],
              if (badge != null) TasteFitRowBadge(badge),
            ],
          ),
        ),
      ),
    );
  }
}

/// A name several bottles go by: the name as the menu printed it, then how
/// many bottles it may be; it opens the sheet of those bottles.
class _NameRow extends StatelessWidget {
  const _NameRow({
    required this.name,
    required this.onChoose,
    this.among = false,
    this.place,
  });

  final FitListNameView name;
  final void Function(FitListNameView name, FitListRowView bottle)? onChoose;

  /// Whether the name stands among drinks, as a drink's row does: its
  /// [place] at the left when the rows are placed, the one face its
  /// bottles wear at the right, and no arrow.
  final bool among;
  final int? place;

  @override
  Widget build(BuildContext context) {
    // Among drinks every bottle wears this one face.
    final badge = among ? name.bottles.first.verdict.badge : null;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey<String>('label-name:${name.name}'),
        canRequestFocus: false,
        onTap: () => LabelResultsScreen._openBottles(context, name, onChoose),
        child: SizedBox(
          height: 56,
          child: Row(
            children: <Widget>[
              if (place case final place?) ...<Widget>[
                _Place(place, best: place == 1 && badge == TasteFitBadge.star),
                const SizedBox(width: AppSpacing.s10),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.menuItemTitle,
                    ),
                    Text(
                      labelResultsOneOfCount(name.bottles.length),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (!among)
                const AppIcon(
                  AppIconAsset.next,
                  size: AppSizes.iconMd,
                  color: AppColors.textSecondary,
                )
              else if (badge case final badge?)
                TasteFitRowBadge(badge),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bottles one printed name may be, as search results are listed:
/// photo, names, kind and strength, and the face of how each fits; the one
/// picked for the name and listed is marked. The bottle pressed is the
/// sheet's answer.
class _NameSheet extends StatelessWidget {
  const _NameSheet(this.name);

  final FitListNameView name;

  @override
  Widget build(BuildContext context) {
    final bottles = <String, FitListRowView>{
      for (final bottle in name.bottles) bottle.drink.id: bottle,
    };
    final picked = bottles[name.picked];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: appSheetPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AppSheetHeading(
              title: name.name,
              description: picked == null
                  ? labelResultsOneOfSheetNote
                  : labelResultsOneOfPickedSheetNote,
            ),
            const SizedBox(height: AppSpacing.lg),
            DrinkSearchResults(
              drinks: <DrinkSelection>[
                for (final bottle in name.bottles)
                  DrinkSelection.catalogMatch(bottle.drink),
              ],
              selectedDrink: picked == null
                  ? null
                  : DrinkSelection.catalogMatch(picked.drink),
              onDrinkSelected: (chosen) =>
                  Navigator.of(context).pop(bottles[chosen.catalogId]),
              trailingBuilder: (drink) {
                final verdict = bottles[drink.id]!.verdict;
                // A bottle neither judged nor guessed has no face, as
                // at the bottom of 추측.
                return verdict.shown || (verdict.guessed ?? false)
                    ? TasteFitRowBadge(verdict.badge)
                    : const SizedBox.shrink();
              },
            ),
          ],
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

/// The finds under two tabs, 확인 and 추측, each with its count; one without
/// a drink says so. What is in neither group stands at the bottom of 추측. Without [tabs], the groups that
/// have a drink stand one after another. For a member without a card
/// ([noCardsNote]) there are no groups: every drink found in one list
/// under the note, and 기록하기 kept at the bottom of the screen.
class _Tabs extends StatefulWidget {
  const _Tabs({
    required this.groups,
    required this.onSelect,
    required this.checking,
    required this.tabs,
    required this.names,
    required this.onChoose,
    this.noCardsNote,
    this.onStartRecord,
    this.firstTab,
  });

  final bool tabs;
  final String? noCardsNote;
  final VoidCallback? onStartRecord;

  /// The names several bottles go by, each under the tab the server put
  /// it under.
  final List<FitListNameView> names;
  final void Function(FitListNameView name, FitListRowView bottle)? onChoose;

  /// The photos whose answer is still out.
  final int checking;
  final Map<LabelResultsGroup, List<FitListRowView>> groups;
  final LabelResultsGroup? firstTab;
  final ValueChanged<FitListRowView> onSelect;

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  /// The name the drink [drinkId] of the list was picked for, if any.
  FitListNameView? _pickedFor(String drinkId) {
    for (final name in widget.names) {
      if (name.picked == drinkId) return name;
    }
    return null;
  }

  /// The names that are rows of their own under [group]: among its drinks
  /// for 확인 and 추측, and every other before the drinks of 미확인.
  List<FitListNameView> _namesOf(LabelResultsGroup group) => <FitListNameView>[
    for (final name in widget.names)
      if (name.picked == null &&
          switch (name.group) {
                FitListGroup.judged => LabelResultsGroup.judged,
                FitListGroup.guessed => LabelResultsGroup.guessed,
                _ => LabelResultsGroup.unjudged,
              } ==
              group)
        name,
  ];

  /// How many rows [group] holds.
  int _countOf(LabelResultsGroup group) =>
      (widget.groups[group]?.length ?? 0) + _namesOf(group).length;

  /// The page opens on the first tab that has a row.
  late LabelResultsGroup _tab =
      widget.firstTab ??
      widget.groups.keys.firstWhere(
        (group) => _countOf(group) > 0,
        orElse: () => widget.groups.keys.first,
      );

  /// The [names] the member is to tell the bottle of, under the line that
  /// says what to do.
  List<Widget> _toChoose(List<FitListNameView> names) => <Widget>[
    const Text(labelResultsOneOfNote, style: AppTextStyles.sheetBody),
    const SizedBox(height: AppSpacing.lg),
    _Rows(
      rows: <Widget>[
        for (final name in names)
          _NameRow(name: name, onChoose: widget.onChoose),
      ],
    ),
  ];

  /// What an empty tab says.
  static String _emptyOf(LabelResultsGroup group) =>
      group == LabelResultsGroup.guessed
      ? labelResultsNoGuessedNote
      : labelResultsNoJudgedNote;

  static String? _noteOf(LabelResultsGroup group) => switch (group) {
    LabelResultsGroup.judged => null,
    LabelResultsGroup.guessed => labelResultsGuessNote,
    LabelResultsGroup.unjudged => labelResultsNoGroundNote,
  };

  /// While photos are still being read: under the rows, in the middle,
  /// the turning ring on a line of its own and the count under it.
  List<Widget> get _checking => <Widget>[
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

  /// The list of a member without a card: [note], then the names to tell
  /// the bottle of and every drink found, in the order the groups give
  /// them, with no face and no place.
  List<Widget> _withoutCards(String note) {
    final names = <FitListNameView>[
      for (final name in widget.names)
        if (name.picked == null) name,
    ];
    final rows = <FitListRowView>[
      for (final group in widget.groups.values) ...group,
    ];
    return <Widget>[
      Text(
        note,
        key: const ValueKey<String>('label-results-no-cards'),
        style: AppTextStyles.sheetBody,
      ),
      const SizedBox(height: AppSpacing.xxl),
      if (names.isNotEmpty) ...<Widget>[
        ..._toChoose(names),
        if (rows.isNotEmpty) const SizedBox(height: AppSpacing.xxl),
      ],
      if (rows.isNotEmpty)
        _Rows(
          rows: <Widget>[
            for (final row in rows)
              _FindRow(
                drink: row.drink,
                place: null,
                badge: null,
                onTap: () => widget.onSelect(row),
                oneOf: _pickedFor(row.drink.id),
                onChoose: widget.onChoose,
              ),
          ],
        ),
      ..._checking,
    ];
  }

  /// What stands for [group]; the photos still being read are told of under
  /// the [last] group of the page.
  List<Widget> _body(LabelResultsGroup group, {bool last = true}) {
    final rows = widget.groups[group] ?? const <FitListRowView>[];
    // Of what could not be checked the names come first, to be told the
    // bottle of: they are what the member can do something about. In the
    // other groups they stand among the drinks.
    final among = group != LabelResultsGroup.unjudged;
    final names = _namesOf(group);
    // The judged and the guessed come best fit first and are placed in
    // that order; a drink that could not be checked has no place.
    final ranked = group != LabelResultsGroup.unjudged;
    final checking = last ? _checking : const <Widget>[];
    // The drinks of the tab and the names among them, in the order the
    // server gave: a name stands after the drinks above it.
    final entries = <Object>[
      for (final (index, row) in rows.indexed) ...<Object>[
        if (among)
          for (final name in names)
            if (name.above == index) name,
        row,
      ],
      if (among)
        for (final name in names)
          if (name.above >= rows.length) name,
    ];
    if (entries.isEmpty && names.isNotEmpty) {
      return <Widget>[..._toChoose(names), ...checking];
    }
    if (entries.isEmpty) {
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
    final list = _Rows(
      rows: <Widget>[
        for (final (index, entry) in entries.indexed)
          switch (entry) {
            final FitListNameView name => _NameRow(
              name: name,
              onChoose: widget.onChoose,
              among: true,
              place: ranked && entries.length > 1 ? index + 1 : null,
            ),
            final FitListRowView row => _FindRow(
              drink: row.drink,
              place: ranked && entries.length > 1 ? index + 1 : null,
              // A guess wears the face of the verdict it leans to.
              badge: group == LabelResultsGroup.unjudged
                  ? null
                  : row.verdict.badge,
              onTap: () => widget.onSelect(row),
              oneOf: _pickedFor(row.drink.id),
              onChoose: widget.onChoose,
              photo: widget.tabs,
              roomy: !widget.tabs,
            ),
            _ => const SizedBox.shrink(),
          },
      ],
    );
    return <Widget>[
      if (!among && names.isNotEmpty) ...<Widget>[
        ..._toChoose(names),
        const SizedBox(height: AppSpacing.xxl),
      ],
      if (_noteOf(group) case final note?) ...<Widget>[
        Text(note, style: AppTextStyles.sheetBody),
        const SizedBox(height: AppSpacing.lg),
      ],
      // On a page with tabs the rows lie on the tabs' card.
      if (widget.tabs) list else _ListCard(child: list),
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
    if (widget.noCardsNote case final note?) {
      final record = widget.onStartRecord;
      if (record == null) {
        return ListView(padding: padding, children: _withoutCards(note));
      }
      // 기록하기 stays at the bottom of the screen, under the part that
      // scrolls: a long list never pushes it out of sight.
      return Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              padding: padding.copyWith(bottom: AppSpacing.xl),
              children: _withoutCards(note),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.sheetX,
              AppSpacing.sm,
              AppSpacing.sheetX,
              AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
            ),
            child: AppButton(
              key: const ValueKey<String>('label-results-record'),
              label: labelResultsRecordLabel,
              size: AppButtonSize.prominent,
              onPressed: record,
            ),
          ),
        ],
      );
    }
    if (!widget.tabs) {
      final shown = <LabelResultsGroup>[
        for (final group in widget.groups.keys)
          if (_countOf(group) > 0) group,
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
    const options = <LabelResultsGroup>[
      LabelResultsGroup.judged,
      LabelResultsGroup.guessed,
    ];
    final left = _countOf(LabelResultsGroup.unjudged);
    final tab = options.contains(_tab) ? _tab : LabelResultsGroup.guessed;
    final guessed = tab == LabelResultsGroup.guessed;
    return ListView(
      padding: padding,
      children: <Widget>[
        Stack(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: _BookmarkTabs.height - 1),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(AppRadii.listCard),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (!guessed || left == 0 || _countOf(tab) > 0)
                        ..._body(tab, last: !guessed || left == 0),
                      if (guessed && left > 0) ...<Widget>[
                        if (_countOf(tab) > 0)
                          const SizedBox(height: AppSpacing.xxl),
                        ..._body(LabelResultsGroup.unjudged),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            _BookmarkTabs(
              options: options,
              selected: tab,
              countOf: (group) =>
                  _countOf(group) +
                  (group == LabelResultsGroup.guessed ? left : 0),
              onChanged: (group) => setState(() => _tab = group),
            ),
          ],
        ),
      ],
    );
  }
}

/// 확인 and 추측 as the bookmarks of the card under them: the chosen one
/// stands taller, in the card's own white, and runs into it.
class _BookmarkTabs extends StatelessWidget {
  const _BookmarkTabs({
    required this.options,
    required this.selected,
    required this.countOf,
    required this.onChanged,
  });

  final List<LabelResultsGroup> options;
  final LabelResultsGroup selected;
  final int Function(LabelResultsGroup group) countOf;
  final ValueChanged<LabelResultsGroup> onChanged;

  static const height = 48.0;
  static const _restingHeight = 42.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: AppSpacing.s14),
    child: Row(
      children: <Widget>[
        for (final group in options)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: Semantics(
              button: true,
              selected: group == selected,
              inMutuallyExclusiveGroup: true,
              child: GestureDetector(
                key: ValueKey<String>('label-results-tab:${group.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(group),
                child: SizedBox(
                  height: height,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    widthFactor: 1,
                    child: _mark(group, chosen: group == selected),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _mark(LabelResultsGroup group, {required bool chosen}) => Stack(
    children: <Widget>[
      _paper(group, chosen: chosen),
      // Over the line between the bookmark and its card.
      if (chosen)
        const Positioned(
          left: 1,
          right: 1,
          bottom: 0,
          height: 2,
          child: ColoredBox(color: AppColors.surfaceCard),
        ),
    ],
  );

  Widget _paper(LabelResultsGroup group, {required bool chosen}) => Container(
    height: chosen ? height : _restingHeight,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: chosen ? AppColors.surfaceCard : AppColors.warmSand,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppRadii.listPhoto),
      ),
      border: chosen ? Border.all(color: AppColors.borderSubtle) : null,
    ),
    child: Text(
      '${group.tab} ${countOf(group)}',
      style: chosen
          ? AppTextStyles.menuItemTitle.copyWith(
              color: AppColors.actionPrimary,
              fontWeight: FontWeight.w700,
            )
          : AppTextStyles.bodyMuted.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}
