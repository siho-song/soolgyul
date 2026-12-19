part of '../taste_card_screen.dart';

// 웹 방문자가 카드 아래에서 가격대를 고르고 입맛 순위 1~3위를 보는 부분입니다.

/// Asks the server for the web visitor's price bands, and with [band] for
/// the best fitting bottles of that band's list.
typedef VisitorRankingAsk = Future<VisitorRankingView> Function({String? band});

/// The web visitor's ranking under the card: the bands come as the card
/// opens; a band picked brings its three best fits. Bands that cannot be
/// had leave the card as it was, with the app's peek ([unavailable]).
class _VisitorRanking extends ChangeNotifier {
  _VisitorRanking(this._ask) {
    unawaited(_offer());
  }

  final VisitorRankingAsk _ask;
  var _disposed = false;

  /// Cheapest first, 상관없어요 last; empty until they come.
  List<PriceBand> bands = const <PriceBand>[];

  /// The bands could not be had, or the drink's 주종 has none.
  bool unavailable = false;

  /// The ranking of the band picked last.
  VisitorRankingView? ranking;

  /// The band being asked for, while its ranking is on its way.
  String? asking;

  /// A band's bottles are on screen: the bar under the card opens the app.
  bool get ranked => asking == null && (ranking?.rows.isNotEmpty ?? false);

  Future<void> _offer() async {
    try {
      final view = await _ask();
      if (_disposed) return;
      bands = view.bands;
      unavailable = view.bands.isEmpty;
    } on Object {
      if (_disposed) return;
      unavailable = true;
    }
    notifyListeners();
  }

  /// Asks for [band]'s ranking; false when it could not be had, which
  /// leaves the ranking shown before.
  Future<bool> pick(String band) async {
    asking = band;
    notifyListeners();
    try {
      final view = await _ask(band: band);
      if (_disposed) return true;
      ranking = view;
      return true;
    } on Object {
      return false;
    } finally {
      if (!_disposed) {
        asking = null;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Under the card on the web: before a band is picked it says the record
/// just made will pick the drinks, over the blurred stand-ins; with a band
/// picked, the bottles of that band that fit, and blurred places under them
/// down to the fifth, for the rest of the ranking the app shows.
class _VisitorRankingSection extends StatelessWidget {
  const _VisitorRankingSection({
    required this.ranking,
    required this.onPick,
    super.key,
  });

  final _VisitorRanking ranking;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final shown = ranking.ranking;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xxl,
        AppSpacing.xl,
        AppSpacing.xxl,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('내게 맞는 술 찾기', style: _TasteCardText.cardTitle),
          const SizedBox(height: AppSpacing.xxs),
          KeptText(
            shown?.heading ??
                '방금 남긴 기록으로 입맛에 맞는 술을 골라 드릴게요.\n'
                    '기록이 쌓일수록 더 정확해져요.',
            key: const ValueKey<String>('visitor-ranking-heading'),
            style: _TasteCardText.cardBody,
          ),
          const SizedBox(height: AppSpacing.md),
          _RankingBox(
            child: switch (shown) {
              _ when ranking.asking != null => const SizedBox(
                height: 132,
                child: Center(
                  child: CircularProgressIndicator(
                    color: _TasteCardColors.wine,
                  ),
                ),
              ),
              final shown? when shown.rows.isEmpty => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: KeptText(
                  '이 가격대에서는 아직 골라 드릴 술이 없어요.\n'
                  '다른 가격대를 골라 보세요.',
                  key: ValueKey<String>('visitor-ranking-none'),
                  style: _TasteCardText.cardBody,
                ),
              ),
              final shown? => Column(
                children: <Widget>[
                  for (final (index, row) in shown.rows.indexed)
                    _RankedDrink(place: index + 1, row: row),
                  for (
                    var place = shown.rows.length + 1;
                    place <= _rankingPlaces;
                    place++
                  )
                    _HiddenRankedDrink(place: place),
                ],
              ),
              null => Semantics(
                button: true,
                label: '가격대 고르고 내 술 보기',
                excludeSemantics: true,
                child: GestureDetector(
                  key: const ValueKey<String>('top-drink-teaser'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onPick,
                  child: const _BlurredRows(),
                ),
              ),
            },
          ),
          if (shown != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            const KeptText(
              '기록이 쌓일수록 순위가 더 정확해져요',
              style: _TasteCardText.cardBody,
            ),
          ],
        ],
      ),
    );
  }
}

