import 'dart:async';

import 'package:flutter/material.dart';

import '../../home_tour/presentation/widgets/home_tour.dart';
import '../../../core/catalog/drink_type.dart';
import '../../../design/app_layout.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_text_field.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import '../../catalog/data/discovery_events.dart';
import '../../recording/presentation/widgets/drink_search_empty.dart';
import '../../recording/presentation/widgets/drink_search_results.dart';
import '../../recording/presentation/widgets/drink_search_note.dart';
import '../../recording/presentation/widgets/search_bar_row.dart';
import '../../catalog/data/suggested_drinks.dart';
import '../../catalog/presentation/widgets/drink_kind_tabs.dart';
import '../data/taste_fit_gateway.dart';
import '../data/catalog_search_session.dart';
import '../data/taste_fit_verdict.dart';
import 'widgets/taste_fit_badge.dart';
import '../../../widgets/app_state_view.dart';

import 'widgets/label_photo_flow.dart';
import 'widgets/label_scan_button.dart';

export 'widgets/label_photo_flow.dart' show tasteFitLabelButtonLabel;

/// A tapped row: the drink, its verdict when one came, what the server
/// says in place of a verdict while the reader has no card (null when they
/// have one or nothing is known yet), and whether the fit call for it has
/// answered ([judged] false when the row was tapped before its badge
/// arrived).
typedef TasteFitSelection = ({
  CatalogDrink drink,
  TasteFitVerdict? verdict,
  String? noCardsNote,
  bool judged,
});

const String tasteFitJudgeFailedMessage = '나와 잘 맞는지 확인하지 못했어요.';

/// Catalog search whose result rows carry the reader's fit badge.
class TasteFitSearchScreen extends StatefulWidget {
  const TasteFitSearchScreen({
    required this.onSelect,
    this.catalogSearchGateway,
    this.tasteFitGateway,
    this.discoveryEvents,
    this.suggestions,
    this.revision = 0,
    this.onTakePhoto,
    this.drinkKinds,
    this.onBack,
    super.key,
  });

  /// The 주종 chips under the field, in their order; the first is chosen
  /// when the page opens. The chosen 주종 keeps the 자주 찾는 술 and the
  /// search to it. Null shows no chips and searches every 주종.
  final List<DrinkType>? drinkKinds;

  final ValueChanged<TasteFitSelection> onSelect;
  final CatalogSearchGateway? catalogSearchGateway;
  final TasteFitGateway? tasteFitGateway;

  /// Told about empty searches, label reads, picks and every fit opened.
  final DiscoveryEventGateway? discoveryEvents;

  /// Whose 자주 찾는 술 are listed, with their badges, while nothing has
  /// been searched yet; the same list the record search shows. Null lists
  /// none.
  final SuggestedDrinksFor? suggestions;

  /// Changes when a record was saved. The faces are drawn from the reader's
  /// cards, so the rows on screen ask for theirs again.
  final int revision;

  /// Opens the label camera from the search field, for a drink the name
  /// search does not find. Null shows no camera button (the web).
  final VoidCallback? onTakePhoto;

  /// The way back beside the search bar; null under a header of its own.
  final VoidCallback? onBack;

  @override
  State<TasteFitSearchScreen> createState() => _TasteFitSearchScreenState();
}

