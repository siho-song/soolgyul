part of '../taste_card_screen.dart';

// 웹 방문자가 카드 요약 바로 아래에서 가격대를 눌러 입맛 순위 1~5위를 보는
// 부분입니다. 1·2위는 가려 두고, 앱에서 보게 합니다.

/// Asks the server for the web visitor's price bands, and with [band] for
/// the best fitting bottles of that band's list.
typedef VisitorRankingAsk = Future<VisitorRankingView> Function({String? band});

/// The web visitor's ranking on the card: the bands come as the card opens,
/// and 상관없어요 is asked for on its own; a band touched brings its
/// ranking. Bands that cannot be had leave the card as it was, with the
/// app's peek ([unavailable]).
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

  /// The ranking of the band asked for last.
  VisitorRankingView? ranking;

  /// The band being asked for, while its ranking is on its way.
  String? asking;

  /// A band's bottles are on screen: the bar under the card speaks of the
  /// hidden places.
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
    // 상관없어요, last of the bands, takes every list: the card opens on it.
    if (bands.isNotEmpty) await pick(bands.last.key);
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

/// How many of the first places are hidden, for the app to show.
const _hiddenPlaces = 2;

/// Under the card's summary on the web: the price bands as chips, and the
/// bottles of the band touched that fit, the first two places blurred.
class _VisitorRankingSection extends StatelessWidget {
  const _VisitorRankingSection({required this.ranking, required this.onPick});

  final _VisitorRanking ranking;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final shown = ranking.ranking;
    final picked = ranking.asking ?? shown?.band;
    return Column(
      key: const ValueKey<String>('visitor-ranking'),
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
        if (ranking.bands.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              for (final band in ranking.bands)
                AppChip(
                  key: ValueKey<String>('price-band:${band.key}'),
                  label: band.label,
                  size: AppChipSize.filter,
                  variant: AppChipVariant.outline,
                  selected: band.key == picked,
                  onPressed: () => onPick(band.key),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        switch (shown) {
          _ when ranking.asking != null || ranking.bands.isEmpty =>
            const SizedBox(
              height: 132,
              child: Center(
                child: CircularProgressIndicator(color: _TasteCardColors.wine),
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
                _RankedDrink(
                  place: index + 1,
                  row: row,
                  hidden: index < _hiddenPlaces,
                ),
            ],
          ),
          null => const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: KeptText(
              '순위를 불러오지 못했어요.\n가격대를 눌러 다시 시도해 주세요.',
              key: ValueKey<String>('visitor-ranking-failed'),
              style: _TasteCardText.cardBody,
            ),
          ),
        },
        if (shown?.rows.isNotEmpty ?? false) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          const KeptText(
            '기록이 쌓일수록 순위가 더 정확해져요',
            style: _TasteCardText.cardBody,
          ),
        ],
      ],
    );
  }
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
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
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
