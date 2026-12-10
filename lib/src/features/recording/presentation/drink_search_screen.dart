import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/catalog/drink_type.dart';
import '../../../design/app_layout.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import '../../catalog/data/discovery_events.dart';
import '../../catalog/data/suggested_drinks.dart';
import '../../catalog/presentation/widgets/drink_kind_tabs.dart';
import '../../onboarding/presentation/widgets/onboarding_layout.dart';
import '../../taste_fit/data/label_photo_picker.dart';
import '../../taste_fit/data/label_text_recognizer.dart';
import '../../taste_fit/data/catalog_search_session.dart';
import '../../taste_fit/presentation/widgets/label_photo_flow.dart';
import '../../taste_fit/presentation/widgets/label_scan_button.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_text_field.dart';
import 'widgets/drink_search_results.dart';
import 'widgets/drink_search_note.dart';
import 'widgets/selected_drink_card.dart';
import '../../../widgets/app_section_action.dart';
import '../../../widgets/app_state_view.dart';

class RecordDrinkSearchScreen extends StatefulWidget {
  const RecordDrinkSearchScreen({
    required this.onDrinkSelection,
    this.initialDrinkName,
    this.catalogSearchGateway,
    this.discoveryEvents,
    this.title = '어떤 술을 마셨나요?',
    this.description = '술의 특징을 바탕으로\n내 취향을 더 섬세하게 분석해 드려요.',
    this.searchHintText = '술 이름이나 브랜드 검색',
    this.topContentBuilder,
    this.suggestions,
    this.labelTextRecognizer,
    this.pickLabelPhoto,
    this.drinkKinds,
    this.initialKind,
    super.key,
  });

  /// The 주종 chips under the field, in their order; the chosen 주종 keeps
  /// the 자주 찾는 술 and the typed search to it. Null shows no chips and
  /// searches every 주종.
  final List<DrinkType>? drinkKinds;

  /// The chip chosen when the page opens, when it is one of [drinkKinds]
  /// (the 주종 of the drink chosen before); otherwise the first chip.
  final DrinkType? initialKind;

  final ValueChanged<DrinkSelection> onDrinkSelection;
  final String? initialDrinkName;
  final CatalogSearchGateway? catalogSearchGateway;

  /// Told about empty searches, label reads and the drink submitted.
  final DiscoveryEventGateway? discoveryEvents;
  final String title;
  final String description;
  final String searchHintText;

  /// Shown above the question until the visitor starts typing.
  final OnboardingContentBuilder? topContentBuilder;

  /// Whose 자주 찾는 술 are listed under the field while nothing is typed;
  /// null lists none. Tapping one selects it the same way a search result
  /// does.
  final SuggestedDrinksFor? suggestions;

  /// With a recognizer the field carries the label camera button: the
  /// photo's lines are read on the device and searched as one, and the
  /// candidates show in the ordinary result list. Without one there is no
  /// button (the web has no recognizer).
  final LabelTextRecognizer? labelTextRecognizer;
  final LabelPhotoPicker? pickLabelPhoto;

  @override
  State<RecordDrinkSearchScreen> createState() =>
      _RecordDrinkSearchScreenState();
}

class _RecordDrinkSearchScreenState extends State<RecordDrinkSearchScreen> {
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;

  /// Keeps the one field, and with it the keyboard, when the page turns
  /// into the search alone and back: a field built anew there would hold
  /// the focus without the keyboard.
  final _searchFieldKey = GlobalKey();

  /// The reader dragged the results with the keyboard up. The keyboard goes
  /// away and the list stays where it is until a drink is chosen or the
  /// field is touched again.
  bool _browsingResults = false;
  DrinkSelection? _selectedDrink;

  /// The 빈티지 typed and the NV mark of the chosen wine.
  final TextEditingController _vintage = TextEditingController();
  final ValueNotifier<bool> _nonVintage = ValueNotifier<bool>(true);
  late final CatalogSearchSession _results = CatalogSearchSession(
    () => widget.catalogSearchGateway,
    events: () => widget.discoveryEvents,
    kind: () => _kind,
  )..addListener(_rebuild);

