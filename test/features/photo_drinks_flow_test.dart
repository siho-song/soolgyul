import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:soolgyul/src/core/analytics.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_layout.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_text_recognizer.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_results_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/photo_drinks_flow.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_search_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/label_reading_screen.dart';

import '../support/app_test_harness.dart';
import '../support/fake_fit_judgments.dart';
import '../support/fake_search.dart';

const _dassai = CatalogDrink(
  id: 'dassai-39',
  displayName: '닷사이 준마이 다이긴죠 39',
  category: DrinkCategory.sake,
  styleLabel: '사케',
  abvPercent: 16,
);

const _kubota = CatalogDrink(
  id: 'kubota-manju',
  displayName: '쿠보타 만쥬',
  category: DrinkCategory.sake,
  styleLabel: '사케',
  abvPercent: 15,
);

const _montes = CatalogDrink(
  id: 'montes',
  displayName: '몬테스 알파',
  category: DrinkCategory.redWine,
  styleLabel: '레드 와인',
  abvPercent: 14,
);

/// Reads each photo as one line, its path; `blank` reads nothing.
class _Reader implements ListPhotoReader {
  final List<String> read = <String>[];

  @override
  Future<List<ReadLine>> readList(String imagePath) async {
    read.add(imagePath);
    if (imagePath == 'blank') return const <ReadLine>[];
    return <ReadLine>[
      ReadLine(text: imagePath, left: 0.1, top: 0.2, width: 0.5, height: 0.02),
    ];
  }
}

/// Names what each photo's line says, as the server would; fails [fails]
/// times first.
class _Catalog with SearchManyByOne {
  _Catalog({this.fails = 0});

  int fails;

  /// What each photo asked about was said to be a list of.
  final List<PhotoList> asked = <PhotoList>[];

  static const Map<String, List<CatalogDrink>> _photos =
      <String, List<CatalogDrink>>{
        'cart': <CatalogDrink>[_dassai, _kubota],
        'deal': <CatalogDrink>[_kubota, _montes],
        'none': <CatalogDrink>[],
      };

  @override
  Future<CatalogMatches> search(String query, {int offset = 0}) async =>
      CatalogMatches(const <CatalogDrink>[]);

  Future<List<CatalogDrink>> name(List<PhotoLine> lines, PhotoList list) async {
    asked.add(list);
    if (fails > 0) {
      fails -= 1;
      throw const FitListException();
    }
    return _photos[lines.first.text]!;
  }
}

final _sakeFit = FakeTasteFit(
  _fit(<String, TasteFitBadge>{
    _dassai.id: TasteFitBadge.neutral,
    _kubota.id: TasteFitBadge.star,
    _montes.id: TasteFitBadge.caution,
  }),
);

/// The account's judgments, the server naming photos by [catalog].
FakeFitJudgments _kept(_Catalog catalog) =>
    FakeFitJudgments(photos: catalog.name, fit: _sakeFit);

TasteFitResponse _fit(Map<String, TasteFitBadge> badges) => TasteFitResponse(
  hasCards: true,
  verdicts: <String, TasteFitVerdict>{
    for (final MapEntry(:key, :value) in badges.entries)
      key: fitVerdict(key, value, headline: 'h'),
  },
);

