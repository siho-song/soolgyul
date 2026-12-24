import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../design/app_layout.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../navigation/app_router.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/app_top_bar.dart';
import '../../../widgets/kept_text.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../catalog/data/catalog_place_names.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import 'widgets/drink_list_card.dart';
import 'widgets/drink_result_photo.dart';
import 'widgets/drink_search_results.dart';
import 'widgets/selected_drink_card.dart' show otherCandidatesTitle;

/// Whether a record of [drink] is asked its 빈티지.
bool isWine(CatalogDrink drink) =>
    (DrinkType.fromKey(drink.categoryKey) ?? drink.category.type) ==
    DrinkType.wine;

/// Opens the page that asks whether [drink] is the wine meant, with its
/// 빈티지. It stays under what [onConfirm] opens, so going back from the
/// record's questions leads to it.
Future<void> openWineConfirm(
  BuildContext context, {
  required CatalogDrink drink,
  required ValueChanged<DrinkSelection> onConfirm,
  List<CatalogDrink> others = const <CatalogDrink>[],
  CatalogSearchGateway? catalog,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => WineConfirmScreen(
      drink: drink,
      others: others,
      catalog: catalog,
      onConfirm: onConfirm,
    ),
  ),
);

/// 찾으시는 와인이 맞나요?: the bottle with what tells it from others, NV or
/// the year on its label, and under it what else a label photo may show.
class WineConfirmScreen extends StatefulWidget {
  const WineConfirmScreen({
    required this.drink,
    required this.onConfirm,
    this.others = const <CatalogDrink>[],
    this.catalog,
    super.key,
  });

  final CatalogDrink drink;

  /// The other drinks a label photo may show; none for a searched wine.
  final List<CatalogDrink> others;

  /// Answers the maker and the grapes; without it neither is shown.
  final CatalogSearchGateway? catalog;
  final ValueChanged<DrinkSelection> onConfirm;

  @override
  State<WineConfirmScreen> createState() => _WineConfirmScreenState();
}

class _WineConfirmScreenState extends State<WineConfirmScreen> {
  static const _factsWait = Duration(seconds: 6);
  static final _fourDigitYear = RegExp(r'^(19|20)\d\d$');

  late CatalogDrink _drink = widget.drink;
  final TextEditingController _year = TextEditingController();
  final FocusNode _yearFocus = FocusNode();
  bool _hasYear = false;

  DrinkFacts? _facts;
  bool _readingFacts = false;

  AppRouter? _router;
  bool Function()? _pageStepBack;

  @override
  void initState() {
    super.initState();
    _year.addListener(_rebuild);
    unawaited(_readFacts());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = AppRouterScope.maybeOf(context);
    if (router == null || router == _router) return;
    _router = router;
    _pageStepBack = router.browserStepBack;
    router.browserStepBack = _browserStepBack;
  }

  @override
  void dispose() {
    if (_router case final router?
        when router.browserStepBack == _browserStepBack) {
      router.browserStepBack = _pageStepBack;
    }
    _year.dispose();
    _yearFocus.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  /// The search and this page share one address: the browser's back leads
  /// from here to the search, not past it.
  bool _browserStepBack() {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
      return _pageStepBack?.call() ?? false;
    }
    Navigator.of(context).pop();
    return true;
  }

  /// Fills in the maker and the grapes. The page never waits for them: a
  /// slow or failed read leaves their rows out.
  Future<void> _readFacts() async {
    final catalog = widget.catalog;
    if (catalog == null) return;
    final asked = _drink.id;
    _readingFacts = true;
    DrinkFacts? facts;
    try {
      facts = await catalog.drinkFacts(asked).timeout(_factsWait);
    } on Exception {
      // The gateway has reported what is worth reporting.
    }
    if (!mounted || asked != _drink.id) return;
    setState(() {
      _facts = facts;
      _readingFacts = false;
    });
  }

