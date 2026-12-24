import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/catalog/data/discovery_events.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_layout.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_text_recognizer.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';

/// Answers a label as a server sure of what its lines name: each line is
/// searched by itself ([search]), and the drinks of the first that finds
/// any are the answer, the first of them sure. Lists no 자주 찾는 술. For a
/// fake catalog that only says what a single search finds.
mixin SearchManyByOne implements CatalogSearchGateway {
  @override
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  }) async {
    final queries = <String>[for (final line in lines) line.text];
    for (final query in queries) {
      final found = await search(query);
      if (found.isEmpty) continue;
      return LabelDrinks(
        state: LabelFindState.sure,
        drinks: found.toList(growable: false),
        queries: queries,
      );
    }
    return LabelDrinks(state: LabelFindState.none, queries: queries);
  }

  @override
  Future<List<CatalogDrink>> suggestedDrinks({
    bool forEveryone = false,
    DrinkType? kind,
  }) async => const <CatalogDrink>[];

  /// Knows nobody's maker or grapes.
  @override
  Future<DrinkFacts> drinkFacts(String drinkId) async =>
      const DrinkFacts(producer: null, grapes: <String>[]);
}

/// Whether [drink] is of the 주종 [kind]; every drink is of no 주종 (null).
bool isOfKind(CatalogDrink drink, DrinkType? kind) =>
    kind == null ||
    (DrinkType.fromKey(drink.categoryKey) ?? drink.category.type) == kind;

/// A verdict as the server gives it: shown with a face unless [badge] is
/// none or the face is a [guessed] one, ranked by its face.
TasteFitVerdict fitVerdict(
  String drinkId,
  TasteFitBadge badge, {
  bool guessed = false,
  String headline = '',
  List<String> tags = const <String>[],
  String sentence = '',
  List<TasteFitGauge> gauges = const <TasteFitGauge>[],
  List<TasteFitFact> facts = const <TasteFitFact>[],
}) => TasteFitVerdict(
  drinkId: drinkId,
  badge: badge,
  shown: badge != TasteFitBadge.noInfo && !guessed,
  guessed: guessed,
  rank: badge.index,
  headline: headline,
  tags: tags,
  sentence: sentence,
  gauges: gauges,
  facts: facts,
);

/// The fit answer for [verdicts]; without cards it carries the server's
/// line in place of a verdict and shows no drink.
TasteFitResponse fitAnswer(
  List<TasteFitVerdict> verdicts, {
  bool hasCards = true,
}) => TasteFitResponse(
  hasCards: hasCards,
  noCardsNote: hasCards ? null : noCardsNote,
  verdicts: <String, TasteFitVerdict>{
    for (final verdict in verdicts)
      verdict.drinkId: hasCards
          ? verdict
          : fitVerdict(verdict.drinkId, TasteFitBadge.noInfo),
  },
);

/// What the server says in place of a verdict to a reader without a card.
const String noCardsNote = '첫 기록을 남기면 나와 잘 맞는지 확인할 수 있어요.';

/// Answers every search with the same drinks, those of the 주종 asked
/// for, and keeps the queries and the 주종 asked for.
class FakeCatalog with SearchManyByOne {
  FakeCatalog(this.results);

  final List<CatalogDrink> results;
  final List<String> queries = <String>[];

  /// The 주종 of each search, in order.
  final List<DrinkType?> kinds = <DrinkType?>[];

  /// The 주종 of each 자주 찾는 술 list asked for, in order.
  final List<DrinkType?> suggestedKinds = <DrinkType?>[];

  /// [results] as they are when they carry the server's note.
  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async {
    queries.add(query);
    kinds.add(kind);
    final page = results;
    if (kind != null) {
      return CatalogMatches(
        page.where((drink) => isOfKind(drink, kind)).toList(),
        note: page is CatalogMatches ? page.note : null,
      );
    }
    return page is CatalogMatches ? page : CatalogMatches(page);
  }

  /// The server's 자주 찾는 술 are the same drinks.
  @override
  Future<List<CatalogDrink>> suggestedDrinks({
    bool forEveryone = false,
    DrinkType? kind,
  }) async {
    suggestedKinds.add(kind);
    return results.where((drink) => isOfKind(drink, kind)).toList();
  }
}

/// Pages [all] twenty at a time by offset and keeps the offsets asked for.
class PagedFakeCatalog with SearchManyByOne {
  PagedFakeCatalog(this.all);

  final List<CatalogDrink> all;
  final List<int> offsets = <int>[];

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async {
    offsets.add(offset);
    return CatalogMatches(
      all.skip(offset).take(20).toList(),
      hasMore: offset + 20 < all.length,
    );
  }
}

/// Fails every search.
class FailingCatalog with SearchManyByOne {
  FailingCatalog({this.cause});

