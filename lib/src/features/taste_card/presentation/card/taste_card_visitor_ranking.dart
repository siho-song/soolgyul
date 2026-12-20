part of '../taste_card_screen.dart';

// 웹 방문자가 하단 버튼으로 여는 입맛 순위 시트입니다. 가격대 칩을 누르며
// 1~5위를 보고, 1·2위는 가려 두어 앱에서 보게 합니다.

/// Asks the server for the web visitor's price bands, and with [band] for
/// the best fitting bottles of that band's list.
typedef VisitorRankingAsk = Future<VisitorRankingView> Function({String? band});

/// The web visitor's ranking: the bands come as the card opens; the sheet,
/// once opened, asks for the band the server opens on, and a chip for its
/// own. Bands that cannot be had leave the card as it was, with the app's
/// peek ([unavailable]).
class _VisitorRanking extends ChangeNotifier {
  _VisitorRanking(this._ask) {
    unawaited(_offer());
  }

  final VisitorRankingAsk _ask;
  var _disposed = false;

  /// Cheapest first, 상관없어요 last; empty until they come.
  List<PriceBand> bands = const <PriceBand>[];

  /// The band the sheet opens on.
  String? _openingBand;

  /// The card's 주종 key; null until the bands come.
  String? _kind;

  /// The bands could not be had, or the drink's 주종 has none.
  bool unavailable = false;

  /// The band asked for last.
  String? selected;

  /// The ranking of [selected]; null while it is asked for or when it
  /// could not be had.
  VisitorRankingView? ranking;

  /// [selected]'s ranking is on its way.
  bool asking = false;

  /// [selected]'s ranking could not be had.
  bool failed = false;

  /// Whether the sheet was opened, so the bands' arrival asks for the first
  /// ranking.
  var _opened = false;

  /// Counts the asks, so only the band asked for last is shown.
  var _turn = 0;

  /// The 주종 and band the sheet shows, for the app to open on; null
  /// before a band is picked.
  TasteCardClaimRanking? get shown => switch ((_kind, selected)) {
    (final kind?, final band?) => (kind: kind, band: band),
    _ => null,
  };

  Future<void> _offer() async {
    try {
      final view = await _ask();
      if (_disposed) return;
      bands = view.bands;
      _kind = view.kind;
      _openingBand = view.openingBand ?? view.bands.firstOrNull?.key;
      unavailable = view.bands.isEmpty;
    } on Object {
      if (_disposed) return;
      unavailable = true;
    }
    notifyListeners();
    if (_opened) _askFirst();
  }

  /// The sheet opened: its first ranking is asked for, or asked again after
  /// one that could not be had.
  void open() {
    _opened = true;
    _askFirst();
  }

  void _askFirst() {
    if (selected != null && !failed) return;
    if (selected ?? _openingBand case final band?) unawaited(pick(band));
  }

