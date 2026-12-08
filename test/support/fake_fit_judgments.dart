import 'dart:typed_data';

import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';

/// Names the drinks of a photo of a list from its lines, as photo-drinks
/// would.
typedef PhotoNamer =
    Future<List<CatalogDrink>> Function(List<PhotoLine> lines, PhotoList kind);

/// Keeps judgments in memory, newest first, as the account would, and
/// holds their lists as the server does: a label is found by [catalog]
/// (its first drink only when sure), a photo of a list named by [photos],
/// each drink judged by [fit], and a list answers the drinks with a face,
/// best fit first. The drinks of a kept one are looked up in [catalog] by
/// id.
class FakeFitJudgments implements FitJudgments {
  FakeFitJudgments({
    List<FitJudgment> stored = const <FitJudgment>[],
    this.drinks = const <CatalogDrink>[],
    this.catalog,
    this.fit,
    this.photos,
  }) : stored = <FitJudgment>[...stored];

  final List<FitJudgment> stored;

  /// The drinks a kept judgment can hold, by id.
  final List<CatalogDrink> drinks;
  final CatalogSearchGateway? catalog;
  final TasteFitGateway? fit;
  final PhotoNamer? photos;

  final List<FitJudgmentSource?> askedSources = <FitJudgmentSource?>[];

  /// Each list's drinks with a face, in the order found.
  final Map<String, List<CatalogDrink>> _lists = <String, List<CatalogDrink>>{};
  final Map<String, bool> _leftOut = <String, bool>{};
  final Map<String, int> _revisions = <String, int>{};

  /// The labels sent, as the lines' text.
  final List<List<String>> labels = <List<String>>[];
  bool failLoad = false;
  bool failWrite = false;

  List<String> drinkIdsOf(String id) => <String>[
    for (final drink
        in _lists[id] ?? stored.firstWhere((j) => j.id == id).drinks)
      drink.id,
  ];

  @override
  Future<FitJudgmentsPage> judgments({
    FitJudgmentSource? source,
    int offset = 0,
    int limit = 20,
  }) async {
    askedSources.add(source);
    if (failLoad) throw StateError('offline');
    final kept = <FitJudgment>[
      for (final judgment in stored)
        if (source == null || judgment.source == source) judgment,
    ];
    return FitJudgmentsPage(
      judgments: kept.skip(offset).take(limit).toList(),
      total: kept.length,
    );
  }

  @override
  Future<FitListView> addLabel(
    String judgmentId,
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
  }) async {
    labels.add(<String>[for (final line in lines) line.text]);
    final LabelDrinks found;
    try {
      found = await catalog!.findLabelDrinks(
        lines,
        cut: cut,
        photo: photo,
        photoVector: photoVector,
      );
    } on CatalogSearchException catch (error) {
      throw FitListException(cause: error);
    }
    return _add(judgmentId, FitJudgmentSource.bottle, <CatalogDrink>[
      if (found.sure && found.drinks.isNotEmpty) found.drinks.first,
    ]);
  }

  /// How each photo sent read as a bottle; `null` for one sent as a list alone.
  final List<BottleOfPhoto?> bottles = <BottleOfPhoto?>[];

  @override
  Future<FitListView> addPhoto(
    String judgmentId,
    PhotoList kind,
    List<PhotoLine> lines, {
    BottleOfPhoto? bottle,
  }) async {
    bottles.add(bottle);
    return _add(
      judgmentId,
      kind == PhotoList.menu ? FitJudgmentSource.menu : FitJudgmentSource.album,
      await photos!(lines, kind),
    );
  }

  @override
  Future<FitListView> addDrink(
    String judgmentId,
    FitJudgmentSource source,
    String drinkId,
  ) => _add(judgmentId, source, <CatalogDrink>[_drink(drinkId)]);

  @override
  Future<FitListView> list(String judgmentId) async {
    if (failLoad) throw const FitListException();
    final held =
        _lists[judgmentId] ??
        stored.firstWhere((one) => one.id == judgmentId).drinks;
    return _view(judgmentId, held, await _judge(held));
  }

  Future<FitListView> _add(
    String judgmentId,
    FitJudgmentSource source,
    List<CatalogDrink> found,
  ) async {
    if (failWrite) throw const FitListException();
    final asked = await _judge(found);
    final list = _lists[judgmentId] ?? <CatalogDrink>[];
    // Every drink found is kept, as the server keeps it; one with no face
    // is also noted as left out.
    for (final drink in found) {
      if (!list.any((held) => held.id == drink.id)) list.add(drink);
      if (!(asked.verdictFor(drink.id)?.shown ?? false)) {
        _leftOut[judgmentId] = true;
      }
    }
    if (list.isEmpty && !(_leftOut[judgmentId] ?? false)) {
      return _view(judgmentId, list, asked);
    }
    _lists[judgmentId] = list;
    _revisions[judgmentId] = (_revisions[judgmentId] ?? 0) + 1;
    if (list.isNotEmpty) {
      stored.removeWhere((one) => one.id == judgmentId);
      stored.insert(
        0,
        FitJudgment(
          id: judgmentId,
          source: source,
          judgedAt: DateTime(2026, 11, 30),
          drinks: List<CatalogDrink>.of(list),
        ),
      );
    }
    return _view(judgmentId, list, await _judge(list));
  }

  Future<TasteFitResponse> _judge(List<CatalogDrink> drinks) async {
    try {
      return await fit!.judge(<String>[for (final drink in drinks) drink.id]);
    } on TasteFitGatewayException catch (error) {
      throw FitListException(cause: error);
    }
  }

  FitListView _view(
    String judgmentId,
    List<CatalogDrink> held,
    TasteFitResponse fit,
  ) {
    final found = <(int, FitListRowView)>[
      for (final (place, drink) in held.indexed)
        if (fit.verdictFor(drink.id) case final verdict?)
          (place, FitListRowView(drink: drink, verdict: verdict)),
    ];
    List<FitListRowView> ranked(Iterable<(int, FitListRowView)> rows) {
      final sorted = rows.toList()
        ..sort((a, b) {
          final byRank = a.$2.verdict.rank.compareTo(b.$2.verdict.rank);
          return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
        });
      return <FitListRowView>[for (final (_, row) in sorted) row];
    }

    return FitListView(
      judgmentId: judgmentId,
      revision: _revisions[judgmentId] ?? 0,
      hasCards: fit.hasCards,
      noCardsNote: fit.noCardsNote,
      rows: ranked(found.where((row) => row.$2.verdict.shown)),
      guessRows: ranked(
        found.where(
          (row) => !row.$2.verdict.shown && (row.$2.verdict.guessed ?? false),
        ),
      ),
      unjudgedRows: <FitListRowView>[
        for (final (_, row) in found)
          if (!row.verdict.shown && !(row.verdict.guessed ?? false)) row,
      ],
      leftOut: _leftOut[judgmentId] ?? false,
    );
  }

  CatalogDrink _drink(String id) => drinks.firstWhere(
    (drink) => drink.id == id,
    orElse: () =>
        CatalogDrink(id: id, displayName: id, category: DrinkCategory.other),
  );

  @override
  Future<void> deleteJudgments(List<String> judgmentIds) async {
    if (failWrite) throw StateError('offline');
    stored.removeWhere((one) => judgmentIds.contains(one.id));
  }

  @override
  Future<void> clearJudgments() async {
    if (failWrite) throw StateError('offline');
    stored.clear();
  }
}