  /// What the search failed with; null for a refusal of the server's.
  final Object? cause;

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) {
    throw CatalogSearchException(cause: cause);
  }
}

/// Fails every search while [failing], then answers with [results]; keeps
/// every query either way.
class FlakyCatalog with SearchManyByOne {
  FlakyCatalog(this.results);

  final List<CatalogDrink> results;
  final List<String> queries = <String>[];
  bool failing = true;

  /// What a failing search failed with; null for a refusal of the server's.
  Object? cause;

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async {
    queries.add(query);
    if (failing) throw CatalogSearchException(cause: cause);
    return CatalogMatches(results);
  }
}

/// [texts] as one label read top to bottom: lines of one size under one
/// another.
List<ReadLine> labelLines(List<String> texts) => <ReadLine>[
  for (final (index, text) in texts.indexed)
    ReadLine(
      text: text,
      left: 0.3,
      top: 0.2 + index * 0.03,
      width: 0.4,
      height: 0.02,
    ),
];

/// Reads the same lines off every photo and keeps the photo paths.
class FakeLabelRecognizer implements LabelTextRecognizer {
  FakeLabelRecognizer(List<String> texts) : lines = labelLines(texts);

  FakeLabelRecognizer.placed(this.lines);

  final List<ReadLine> lines;
  final List<String> paths = <String>[];

  @override
  Future<List<ReadLine>> recognizeLines(String imagePath) async {
    paths.add(imagePath);
    return lines;
  }
}

/// A drink the detector finds and what its cut-out reads.
typedef BottleCut = ({BottleBox box, List<ReadLine> lines});

/// A bottle most of the photo's height standing [left] of its width in,
/// that reads [texts].
BottleCut bottleCut(double left, List<String> texts) => (
  box: BottleBox(left: left, top: 0.1, right: left + 0.3, bottom: 0.9),
  lines: labelLines(texts),
);

/// Finds [bottles] in every photo (fails when `null`), reads each as its
/// lines, reads [wholeTexts] when the photo is read whole, and hands the
/// judge [jpeg] as the bottle's photo (fails when `null`).
class FakeBottleReader implements LabelTextRecognizer, LabelBottleReader {
  FakeBottleReader(
    this.bottles, {
    this.wholeTexts = const <String>['THE BALVENIE', 'DoubleWood 12'],
    this.jpeg = const <int>[0xFF, 0xD8],
  });

  final List<BottleCut>? bottles;
  final List<String> wholeTexts;
  final List<int>? jpeg;
  final List<BottleBox> read = <BottleBox>[];

  /// The bottle each photo for the judge was cut to; `null` for the one the
  /// phone chose itself.
  final List<BottleBox?> photographed = <BottleBox?>[];
  int wholeReads = 0;

  @override
  Future<List<BottleBox>> findBottles(String imagePath) async {
    final found = bottles;
    if (found == null) throw const LabelTextRecognitionException();
    return <BottleBox>[for (final cut in found) cut.box];
  }

  @override
  Future<List<ReadLine>> readBottle(String imagePath, BottleBox bottle) async {
    read.add(bottle);
    return bottles!.firstWhere((cut) => identical(cut.box, bottle)).lines;
  }

  @override
  Future<List<ReadLine>> recognizeLines(String imagePath) async {
    wholeReads += 1;
    return labelLines(wholeTexts);
  }

  @override
  Future<Uint8List> bottlePhoto(String imagePath, [BottleBox? bottle]) async {
    photographed.add(bottle);
    final bytes = jpeg;
    if (bytes == null) throw const LabelTextRecognitionException();
    return Uint8List.fromList(bytes);
  }
}