class _TasteFitSearchScreenState extends State<TasteFitSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  late final CatalogSearchSession _results = CatalogSearchSession(
    () => widget.catalogSearchGateway,
    pageOf: _searchPage,
    events: () => widget.discoveryEvents,
    surface: DiscoverySurface.tasteFit,
    kind: () => _kind,
  )..addListener(_rebuild);

  /// The chosen 주종 chip; null for 전체, where the page opens, and without
  /// chips.
  DrinkType? _kind;

  /// The verdict of every drink of the results on screen, as the server
  /// gave it with its page.
  final Map<String, TasteFitVerdict> _verdicts = <String, TasteFitVerdict>{};

  /// What the server says in place of a verdict to a member without a
  /// card, as the last page or list said it.
  String? _noCardsNote;
  bool _hasCards = true;

  /// Shown before any search, each with its verdict, for each 주종 asked
  /// (null for the list across every 주종).
  final Map<DrinkType?, FitRowsView> _suggestedLists =
      <DrinkType?, FitRowsView>{};

  /// The 주종 whose 자주 찾는 술 are on the wire.
  final Set<DrinkType?> _suggestionsAsked = <DrinkType?>{};

  List<FitListRowView> get _suggested =>
      _suggestedLists[_kind]?.rows ?? const <FitListRowView>[];

  String get _query => _searchController.text.trim();

  bool get _hasResultsContext => _query.isNotEmpty;

  @override
  void initState() {
    super.initState();
    // The list across every 주종 the search opens on, as last read (warmed
    // behind home), is shown at once and read again under it.
    if (widget.tasteFitGateway case final RemembersLineups remembers
        when widget.suggestions != null) {
      if (remembers.rememberedSuggested case final list?) {
        _suggestedLists[null] = list;
        _showListState(list);
      }
    }
    unawaited(_loadSuggestions());
  }

  @override
  void didUpdateWidget(covariant TasteFitSearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The faces are drawn from the member's cards: a new record asks for
    // the lists on screen again.
    if (oldWidget.revision != widget.revision ||
        oldWidget.suggestions != widget.suggestions) {
      _suggestedLists.clear();
      unawaited(_loadSuggestions());
      if (_hasResultsContext) {
        _results.search(_query, immediate: true, keepShown: true);
      }
    }
  }

  /// Lists [kind]'s 자주 찾는 술 and searches the name typed again in it.
  void _showKind(DrinkType? kind) {
    setState(() {
      _kind = kind;
      if (!_hasResultsContext) _showListState(_suggestedLists[kind]);
    });
    if (!_suggestedLists.containsKey(kind)) unawaited(_loadSuggestions());
    if (_hasResultsContext) {
      // The rows of the other 주종 go at once; the spinner holds their place.
      _verdicts.clear();
      _results.search(_query, immediate: true);
    }
  }

  /// Whether the member has a card, as [list] said it.
  void _showListState(FitRowsView? list) {
    if (list == null) return;
    _hasCards = list.hasCards;
    _noCardsNote = list.noCardsNote;
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  /// A page of [query] from the fit search, its verdicts kept for the rows.
  Future<CatalogMatches> _searchPage(String query, int offset) async {
    final gateway = widget.tasteFitGateway;
    if (gateway == null) {
      return widget.catalogSearchGateway!.search(query, offset: offset);
    }
    final FitSearchPage page;
    try {
      page = await gateway.search(query, offset: offset, kind: _kind);
    } on TasteFitGatewayException catch (error) {
      throw CatalogSearchException(cause: error);
    }
    if (mounted) {
      setState(() {
        if (offset == 0) _verdicts.clear();
        for (final row in page.rows) {
          _verdicts[row.drink.id] = row.verdict;
        }
        _hasCards = page.hasCards;
        _noCardsNote = page.noCardsNote;
      });
    }
    return CatalogMatches(
      <CatalogDrink>[for (final row in page.rows) row.drink],
      note: page.note,
      hasMore: page.hasMore,
    );
  }

  /// The 자주 찾는 술 of the chosen 주종. An answer that comes after the
  /// reader moved to another chip is kept for when they come back.
  Future<void> _loadSuggestions() async {
    final gateway = widget.tasteFitGateway;
    if (widget.suggestions == null || gateway == null) return;
    final kind = _kind;
    // Each caller builds the page after asking.
    _suggestionsAsked.add(kind);
    final FitRowsView list;
    try {
      list = await gateway.suggested(kind: kind);
    } on TasteFitGatewayException {
      // The field is still there to type in.
      if (mounted) setState(() => _suggestionsAsked.remove(kind));
      return;
    }
    if (!mounted) return;
    setState(() {
      _suggestionsAsked.remove(kind);
      _suggestedLists[kind] = list;
      if (!_hasResultsContext && kind == _kind) _showListState(list);
    });
  }

  @override
  void dispose() {
    _results.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    _verdicts.clear();
    _results.clear();
    // The keyboard comes back for the next name.
    _searchFocus.requestFocus();
  }

  /// Typing keeps the rows and their badges on screen until the new
  /// results come, as the record search does.
  void _typed(String _) => _results.search(_query, keepShown: true);

  void _loadMore() => unawaited(_results.loadMore(_query));

  /// The verdict of [drink] in the list on screen.
  TasteFitVerdict? _verdictOf(CatalogDrink drink) => _hasResultsContext
      ? _verdicts[drink.id]
      : _suggested
            .where((row) => row.drink.id == drink.id)
            .firstOrNull
            ?.verdict;

  void _select(DrinkSelection selection) {
    final drink = selection.catalogDrink;
    final verdict = _verdictOf(drink);
    final events = widget.discoveryEvents;
    if (_query.isNotEmpty) {
      events?.record(
        DiscoveryEvent.searchPick,
        DiscoverySurface.tasteFit,
        drinkId: drink.id,
        query: _query,
      );
    }
    events?.record(
      DiscoveryEvent.fitView,
      DiscoverySurface.tasteFit,
      drinkId: drink.id,
    );
    widget.onSelect((
      drink: drink,
      verdict: verdict,
      noCardsNote: _noCardsNote,
      judged: verdict != null,
    ));
  }

  Widget _lit(DrinkSelection drink, Widget row) => TourSpot(
    step: HomeTourStep.result,
    onTap: () => _select(drink),
    child: row,
  );

  Widget _badgeFor(CatalogDrink drink) {
    if (!_hasCards) return const SizedBox.shrink();
    final verdict = _verdictOf(drink);
    if (verdict == null) return const SizedBox.shrink();
    return TasteFitRowBadge(verdict.badge);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!AppLayout.isViewportReady(constraints)) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SizedBox(height: AppSpacing.sm),
            Padding(
              padding: _sides,
              child: SearchBarRow(
                onBack: widget.onBack,
                field: AppTextField(
                  key: const ValueKey<String>('taste-fit-search-field'),
                  controller: _searchController,
                  focusNode: _searchFocus,
                  autofocus: true,
                  onChanged: _typed,
                  textInputAction: TextInputAction.search,
                  hintText: '술 이름이나 브랜드 검색',
                  variant: AppTextFieldVariant.searchPill,
                  // Progress shows inside the field, so the rows under it
                  // stay where they are.
                  isLoading: _results.requestInFlight,
                  onClear: _hasResultsContext ? _clearSearch : null,
                  trailing: switch (widget.onTakePhoto) {
                    final take? => LabelScanButton(
                      key: const ValueKey<String>(
                        'taste-fit-search-label-button',
                      ),
                      label: tasteFitLabelButtonLabel,
                      onPressed: take,
                    ),
                    null => null,
                  },
                ),
              ),
            ),
            if (widget.drinkKinds case final kinds?) ...<Widget>[
              const SizedBox(height: AppSpacing.s14),
              DrinkKindTabs(
                kinds: kinds,
                selected: _kind,
                onSelected: _showKind,
                padding: _sides,
              ),
            ],
            if (_results.failed) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              Padding(
                padding: _sides,
                child: AppCardError(
                  message: '검색 서버 연결이 원활하지 않아요.',
                  error: _results.failure,
                  onRetry: () => unawaited(_results.retry()),
                ),
              ),
            ],
            if (_noCardsNote case final note?
                when _results.matches.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Padding(
                padding: _sides,
                child: Text(note, style: AppTextStyles.modalBody),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Expanded(child: _buildResults()),
          ],
        );
      },
    );
  }

  static const _sides = EdgeInsets.symmetric(horizontal: AppSpacing.lg);
  static const _listPadding = EdgeInsets.fromLTRB(
    AppSpacing.lg,
    AppSpacing.s6,
    AppSpacing.lg,
    AppSpacing.xxl,
  );

  Widget _buildResults() {
    if (!_hasResultsContext) {
      if (_suggested.isEmpty && _suggestionsAsked.contains(_kind)) {
        return const Align(
          alignment: Alignment.topCenter,
          child: AppLoadingView(compact: true),
        );
      }
      if (_suggested.isEmpty) {
        return const Center(
          child: AppEmptyView(message: '찾으시는 술의 이름을 검색해 보세요.'),
        );
      }
      // The list stands under the field with no name of its own, as the
      // record's search lists.
      return DrinkSearchResults(
        key: const ValueKey<String>('taste-fit-suggestions'),
        drinks: List<DrinkSelection>.unmodifiable(<DrinkSelection>[
          for (final row in _suggested) DrinkSelection.catalogMatch(row.drink),
        ]),
        selectedDrink: null,
        onDrinkSelected: _select,
        scrollable: true,
        padding: _listPadding,
        trailingBuilder: _badgeFor,
        firstRowBuilder: _lit,
      );
    }
    if (_results.matches.isNotEmpty) {
      return DrinkSearchNoted(
        note: _results.note,
        scrollable: true,
        child: DrinkSearchResults(
          drinks: List<DrinkSelection>.unmodifiable(
            _results.matches.map(DrinkSelection.catalogMatch),
          ),
          selectedDrink: null,
          onDrinkSelected: _select,
          scrollable: true,
          padding: _listPadding,
          trailingBuilder: _badgeFor,
          firstRowBuilder: _lit,
          onEndReached: _results.hasMore ? _loadMore : null,
          loadingMore: _results.loadingMore,
        ),
      );
    }
    if (_results.failed) return const SizedBox.shrink();
    // No rows to keep on screen yet, so the list's place says a search is
    // running, as the record search does.
    if (_results.searching) {
      return const Align(
        alignment: Alignment.topCenter,
        child: AppLoadingView(compact: true),
      );
    }
    // The label button in the field is easy to miss: the empty list
    // offers it again where the eye already is.
    return DrinkSearchEmpty(
      message:
          _results.note ??
          (widget.onTakePhoto == null
              ? '일치하는 술이 없어요. 다른 이름으로 검색해 보세요.'
              : searchEmptyPhotoHint),
      action: switch (widget.onTakePhoto) {
        final take? => LabelPhotoPill(
          key: const ValueKey<String>('taste-fit-search-empty-label'),
          label: tasteFitLabelButtonLabel,
          onPressed: take,
        ),
        null => null,
      },
    );
  }
}
