import '../../../core/catalog/drink_type.dart';
import '../../../core/contract/api.g.dart';
import '../../catalog/data/catalog_drink.dart';
import 'taste_fit_gateway.dart';
import 'taste_fit_verdict.dart';

/// The fit check through the contract: a list judged in one call, and the
/// search, the suggestions and the saved drinks with the verdicts already
/// on them, in the server's order.
class ContractTasteFitGateway implements TasteFitGateway {
  const ContractTasteFitGateway(this._api);

  final SoolgyulApi _api;

  @override
  Future<TasteFitResponse> judge(List<String> productIds) => _asked(
    () async =>
        TasteFitResponse.of(await _api.judgeTasteFit(drinkIds: productIds)),
  );

  @override
  Future<FitSearchPage> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) => _asked(() async {
    final page = await _api.searchDrinksWithFit(
      query: query.length > SoolgyulApi.searchDrinksWithFitQueryMaxLength
          ? query.substring(0, SoolgyulApi.searchDrinksWithFitQueryMaxLength)
          : query,
      offset: offset < 0 ? 0 : offset,
      kind: kind?.key,
    );
    return FitSearchPage(
      rows: _rows(page.rows),
      hasCards: page.hasCards,
      noCardsNote: page.noCardsNote,
      note: page.note,
      hasMore: page.hasMore,
    );
  });

  @override
  Future<FitRowsView> suggested({DrinkType? kind}) => _asked(() async {
    final answer = await _api.getSuggestedDrinksWithFit(kind: kind?.key);
    return FitRowsView(
      rows: _rows(answer.rows),
      hasCards: answer.hasCards,
      noCardsNote: answer.noCardsNote,
    );
  });

  @override
  Future<SavedFitPage> saved({int offset = 0, String? kind}) =>
      _asked(() async {
        final page = await _api.getMySavedDrinksWithFit(
          offset: offset,
          kind: kind,
        );
        return SavedFitPage(
          rows: _rows(page.rows),
          hasCards: page.hasCards,
          noCardsNote: page.noCardsNote,
          total: page.total,
        );
      });

  @override
  Future<List<LineupCard>> lineups() => _asked(
    () async => List<LineupCard>.unmodifiable(<LineupCard>[
      for (final lineup in await _api.getHomeLineups())
        // A 주종 this app does not know has no card.
        if (DrinkType.fromKey(lineup.kind) case final kind?)
          LineupCard(
            key: lineup.key,
            kind: kind,
            note: lineup.note,
            count: lineup.count,
            photos: <String>[
              for (final photo in lineup.photos) ?_api.url(photo),
            ],
          ),
    ]),
  );

  @override
  Future<LineupFitView> lineup(String key, {String? band}) => _asked(() async {
    final list = await _api.getHomeLineupWithFit(key: key, band: band);
    return LineupFitView(
      kind: DrinkType.fromKey(list.kind),
      note: list.note,
      rows: _rows(list.rows),
      guessRows: _rows(list.guessRows),
      hasCards: list.hasCards,
      noCardsNote: list.noCardsNote,
      bands: list.bands ?? const <PriceBand>[],
      band: list.band,
    );
  });

  @override
  Future<VisitorRankingView> visitorRanking({
    required String resultId,
    required String sessionId,
    required String ticket,
    String? band,
  }) => _asked(() async {
    final answer = await _api.getVisitorBandRanking(
      resultId: resultId,
      anonymousSessionId: sessionId,
      conversionToken: ticket,
      band: band,
    );
    return VisitorRankingView(
      bands: List<PriceBand>.unmodifiable(answer.bands),
      kind: answer.kind,
      openingBand: answer.openingBand,
      band: answer.band,
      heading: answer.heading,
      rows: _rows(answer.rows),
    );
  });

  List<FitListRowView> _rows(List<FitListRow> rows) =>
      List<FitListRowView>.unmodifiable(<FitListRowView>[
        for (final row in rows)
          FitListRowView(
            drink: CatalogDrink.of(row.drink, _api),
            verdict: row.verdict,
          ),
      ]);

  static Future<T> _asked<T>(Future<T> Function() ask) async {
    try {
      return await ask();
    } on ApiFailure catch (failure) {
      throw TasteFitGatewayException(code: failure.code);
    } catch (error) {
      throw TasteFitGatewayException(cause: error);
    }
  }
}