/// Answers the fit lists as the server does: a search from [rowsCatalog],
/// the 자주 찾는 술 and the saved drinks from their lists, each drink with
/// what [judge] says of it, in the list's order. A search or a judging that
/// fails fails the list.
mixin FitRowsByJudging implements TasteFitGateway {
  CatalogSearchGateway? get rowsCatalog => null;
  List<CatalogDrink> get suggestedRows => const <CatalogDrink>[];
  List<CatalogDrink> get savedRows => const <CatalogDrink>[];
  int get savedPageSize => 30;

  Future<FitRowsView> _rows(List<CatalogDrink> drinks) async {
    final fit = await judge(<String>[for (final drink in drinks) drink.id]);
    return FitRowsView(
      rows: <FitListRowView>[
        for (final drink in drinks)
          FitListRowView(
            drink: drink,
            verdict:
                fit.verdictFor(drink.id) ??
                fitVerdict(drink.id, TasteFitBadge.noInfo),
          ),
      ],
      hasCards: fit.hasCards,
      noCardsNote: fit.noCardsNote,
    );
  }

  /// The home's 인기 라인업, and the bottles of whichever is opened.
  List<LineupCard> get lineupCards => const <LineupCard>[];
  List<CatalogDrink> get lineupRows => const <CatalogDrink>[];

  @override
  Future<List<LineupCard>> lineups() async => lineupCards;

  @override
  Future<LineupFitView> lineup(String key, {String? band}) async {
    final card = lineupCards.firstWhere((card) => card.key == key);
    final rows = await _rows(lineupRows);
    return LineupFitView(
      kind: card.kind,
      note: card.note,
      rows: <FitListRowView>[
        for (final row in rows.rows)
          if (row.verdict.shown) row,
      ],
      guessRows: <FitListRowView>[
        for (final row in rows.rows)
          if (!row.verdict.shown && (row.verdict.guessed ?? false)) row,
      ],
      hasCards: rows.hasCards,
      noCardsNote: rows.noCardsNote,
    );
  }

  /// A web visitor's bands and rankings; none unless a fake says otherwise.
  @override
  Future<VisitorRankingView> visitorRanking({
    required String resultId,
    required String sessionId,
    required String ticket,
    DrinkType? kind,
    String? band,
  }) async => const VisitorRankingView(bands: <PriceBand>[]);

  /// The 주종 of each 자주 찾는 술 list asked for, in order.
  final List<DrinkType?> suggestedKinds = <DrinkType?>[];

  @override
  Future<FitSearchPage> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async {
    final CatalogMatches page;
    try {
      page = await (rowsCatalog ?? FakeCatalog(const <CatalogDrink>[])).search(
        query,
        offset: offset,
        kind: kind,
      );
    } on CatalogSearchException catch (error) {
      throw TasteFitGatewayException(cause: error.cause ?? error);
    }
    final rows = await _rows(page.toList());
    return FitSearchPage(
      rows: rows.rows,
      hasCards: rows.hasCards,
      noCardsNote: rows.noCardsNote,
      note: page.note,
      hasMore: page.hasMore,
    );
  }

  @override
  Future<FitRowsView> suggested({DrinkType? kind}) {
    suggestedKinds.add(kind);
    return _rows(<CatalogDrink>[
      for (final drink in suggestedRows)
        if (isOfKind(drink, kind)) drink,
    ]);
  }

  @override
  Future<SavedFitPage> saved({int offset = 0, String? kind}) async {
    final kept = <CatalogDrink>[
      for (final drink in savedRows)
        if (isOfKind(drink, DrinkType.fromKey(kind))) drink,
    ];
    final rows = await _rows(kept.skip(offset).take(savedPageSize).toList());
    return SavedFitPage(
      rows: rows.rows,
      hasCards: rows.hasCards,
      noCardsNote: rows.noCardsNote,
      total: kept.length,
    );
  }
}

/// Answers every fit call with [response] and keeps the product ids asked;
/// its lists are [catalog]'s search, [suggestions] and [savedDrinks].
class FakeTasteFit with FitRowsByJudging {
  FakeTasteFit(
    this.response, {
    this.catalog,
    this.suggestions = const <CatalogDrink>[],
    this.savedDrinks = const <CatalogDrink>[],
    this.lineupCardList = const <LineupCard>[],
    this.lineupDrinks = const <CatalogDrink>[],
  });

  final TasteFitResponse response;

  /// What [search] searches; a test may hand it in after the fact.
  CatalogSearchGateway? catalog;
  final List<CatalogDrink> suggestions;
  final List<CatalogDrink> savedDrinks;
  final List<LineupCard> lineupCardList;
  final List<CatalogDrink> lineupDrinks;
  final List<List<String>> requests = <List<String>>[];

  @override
  CatalogSearchGateway? get rowsCatalog => catalog;
  @override
  List<CatalogDrink> get suggestedRows => suggestions;
  @override
  List<CatalogDrink> get savedRows => savedDrinks;
  @override
  List<LineupCard> get lineupCards => lineupCardList;
  @override
  List<CatalogDrink> get lineupRows => lineupDrinks;

  @override
  Future<TasteFitResponse> judge(List<String> productIds) async {
    requests.add(productIds);
    return response;
  }
}

/// Keeps every discovery event as `kind surface drink query`.
class FakeDiscoveryEvents implements DiscoveryEventGateway {
  final List<String> events = <String>[];

  @override
  void record(
    DiscoveryEvent event,
    DiscoverySurface surface, {
    String? drinkId,
    String? query,
  }) {
    events.add('${event.wire} ${surface.wire} $drinkId $query');
  }
}

/// The path every fake label photo is picked from.
const String labelPhotoPath = '/photos/label.jpg';

/// Types [query] into the search field and waits out the typing pause.
Future<void> typeSearch(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextFormField), query);
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump();
  await tester.pump();
}