  /// The chosen 주종 chip; null without chips.
  late DrinkType? _kind = switch (widget.drinkKinds) {
    final kinds? when kinds.contains(widget.initialKind) => widget.initialKind,
    final kinds => kinds?.firstOrNull,
  };

  /// The reader tapped a chip, so a later list of chips (the member's 관심
  /// 주종 arriving) does not move the choice.
  bool _kindTapped = false;

  /// The words typed when [_selectedDrink] was chosen from the results;
  /// `null` for a suggestion or a label's candidate.
  String? _pickQuery;

  /// The 자주 찾는 술 of each 주종 loaded (null for every 주종).
  final Map<DrinkType?, List<CatalogDrink>> _suggestedLists =
      <DrinkType?, List<CatalogDrink>>{};

  List<CatalogDrink> get _suggestedDrinks =>
      _suggestedLists[_kind] ?? const <CatalogDrink>[];

  String get _searchQuery => _searchController.text.trim();

  bool get _hasResultsContext =>
      _searchQuery.isNotEmpty || _results.labelQueries.isNotEmpty;

  List<DrinkSelection> get _visibleDrinks {
    if (!_hasResultsContext) {
      return const <DrinkSelection>[];
    }
    // The gateway already matched the query and pages it.
    return List<DrinkSelection>.unmodifiable(
      _results.matches.map(DrinkSelection.catalogMatch),
    );
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.initialDrinkName ?? '',
    );
    _searchFocusNode = FocusNode()..addListener(_handleFocusChanged);
    if (widget.catalogSearchGateway != null && _searchQuery.isNotEmpty) {
      _results.search(_searchQuery, immediate: true, keepShown: true);
    }
    unawaited(_loadSuggestedDrinks());
  }

  @override
  void didUpdateWidget(covariant RecordDrinkSearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The member's gender can arrive after the screen opens.
    if (oldWidget.suggestions != widget.suggestions) {
      _suggestedLists.clear();
      unawaited(_loadSuggestedDrinks());
    }
    // So can their 관심 주종: the first chip is chosen again until the
    // reader has chosen one.
    final kinds = widget.drinkKinds;
    if (!listEquals(oldWidget.drinkKinds, kinds) &&
        !_kindTapped &&
        kinds?.firstOrNull != _kind) {
      _showKind(kinds?.firstOrNull);
    }
  }

  void _selectKind(DrinkType kind) {
    _kindTapped = true;
    _showKind(kind);
  }

  /// Lists [kind]'s 자주 찾는 술 and searches the name typed again in it.
  void _showKind(DrinkType? kind) {
    setState(() => _kind = kind);
    unawaited(_loadSuggestedDrinks());
    if (_searchQuery.isNotEmpty && widget.catalogSearchGateway != null) {
      // The rows of the other 주종 go at once; the spinner holds their place.
      _results.search(_searchQuery, immediate: true);
    }
  }

  Future<void> _loadSuggestedDrinks() async {
    final whose = widget.suggestions;
    if (whose == null) {
      return;
    }
    final gateway = widget.catalogSearchGateway;
    if (gateway == null) {
      return;
    }
    final kind = _kind;
    // Usually prefetched on the page before, so this is already in memory.
    final cached = SuggestedDrinks.cached(whose, kind: kind);
    if (cached != null) {
      _suggestedLists[kind] = cached;
      return;
    }
    final resolved = await SuggestedDrinks.load(gateway, whose, kind: kind);
    // A list asked for before the member's gender arrived is dropped.
    if (!mounted || whose != widget.suggestions) {
      return;
    }
    setState(() => _suggestedLists[kind] = resolved);
  }

  /// The chips stand while the field searches by name: not over a chosen
  /// drink, nor over what a label photo found.
  bool get _showsKindTabs =>
      widget.drinkKinds != null &&
      _kind != null &&
      _selectedDrink == null &&
      !_results.labelScanning &&
      _results.labelQueries.isEmpty;

  List<Widget> _buildKindTabs() => <Widget>[
    if (_showsKindTabs) ...<Widget>[
      const SizedBox(height: AppSpacing.md),
      DrinkKindTabs(
        kinds: widget.drinkKinds!,
        selected: _kind!,
        onSelected: _selectKind,
      ),
    ],
  ];

  List<DrinkSelection> get _visibleSuggestions =>
      !_hasResultsContext && _selectedDrink == null
      ? List<DrinkSelection>.unmodifiable(
          _suggestedDrinks.map(DrinkSelection.catalogMatch),
        )
      : const <DrinkSelection>[];

  Widget _buildSuggestions(
    List<DrinkSelection> suggestions, {
    bool scrollable = false,
  }) {
    // The list stands under the field with no name of its own.
    return DrinkSearchResults(
      key: const ValueKey<String>('drink-search-suggestions'),
      drinks: suggestions,
      selectedDrink: _selectedDrink,
      onDrinkSelected: _selectDrink,
      scrollable: scrollable,
    );
  }

  @override
  void dispose() {
    _results.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _vintage.dispose();
    _nonVintage.dispose();
    super.dispose();
  }

  void _handleFocusChanged() {
    if (_searchFocusNode.hasFocus) {
      _browsingResults = false;
      _searchChosenName();
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  /// A drink picked from the suggestions fills the field with its name
  /// without a search behind it. When the field is touched again that name
  /// is searched, so the list under it holds the drink and those like it
  /// instead of saying nothing matched.
  void _searchChosenName() {
    if (_selectedDrink == null ||
        _results.labelQueries.isNotEmpty ||
        _results.matches.isNotEmpty ||
        _results.searching) {
      return;
    }
    _results.search(_searchQuery, immediate: true, keepShown: true);
  }

  /// Typing keeps the results shown until the new ones come, and drops the
  /// label results; a running scan is left to finish and discarded.
  void _handleSearchChanged(String value) {
    setState(() => _selectedDrink = null);
    if (widget.catalogSearchGateway == null) return;
    _results.search(_searchQuery, keepShown: true);
  }

  void _clearSearch() {
    _searchController.clear();
    _selectedDrink = null;
    _browsingResults = false;
    _results.clear();
    // The keyboard comes back for the next name.
    _searchFocusNode.requestFocus();
  }

  Future<void> _scanLabel() async {
    final recognizer = widget.labelTextRecognizer;
    if (recognizer == null ||
        widget.catalogSearchGateway == null ||
        _results.labelScanning) {
      return;
    }
    final photo = await _pickLabelPhoto();
    if (photo == null || !mounted) return;
    _searchController.clear();
    _searchFocusNode.unfocus();
    _selectedDrink = null;
    _browsingResults = false;
    await _results.scanLabel(recognizer, photo);
    _chooseLikeliestOfLabel();
  }

  /// Searches again what failed; a label's search ends as a scan does.
  Future<void> _retrySearch() async {
    await _results.retry();
    _chooseLikeliestOfLabel();
  }

  /// The likeliest bottle of a label is chosen at once and asked about on
  /// the card; the other candidates stay listed under it.
  void _chooseLikeliestOfLabel() {
    if (!mounted || _results.labelQueries.isEmpty) return;
    if (_results.matches.firstOrNull case final best?) {
      _selectDrink(DrinkSelection.catalogMatch(best));
    }
  }

  /// The label's candidates besides the one on the card.
  List<DrinkSelection> get _otherLabelCandidates => <DrinkSelection>[
    if (_results.labelQueries.isNotEmpty)
      for (final drink in _results.matches)
        if (drink.id != _selectedDrink?.catalogId)
          DrinkSelection.catalogMatch(drink),
  ];

  /// Tests hand over a photo directly; the app opens the camera screen.
  Future<XFile?> _pickLabelPhoto() {
    final injected = widget.pickLabelPhoto;
    if (injected != null) return injected();
    return takeLabelPhoto(context);
  }

  void _loadMoreCatalogMatches() => unawaited(_results.loadMore(_searchQuery));

  // The chosen name fills the field and the result list closes until the
  // visitor edits the name again.
  void _selectDrink(DrinkSelection drink) {
    _pickQuery = _searchQuery.isEmpty || _results.labelQueries.isNotEmpty
        ? null
        : _searchQuery;
    _searchController.value = TextEditingValue(
      text: drink.displayName,
      selection: TextSelection.collapsed(offset: drink.displayName.length),
    );
    _vintage.clear();
    _nonVintage.value = true;
    setState(() {
      _selectedDrink = drink;
      _browsingResults = false;
    });
    _searchFocusNode.unfocus();
  }

  /// The year typed under a wine's name, or null for NV or no four digits.
  int? _typedVintage() {
    if (_nonVintage.value) return null;
    final year = int.tryParse(_vintage.text.trim());
    return year != null && year >= 1000 && year <= 2200 ? year : null;
  }

  void _submitSelectedDrink() {
    final selectedDrink = _selectedDrink;
    if (selectedDrink != null) {
      widget.discoveryEvents?.record(
        DiscoveryEvent.searchPick,
        DiscoverySurface.record,
        drinkId: selectedDrink.catalogId,
        query: _pickQuery,
      );
      _results.recordLabelPick(selectedDrink.catalogId);
      widget.onDrinkSelection(selectedDrink.withVintage(_typedVintage()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!AppLayout.isViewportReady(constraints)) {
          return const SizedBox.shrink();
        }

        final layout = AppScreenLayout.fromConstraints(constraints);
        final horizontalPadding = layout.horizontalPadding;
        final visibleDrinks = _visibleDrinks;
        final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

        if (!kIsWeb &&
            (_searchFocusNode.hasFocus ||
                keyboardVisible ||
                _browsingResults)) {
          return _buildFocusedSearch(
            horizontalPadding: horizontalPadding,
            visibleDrinks: visibleDrinks,
          );
        }

        final topContentBuilder = _searchQuery.isEmpty
            ? widget.topContentBuilder
            : null;
        final results = _hasResultsContext && _selectedDrink == null
            ? _buildResults(visibleDrinks)
            : null;
        final suggestions = _visibleSuggestions;
        // The results sit inside the page's own scroll here, so the page's
        // scroll asks for the next page.
        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (results != null && isNearScrollEnd(notification)) {
              _loadMoreCatalogMatches();
            }
            return false;
          },
          child: OnboardingStepScaffold(
            topContentBuilder: topContentBuilder,
            topPadding: topContentBuilder == null
                ? AppSpacing.xxl
                : AppSpacing.sm,
            title: widget.title,
            description: widget.description,
            descriptionStyle: AppTextStyles.recordingQuestionDescription,
            childrenBuilder: (context, layout) => <Widget>[
              _buildSearchField(),
              ..._buildKindTabs(),
              ..._buildSearchStatus(),
              const SizedBox(height: AppSpacing.sm),
              const SizedBox(height: AppSpacing.md),
              if (results != null) ...<Widget>[
                results,
                const SizedBox(height: AppSpacing.xl),
              ],
              if (suggestions.isNotEmpty) ...<Widget>[
                _buildSuggestions(suggestions),
                const SizedBox(height: AppSpacing.xl),
              ],
              if (_selectedDrink case final selected?) ...<Widget>[
                SelectedDrinkCard(
                  drink: selected.catalogDrink,
                  vintage: selected.catalogDrink.categoryKey == 'wine'
                      ? _vintage
                      : null,
                  nonVintage: _nonVintage,
                ),
                if (_otherLabelCandidates case final others
                    when others.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.xl),
                  const Text(
                    otherCandidatesTitle,
                    style: AppTextStyles.sectionTitle,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DrinkSearchResults(
                    key: const ValueKey<String>('label-other-candidates'),
                    drinks: others,
                    selectedDrink: null,
                    onDrinkSelected: _selectDrink,
                  ),
                ],
              ],
            ],
            primaryAction: OnboardingStepAction(
              label: '다음',
              trailingIcon: AppIconAsset.next,
              onPressed: _selectedDrink == null ? null : _submitSelectedDrink,
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchField() {
    // The intro above the question leaves once typing starts, which shifts
    // the field's position; the key keeps the same field and its focus.
    return KeyedSubtree(
      key: _searchFieldKey,
      child: AppTextField(
        key: const ValueKey<String>('drink-search-field'),
        controller: _searchController,
        focusNode: _searchFocusNode,
        autofocus: false,
        onChanged: _handleSearchChanged,
        textInputAction: TextInputAction.search,
        hintText: widget.searchHintText,
        variant: AppTextFieldVariant.search,
        isLoading: _results.requestInFlight || _results.labelScanning,
        onClear: _hasResultsContext ? _clearSearch : null,
        // Once a drink is picked, only the clear button stays, so a wrong
        // pick is one tap away from a fresh search.
        trailing: widget.labelTextRecognizer == null || _selectedDrink != null
            ? null
            : LabelScanButton(
                key: const ValueKey<String>('drink-search-label-button'),
                label: tasteFitLabelButtonLabel,
                onPressed: _results.labelScanning ? null : _scanLabel,
              ),
      ),
    );
  }

  /// Notes under the field: a failed catalog search, and what the label
  /// scan is doing or read. Progress shows inside the field itself.
  List<Widget> _buildSearchStatus() {
    return <Widget>[
      if (_results.failed) ...<Widget>[
        const SizedBox(height: AppSpacing.lg),
        AppCardError(
          message: '검색 서버 연결이 원활하지 않아요.',
          error: _results.failure,
          onRetry: _retrySearch,
        ),
      ],
      if (_results.labelScanning) ...const <Widget>[
        SizedBox(height: AppSpacing.xs),
        Text(tasteFitLabelReadingHint, style: AppTextStyles.modalBody),
      ],
      if (_results.labelHint case final hint?) ...<Widget>[
        const SizedBox(height: AppSpacing.xs),
        Text(hint, style: AppTextStyles.modalBody),
      ],
    ];
  }

  /// The matches, a spinner while the first ones are fetched, or one line
  /// when nothing matched.
  Widget _buildResults(
    List<DrinkSelection> visibleDrinks, {
    bool scrollable = false,
  }) {
    if (visibleDrinks.isNotEmpty) {
      return DrinkSearchNoted(
        note: _results.note,
        scrollable: scrollable,
        child: DrinkSearchResults(
          drinks: visibleDrinks,
          selectedDrink: _selectedDrink,
          onDrinkSelected: _selectDrink,
          scrollable: scrollable,
          onEndReached: _results.hasMore ? _loadMoreCatalogMatches : null,
          loadingMore: _results.loadingMore,
        ),
      );
    }
    if (_results.failed) {
      return const SizedBox.shrink();
    }
    // No rows to keep on screen yet, so the list's place says a search is
    // running: from the first key until the answer, the typing pause too.
    if (_results.searching) {
      return const Align(
        alignment: Alignment.topCenter,
        child: AppLoadingView(compact: true),
      );
    }
    final label = _results.labelQueries.isNotEmpty;
    // The label button in the field is easy to miss: the empty list offers
    // it again where the eye already is, as another try after a label.
    return AppEmptyView(
      action:
          widget.labelTextRecognizer == null ||
              widget.catalogSearchGateway == null
          ? null
          : AppSectionAction(
              key: const ValueKey<String>('drink-search-empty-label'),
              label: label ? labelRetakeLabel : tasteFitLabelButtonLabel,
              large: true,
              onPressed: _results.labelScanning ? null : _scanLabel,
            ),
      message: label
          ? (_results.labelBackSide
                ? tasteFitLabelBackSideHint
                : tasteFitLabelNoMatchHint)
          : _results.note ??
                (widget.labelTextRecognizer == null
                    ? '일치하는 술이 없어요. 다른 이름으로 검색해 보세요.'
                    : searchEmptyPhotoHint),
    );
  }

  Widget _buildFocusedSearch({
    required double horizontalPadding,
    required List<DrinkSelection> visibleDrinks,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        AppSpacing.md,
        horizontalPadding,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildSearchField(),
          ..._buildKindTabs(),
          ..._buildSearchStatus(),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            // Dragging the list puts the keyboard away; the list then stays
            // under the finger instead of the whole page coming back.
            child: NotificationListener<ScrollStartNotification>(
              onNotification: (notification) {
                if (notification.dragDetails != null) _browsingResults = true;
                return false;
              },
              child: !_hasResultsContext && _visibleSuggestions.isNotEmpty
                  ? _buildSuggestions(_visibleSuggestions, scrollable: true)
                  : !_hasResultsContext
                  ? const Center(
                      child: Text(
                        '마신 술의 이름이나 브랜드를 검색해 보세요.',
                        style: AppTextStyles.modalBody,
                      ),
                    )
                  : _buildResults(visibleDrinks, scrollable: true),
            ),
          ),
        ],
      ),
    );
  }
}