  /// Asks for [band]'s ranking.
  Future<void> pick(String band) async {
    final turn = ++_turn;
    selected = band;
    ranking = null;
    asking = true;
    failed = false;
    notifyListeners();
    VisitorRankingView? view;
    try {
      view = await _ask(band: band);
    } on Object {
      view = null;
    }
    if (_disposed || turn != _turn) return;
    ranking = view;
    asking = false;
    failed = view == null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// How many of the first places are hidden, for the app to show.
const _hiddenPlaces = 2;

/// Under the sheet's button on an iPhone: the card reaches the app only if
/// the paste the phone asks about on the app's first run is allowed.
const pasteHint = '앱을 처음 열 때 \'붙여넣기 허용\'을 누르면 방금 만든 술결이 앱으로 들어와요';

/// The sheet the bar under the card opens on the web: the price bands as
/// one scrolling row of chips, the bottles of the band picked that fit,
/// the first two places blurred, and under them the button that opens the
/// app.
class _RankingSheet extends StatelessWidget {
  const _RankingSheet({required this.ranking, required this.onOpenApp});

  final _VisitorRanking ranking;
  final VoidCallback onOpenApp;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ranking,
    builder: (context, _) {
      final shown = ranking.ranking;
      return SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sheetX,
                      ),
                      child: AppSheetHeading(
                        key: const ValueKey<String>('visitor-ranking-heading'),
                        title: '내 입맛에 맞는 술 순위',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (ranking.bands.isNotEmpty) _bandChips(),
                    const SizedBox(height: AppSpacing.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sheetX,
                      ),
                      child: ConstrainedBox(
                        // About five rows tall, so the sheet keeps its
                        // height while a band is asked for.
                        constraints: const BoxConstraints(minHeight: 280),
                        child: _rows(shown),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sheetX,
                AppSpacing.md,
                AppSpacing.sheetX,
                AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AppButton(
                    key: const ValueKey<String>('ranking-open-app-button'),
                    label: '앱에서 확인하기',
                    onPressed: onOpenApp,
                    variant: AppButtonVariant.accent,
                    size: AppButtonSize.sheet,
                  ),
                  // An iPhone hands the card over by the clipboard, which
                  // the phone asks to allow on the app's first run.
                  if (Theme.of(context).platform == TargetPlatform.iOS) ...[
                    const SizedBox(height: AppSpacing.xs),
                    const KeptText(
                      pasteHint,
                      key: ValueKey<String>('ranking-paste-hint'),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.caption,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _bandChips() => SingleChildScrollView(
    key: const ValueKey<String>('price-bands'),
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sheetX),
    child: Row(
      children: <Widget>[
        for (final (index, band) in ranking.bands.indexed) ...<Widget>[
          if (index > 0) const SizedBox(width: AppSpacing.sm),
          AppChip(
            key: ValueKey<String>('price-band:${band.key}'),
            label: band.label,
            size: AppChipSize.filter,
            variant: AppChipVariant.outline,
            selected: band.key == ranking.selected,
            onPressed: () => unawaited(ranking.pick(band.key)),
          ),
        ],
      ],
    ),
  );

  Widget _rows(VisitorRankingView? shown) => switch (shown) {
    _ when ranking.failed || ranking.unavailable => const _SheetNotice(
      '순위를 불러오지 못했어요.\n가격대를 다시 눌러 주세요.',
      key: ValueKey<String>('visitor-ranking-failed'),
    ),
    final shown? when shown.rows.isEmpty => const _SheetNotice(
      '이 가격대에서는 아직 골라 드릴 술이 없어요.\n다른 가격대를 골라 보세요.',
      key: ValueKey<String>('visitor-ranking-none'),
    ),
    final shown? => Column(
      children: <Widget>[
        for (final (index, row) in shown.rows.indexed)
          _RankedDrink(
            place: index + 1,
            row: row,
            hidden: index < _hiddenPlaces,
          ),
        const SizedBox(height: AppSpacing.xs),
        const KeptText(
          '기록이 쌓이면 더 정확해지고 딱 맞는 술이 늘어날 수 있어요',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption,
        ),
      ],
    ),
    null => const SizedBox(
      height: 280,
      child: Center(
        child: CircularProgressIndicator(color: _TasteCardColors.wine),
      ),
    ),
  };
}

/// A line in the sheet where the bottles would be.
class _SheetNotice extends StatelessWidget {
  const _SheetNotice(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
    child: KeptText(
      text,
      textAlign: TextAlign.center,
      style: _TasteCardText.cardBody,
    ),
  );
}

/// One place of the ranking: its place, its photo, its name and kind, and
/// the face of its verdict. A [hidden] place keeps its place and face but
/// draws the photo and the name under the blur, silent to a screen reader.
class _RankedDrink extends StatelessWidget {
  const _RankedDrink({
    required this.place,
    required this.row,
    required this.hidden,
  });

  final int place;
  final FitListRowView row;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final drink = row.drink;
    final named = Row(
      children: <Widget>[
        DrinkResultPhoto(url: drink.photoUrl, selected: false, size: 44),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              KeptText(
                drink.displayName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _TasteCardText.cardTitle,
              ),
              if (drink.styleLabel case final kind?)
                Text(
                  kind,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption,
                ),
            ],
          ),
        ),
      ],
    );
    return Padding(
      key: ValueKey<String>('visitor-ranked:${drink.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: AppSizes.iconXxl,
            child: Text('$place위', style: _TasteCardText.cardTitle),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: hidden
                ? ExcludeSemantics(
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                      child: named,
                    ),
                  )
                : named,
          ),
          const SizedBox(width: AppSpacing.sm),
          TasteFitRowBadge(row.verdict.badge),
        ],
      ),
    );
  }
}
