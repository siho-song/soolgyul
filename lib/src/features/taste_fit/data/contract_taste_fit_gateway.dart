import 'dart:async';

import '../../../core/catalog/drink_type.dart';
import '../../../core/contract/api.g.dart';
import '../../../core/saved_views.dart';
import '../../catalog/data/catalog_drink.dart';
import 'taste_fit_gateway.dart';
import 'taste_fit_verdict.dart';

/// The fit check through the contract: a list judged in one call, and the
/// search, the suggestions and the saved drinks with the verdicts already
/// on them, in the server's order.
class ContractTasteFitGateway
    implements TasteFitGateway, RemembersLineups, VisitorSearchGateway {
  ContractTasteFitGateway(this._api, {this.views});

  final SoolgyulApi _api;

  /// Where the home's last 인기 라인업 are kept for the next launch; `null`
  /// keeps none.
  final SavedViews? views;
  static const _savedLineups = 'home_lineups';

  List<LineupCard>? _lineups;
  FitRowsView? _suggested;

  @override
  List<LineupCard>? get rememberedLineups => _lineups;

  @override
  FitRowsView? get rememberedSuggested => _suggested;

  @override
  void forget() {
    _lineups = null;
    _suggested = null;
  }

  @override
  Future<List<LineupCard>?> keptLineups() async {
    final copy = await views?.read(_savedLineups);
    if (copy is! List) return null;
    try {
      final kept = _lineupCards(<HomeLineup>[
        for (final lineup in copy)
          HomeLineup.fromJson(Map<String, Object?>.from(lineup! as Map)),
      ]);
      return _lineups ??= kept;
    } on Object {
      // A copy kept in another shape is read again from the server.
      return null;
    }
  }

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
    final list = FitRowsView(
      rows: _rows(answer.rows),
      hasCards: answer.hasCards,
      noCardsNote: answer.noCardsNote,
    );
    if (kind == null) _suggested = list;
    return list;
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
  Future<List<LineupCard>> lineups() => _asked(() async {
    final read = await _api.getHomeLineups();
    unawaited(
      views?.write(_savedLineups, <Object?>[
        for (final lineup in read) lineup.toJson(),
      ]),
    );
    return _lineups = _lineupCards(read);
  });

  List<LineupCard> _lineupCards(List<HomeLineup> read) =>
      List<LineupCard>.unmodifiable(<LineupCard>[
        for (final lineup in read)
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
      ]);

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
    DrinkType? kind,
    String? band,
  }) => _asked(() async {
    final answer = await _api.getVisitorBandRanking(
      resultId: resultId,
      anonymousSessionId: sessionId,
      conversionToken: ticket,
      band: band,
      kind: kind?.key,
    );
    return VisitorRankingView(
      bands: List<PriceBand>.unmodifiable(answer.bands),
      kind: answer.kind,
      openingBand: answer.openingBand,
      band: answer.band,
      rows: _rows(answer.rows),
    );
  });

  @override
  Future<VisitorSearchView> visitorSearch({
    required String resultId,
    required String sessionId,
    required String ticket,
    required bool withSearch,
    required String action,
    String? drinkId,
  }) => _asked(() async {
    final state = await _api.visitorSearch(
      resultId: resultId,
      anonymousSessionId: sessionId,
      conversionToken: ticket,
      withSearch: withSearch,
      action: action,
      drinkId: drinkId,
    );
    return (
      withSearch: state.withSearch,
      result: _rows(state.rows).firstOrNull,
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