  void _choose({required bool hasYear}) {
    if (hasYear == _hasYear) return;
    setState(() => _hasYear = hasYear);
    if (hasYear) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _yearFocus.requestFocus();
      });
    } else {
      _year.clear();
      _yearFocus.unfocus();
    }
  }

  /// Another drink of the label's: a wine takes this one's place, any other
  /// goes on without a question.
  void _takeOther(CatalogDrink other) {
    if (!isWine(other)) {
      widget.onConfirm(DrinkSelection.catalogMatch(other));
      return;
    }
    _yearFocus.unfocus();
    _year.clear();
    setState(() {
      _drink = other;
      _hasYear = false;
      _facts = null;
    });
    unawaited(_readFacts());
  }

  void _confirm() {
    _yearFocus.unfocus();
    widget.onConfirm(
      DrinkSelection.catalogMatch(
        _drink,
        vintageYear: _hasYear ? int.parse(_year.text) : null,
      ),
    );
  }

  List<CatalogDrink> get _others => <CatalogDrink>[
    if (widget.others.isNotEmpty)
      for (final drink in <CatalogDrink>[widget.drink, ...widget.others])
        if (drink.id != _drink.id) drink,
  ];

  @override
  Widget build(BuildContext context) {
    final others = _others;
    final ready = !_hasYear || _fourDigitYear.hasMatch(_year.text);
    const side = AppLayout.contentHorizontalPadding;
    return AppPaperScaffold(
      appBar: AppTopBar.back(onPressed: () => Navigator.of(context).pop()),
      body: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  side,
                  AppSpacing.sm,
                  side,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const KeptText(
                      '찾으시는 와인이 맞나요?',
                      style: AppTextStyles.searchTitle,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    _wineCard(),
                    if (others.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxl),
                      const Text(
                        otherCandidatesTitle,
                        style: AppTextStyles.cardTitle,
                      ),
                      const SizedBox(height: AppSpacing.s10),
                      DrinkSearchResults(
                        key: const ValueKey<String>('label-other-candidates'),
                        drinks: <DrinkSelection>[
                          for (final drink in others)
                            DrinkSelection.catalogMatch(drink),
                        ],
                        selectedDrink: null,
                        onDrinkSelected: (chosen) =>
                            _takeOther(chosen.catalogDrink),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                side,
                AppSpacing.sm,
                side,
                AppSpacing.xxl,
              ),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 120,
                    child: AppButton(
                      label: '다시 찾기',
                      variant: AppButtonVariant.soft,
                      size: AppButtonSize.prominent,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppButton(
                      label: '네, 맞아요',
                      size: AppButtonSize.prominent,
                      onPressed: ready ? _confirm : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wineCard() => Container(
    decoration: DrinkListCard.decoration,
    padding: const EdgeInsets.all(AppSpacing.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            _BottlePhoto(url: _drink.photoUrl),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  KeptText(
                    _drink.displayName,
                    style: AppTextStyles.wineConfirmName,
                  ),
                  if (_drink.styleLabel case final kind?) ...<Widget>[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(kind, style: AppTextStyles.wineConfirmKind),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        const _Line(),
        for (final (index, row) in _rows().indexed) ...<Widget>[
          if (index > 0) const _Line(),
          row,
        ],
        if (_rows().isNotEmpty) const _Line(),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: <Widget>[
            Expanded(
              child: _VintageChoice(
                key: const ValueKey<String>('wine-confirm-nv'),
                title: 'NV',
                note: '라벨에 연도 없음',
                selected: !_hasYear,
                onTap: () => _choose(hasYear: false),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _VintageChoice(
                key: const ValueKey<String>('wine-confirm-vintage'),
                title: '빈티지',
                note: '라벨에 연도 있음',
                selected: _hasYear,
                onTap: () => _choose(hasYear: true),
              ),
            ),
          ],
        ),
        if (_hasYear) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          AppTextField(
            key: const ValueKey<String>('wine-confirm-year'),
            controller: _year,
            focusNode: _yearFocus,
            hintText: '연도를 적어 주세요 (예: 2021)',
            textAlign: TextAlign.center,
            textStyle: AppTextStyles.wineConfirmYear,
            verticalPadding: AppSpacing.s14,
            borderColor: AppColors.actionPrimary,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
          ),
        ],
      ],
    ),
  );

  /// What is known of the wine, a row each; what is not known has none.
  /// The maker's and the grapes' rows hold their place while they are read.
  List<Widget> _rows() {
    final facts = _facts;
    final grapes = facts?.grapes.join(', ') ?? '';
    return <Widget>[
      if (_readingFacts)
        const _FactRow(label: '생산자')
      else if (facts?.producer case final producer?)
        _FactRow(label: '생산자', value: producer),
      if (CatalogPlaceNames.place(
            countryCode: _drink.countryCode,
            regionPath: _drink.region,
          )
          case final place?)
        _FactRow(label: '생산지', value: place),
      if (_readingFacts)
        const _FactRow(label: '품종')
      else if (grapes.isNotEmpty)
        _FactRow(label: '품종', value: grapes),
      if (_drink.abvLabel case final abv?) _FactRow(label: '도수', value: abv),
    ];
  }
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, thickness: 1, color: AppColors.borderSubtle);
}

/// One fact; without a [value] yet, a faint bar in its place.
class _FactRow extends StatelessWidget {
  const _FactRow({required this.label, this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 58,
          child: Text(label, style: AppTextStyles.wineConfirmKind),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: value == null
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 96,
                    height: 12,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(AppRadii.xs),
                    ),
                  ),
                )
              : KeptText(value!, style: AppTextStyles.wineConfirmFact),
        ),
      ],
    ),
  );
}

/// The bottle's photo on the card's white, or the wine picture on its tile.
class _BottlePhoto extends StatelessWidget {
  const _BottlePhoto({required this.url});

  static const _size = Size(80, 100);

  final String? url;

  @override
  Widget build(BuildContext context) {
    final picture = ColoredBox(
      color: AppColors.lineupWine,
      child: Center(
        child: Image.asset(
          'assets/icons/drinks/wine.webp',
          width: 58,
          height: 78,
          excludeFromSemantics: true,
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.listPhoto),
      child: SizedBox.fromSize(
        size: _size,
        child: url == null
            ? picture
            : Image(
                image: DrinkResultPhoto.imageFor(
                  url!,
                  pixelRatio: MediaQuery.devicePixelRatioOf(context),
                  size: _size.height,
                ),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => picture,
              ),
      ),
    );
  }
}

class _VintageChoice extends StatelessWidget {
  const _VintageChoice({
    required this.title,
    required this.note,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String title;
  final String note;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? AppColors.selectedSoft : AppColors.surfaceCanvas,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.listPhoto),
        side: selected
            ? const BorderSide(color: AppColors.actionPrimary, width: 1.5)
            : const BorderSide(color: AppColors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                title,
                style: AppTextStyles.drinkListName.copyWith(
                  color: selected ? AppColors.actionPrimary : null,
                ),
              ),
              Text(note, style: AppTextStyles.drinkListFacts),
            ],
          ),
        ),
      ),
    ),
  );
}