/// A page with a button that opens the flow over it, as home does; each
/// pick hands over the next of [photos], or the next batch of [batches];
/// [asks] records whether each pick was asked for from the list.
Future<List<TasteFitSelection>> _open(
  WidgetTester tester, {
  List<String> photos = const <String>[],
  List<List<String>>? batches,
  PhotoList list = PhotoList.cart,
  _Catalog? catalog,
  _Reader? reader,
  List<bool>? asks,
  FitJudgmentLog? judgments,
  Analytics analytics = const NoAnalytics(),
}) async {
  final search = catalog ?? _Catalog();
  final selected = <TasteFitSelection>[];
  final picks =
      batches?.toList() ??
      <List<String>>[
        for (final photo in photos) <String>[photo],
      ];
  useTestViewport(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => openPhotoDrinksFlow(
                context,
                list: list,
                catalogSearchGateway: search,
                reader: reader ?? _Reader(),
                pickPhotos: ({bool more = false}) async {
                  asks?.add(more);
                  return <XFile>[
                    if (picks.isNotEmpty)
                      for (final photo in picks.removeAt(0)) XFile(photo),
                  ];
                },
                tasteFitGateway: _sakeFit,
                onSelect: selected.add,
                judgments: judgments ?? FitJudgmentLog(_kept(search)),
                analytics: analytics,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return selected;
}

Finder _key(String key) => find.byKey(ValueKey<String>(key));

/// The events counted, each with its details.
class _Counted implements Analytics {
  final List<String> events = <String>[];

  @override
  void screen(String name) {}

  @override
  void event(String name, [Map<String, Object> details = const {}]) =>
      events.add('$name $details');
}

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

/// Every drink row the results list.
final Finder _listed = find.byWidgetPredicate((widget) {
  final key = widget.key;
  return key is ValueKey<String> && key.value.startsWith('label-find:');
});

Finder _row(CatalogDrink drink) => _key('label-find:${drink.id}');

void main() {
  testWidgets('a picked photo lists the drinks it names best fit first, '
      'without the names no drink was found for; another photo adds its '
      'own', (tester) async {
    final catalog = _Catalog();
    final selected = await _open(
      tester,
      photos: <String>['cart', 'deal'],
      catalog: catalog,
    );

    expect(find.byType(LabelResultsScreen), findsOneWidget);
    expect(find.text(labelResultsRankTitle), findsOneWidget);
    expect(find.text(labelResultsRankNote), findsOneWidget);
    expect(_listed, findsNWidgets(2));
    expect(
      _top(tester, _kubota.displayName),
      lessThan(_top(tester, _dassai.displayName)),
    );
    expect(find.text('츠루우메 나츠미캉'), findsNothing);

    await tester.tap(find.text(photoDrinksMoreLabel));
    await tester.pumpAndSettle();
    expect(_listed, findsNWidgets(3));
    expect(_row(_kubota), findsOneWidget);
    expect(_row(_montes), findsOneWidget);
    expect(find.text('츠루우메 나츠미캉'), findsNothing);
    expect(find.text('돈블랑 1001 소비뇽'), findsNothing);

    await tester.tap(find.text(_montes.displayName));
    await tester.pumpAndSettle();
    expect(selected.single.drink, _montes);
    expect(selected.single.verdict?.badge, TasteFitBadge.caution);
    expect(catalog.asked, <PhotoList>[PhotoList.cart, PhotoList.cart]);
  });

  testWidgets('the list is kept on 최근 스캔한 술 as one judgment, grown by '
      'another photo', (tester) async {
    final catalog = _Catalog();
    final kept = _kept(catalog);
    final log = FitJudgmentLog(kept);
    await _open(
      tester,
      photos: <String>['cart', 'deal'],
      catalog: catalog,
      judgments: log,
    );
    await tester.pumpAndSettle();
    expect(kept.stored.single.source, FitJudgmentSource.album);
    expect(kept.drinkIdsOf(kept.stored.single.id), <String>[
      _dassai.id,
      _kubota.id,
    ]);

    await tester.tap(find.text(photoDrinksMoreLabel));
    await tester.pumpAndSettle();
    expect(kept.stored, hasLength(1));
    expect(kept.drinkIdsOf(kept.stored.single.id), <String>[
      _dassai.id,
      _kubota.id,
      _montes.id,
    ]);
    expect(log.changes.value, 2);
  });

  testWidgets('a menu is asked about as a menu, and another shot of it '
      'is taken with the camera', (tester) async {
    final catalog = _Catalog();
    await _open(
      tester,
      photos: <String>['cart', 'deal'],
      list: PhotoList.menu,
      catalog: catalog,
    );
    expect(find.text(labelResultsRankNote), findsOneWidget);
    expect(_listed, findsNWidgets(2));
    expect(find.text(photoDrinksMoreLabel), findsNothing);

    await tester.tap(find.text(labelResultsMoreLabel));
    await tester.pumpAndSettle();
    expect(_listed, findsNWidgets(3));
    expect(catalog.asked, <PhotoList>[PhotoList.menu, PhotoList.menu]);
  });

  testWidgets('several menu photos taken at once are read together: their '
      'drinks listed once each and no name that was not found; 더 찍기 asks '
      'the camera from the list', (tester) async {
    final catalog = _Catalog();
    final reader = _Reader();
    final asks = <bool>[];
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart', 'deal'],
        <String>['none'],
      ],
      list: PhotoList.menu,
      catalog: catalog,
      reader: reader,
      asks: asks,
    );
    expect(reader.read, <String>['cart', 'deal']);
    expect(catalog.asked, <PhotoList>[PhotoList.menu, PhotoList.menu]);
    expect(_listed, findsNWidgets(3));
    expect(_row(_kubota), findsOneWidget);
    expect(find.text('츠루우메 나츠미캉'), findsNothing);
    expect(find.text('돈블랑 1001 소비뇽'), findsNothing);

    await tester.tap(find.text(labelResultsMoreLabel));
    await tester.pumpAndSettle();
    expect(asks, <bool>[false, true]);
    expect(find.text('모르는 술'), findsNothing);
    expect(_listed, findsNWidgets(3));
  });

  testWidgets('one of several photos whose answer did not come fails the '
      'reading, and trying again reads them all', (tester) async {
    final reader = _Reader();
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart', 'deal'],
      ],
      list: PhotoList.menu,
      catalog: _Catalog(fails: 1),
      reader: reader,
    );
    expect(find.text(labelReadingFailedTitle), findsOneWidget);
    await tester.tap(_key('label-reading-retry'));
    await tester.pumpAndSettle();
    expect(reader.read, <String>['cart', 'deal', 'cart', 'deal']);
    expect(_listed, findsNWidgets(3));
  });

  testWidgets('the menu camera closed without a photo hands over none, and '
      'opened from the list leads back to it', (tester) async {
    useTestViewport(tester);
    List<XFile>? handed;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: <Widget>[
                TextButton(
                  onPressed: () async =>
                      handed = await shootMenu(Navigator.of(context)),
                  child: const Text('open'),
                ),
                TextButton(
                  onPressed: () async => handed = await shootMenu(
                    Navigator.of(context),
                    more: true,
                  ),
                  child: const Text('more'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('촬영 닫기'));
    await tester.pumpAndSettle();
    expect(handed, isEmpty);

    await tester.tap(find.text('more'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('결과로 돌아가기'));
    await tester.pumpAndSettle();
    expect(find.text('more'), findsOneWidget);
  });

  testWidgets('a photo that names no catalog drink says on a menu to shoot '
      'it again', (tester) async {
    await _open(tester, photos: <String>['none'], list: PhotoList.menu);
    expect(find.text(menuDrinksNoneNote), findsOneWidget);
  });

  testWidgets('no picked photo opens nothing, and is counted as left', (
    tester,
  ) async {
    final reader = _Reader();
    final counted = _Counted();
    await _open(
      tester,
      photos: const <String>[],
      reader: reader,
      analytics: counted,
    );
    expect(find.text('open'), findsOneWidget);
    expect(reader.read, isEmpty);
    expect(counted.events, <String>[
      'photo_find_left {kind: cart, stage: camera, photos: 0, opened: 0}',
    ]);
  });

  testWidgets('a reading whose answer did not come is tried again', (
    tester,
  ) async {
    await _open(tester, photos: <String>['cart'], catalog: _Catalog(fails: 1));

    expect(find.text(labelReadingFailedTitle), findsOneWidget);
    await tester.tap(_key('label-reading-retry'));
    await tester.pumpAndSettle();
    expect(find.text(_dassai.displayName), findsOneWidget);
  });

  testWidgets('a photo that names no catalog drink says so, without the '
      'names it did read', (tester) async {
    await _open(tester, photos: <String>['none']);
    expect(find.text(labelResultsNoneTitle), findsOneWidget);
    expect(find.text(photoDrinksNoneNote), findsOneWidget);
    expect(find.text('모르는 술'), findsNothing);
  });

  testWidgets('a photo with no text read names nothing', (tester) async {
    await _open(tester, photos: <String>['blank']);
    expect(find.text(labelResultsNoneTitle), findsOneWidget);
    expect(find.text(photoDrinksNoneNote), findsOneWidget);
    expect(_listed, findsNothing);
  });

  testWidgets('closing the list asks first, and is counted with what it '
      'held', (tester) async {
    final counted = _Counted();
    await _open(tester, photos: <String>['cart'], analytics: counted);
    await tester.tap(_key('label-results-close'));
    await tester.pumpAndSettle();
    expect(find.text(photoDrinksLeaveTitle), findsOneWidget);
    await tester.tap(_key('photo-drinks-leave'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(counted.events, hasLength(1));
    expect(
      counted.events.single,
      startsWith(
        'photo_find_left {kind: cart, stage: results, photos: 0, '
        'found: ',
      ),
    );
  });
}