/// How many places the ranking box shows, the hidden ones included.
const _rankingPlaces = 5;

class _RankingBox extends StatelessWidget {
  const _RankingBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(AppRadii.compactCard),
      border: Border.all(color: _TasteCardColors.ticketLine),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: child,
    ),
  );
}

/// One of the three: its place, its photo, its name and kind, and the face
/// of its verdict.
class _RankedDrink extends StatelessWidget {
  const _RankedDrink({required this.place, required this.row});

  final int place;
  final FitListRowView row;

  @override
  Widget build(BuildContext context) {
    final drink = row.drink;
    return Padding(
      key: ValueKey<String>('visitor-ranked:${drink.id}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: AppSizes.iconXxl,
            child: Text('$place위', style: _TasteCardText.cardTitle),
          ),
          const SizedBox(width: AppSpacing.sm),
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
          const SizedBox(width: AppSpacing.sm),
          TasteFitRowBadge(row.verdict.badge),
        ],
      ),
    );
  }
}

/// A place of the ranking left for the app: shaped like a bottle's row,
/// drawn under the blur, and silent to a screen reader; no real drink is
/// named.
class _HiddenRankedDrink extends StatelessWidget {
  const _HiddenRankedDrink({required this.place});

  final int place;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: AppSizes.iconXxl,
            child: Text('$place위', style: _TasteCardText.cardTitle),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
              child: const Row(
                children: <Widget>[
                  DrinkResultPhoto(url: null, selected: false, size: 44),
                  SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('입맛에 맞는 술', style: _TasteCardText.cardTitle),
                        Text('앱에서 볼 수 있어요', style: AppTextStyles.caption),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Stand-ins drawn only under the blur, before a band is picked; no real
/// drink is named.
class _BlurredRows extends StatelessWidget {
  const _BlurredRows();

  static const _rows = <(String, String)>[
    ('1위', '입맛에 꼭 맞는 술'),
    ('2위', '그다음 잘 맞는 술'),
    ('3위', '함께 보면 좋은 술'),
  ];

  @override
  Widget build(BuildContext context) => Column(
    children: <Widget>[for (final (rank, name) in _rows) _row(rank, name)],
  );

  Widget _row(String rank, String name) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Row(
      children: <Widget>[
        SizedBox(
          width: AppSizes.iconXxl,
          child: Text(rank, style: _TasteCardText.cardTitle),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
            child: Row(
              children: <Widget>[
                const AppIcon(
                  AppIconAsset.wine,
                  size: AppSizes.iconMd,
                  color: _TasteCardColors.wineDeep,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(name, style: _TasteCardText.cardBody)),
                const Text('98%', style: _TasteCardText.cardTitle),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// The sheet the price band is picked in: one chip each, 상관없어요 last,
/// and the button that asks for the band's ranking. It gives the band's key,
/// or null when closed.
class _BandSheet extends StatefulWidget {
  const _BandSheet({required this.ranking});

  final _VisitorRanking ranking;

  @override
  State<_BandSheet> createState() => _BandSheetState();
}

class _BandSheetState extends State<_BandSheet> {
  late String? _band = widget.ranking.ranking?.band;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.ranking,
    builder: (context, _) {
      final bands = widget.ranking.bands;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: appSheetPadding(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const AppSheetHeading(title: '어느 가격대에서 찾아 드릴까요?'),
              const SizedBox(height: AppSpacing.xxl),
              if (bands.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: _TasteCardColors.wine,
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    for (final band in bands)
                      AppChip(
                        key: ValueKey<String>('price-band:${band.key}'),
                        label: band.label,
                        size: AppChipSize.filter,
                        variant: AppChipVariant.outline,
                        selected: band.key == _band,
                        onPressed: () => setState(() => _band = band.key),
                      ),
                  ],
                ),
              const SizedBox(height: AppSpacing.xxxl),
              AppButton(
                key: const ValueKey<String>('price-band-confirm'),
                label: '이 가격대로 보기',
                onPressed: _band == null
                    ? null
                    : () => Navigator.of(context).pop(_band),
                variant: AppButtonVariant.accent,
                size: AppButtonSize.sheet,
              ),
            ],
          ),
        ),
      );
    },
  );
}
