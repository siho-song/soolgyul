import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/core/analytics.dart';
import 'package:soolgyul/src/core/errors/connection_failure.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_layout.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_text_recognizer.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_camera_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_results_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_scan_flow.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_search_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/label_reading_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/label_shots_review_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';
import 'package:soolgyul/src/widgets/failure_words.dart';

import '../support/app_test_harness.dart';
import '../support/fake_fit_judgments.dart';
import '../support/fake_search.dart';

const _ardbeg = CatalogDrink(
  id: 'ardbeg-10',
  displayName: '아드벡 10년',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트 위스키',
  abvPercent: 46,
);

const _glenfiddich = CatalogDrink(
  id: 'glenfiddich-12',
  displayName: '글렌피딕 12년',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트 위스키',
  abvPercent: 40,
);

const _jameson = CatalogDrink(
  id: 'jameson',
  displayName: '제임슨',
  category: DrinkCategory.whisky,
  styleLabel: '블렌디드 위스키',
  abvPercent: 40,
);

const _montes = CatalogDrink(
  id: 'montes',
  displayName: '몬테스 알파',
  category: DrinkCategory.redWine,
  styleLabel: '레드 와인',
  abvPercent: 14,
);

const _byName = <String, CatalogDrink>{
  '아드벡': _ardbeg,
  '글렌피딕': _glenfiddich,
  '제임슨': _jameson,
  '몬테스': _montes,
};

BottleCut _ardbegCut(double left) =>
    bottleCut(left, const <String>['아드벡', '10년']);
BottleCut _glenfiddichCut(double left) =>
    bottleCut(left, const <String>['글렌피딕', '12년']);
BottleCut _jamesonCut(double left) => bottleCut(left, const <String>['제임슨']);
BottleCut _montesCut(double left) =>
    bottleCut(left, const <String>['몬테스', '알파']);

/// Finds each drink by the word of its name a query holds, and its check
/// of the bottle's photo is sure of the first candidate.
class _Catalog with SearchManyByOne {
  _Catalog({this.fails = 0, this.cause});

  /// How many searches fail before they answer, and with what.
  int fails;
  final Object? cause;
  int judged = 0;
  final scans = <ScanPhoto?>[];

  /// The drinks the check answers of only when its completer is completed.
  final Map<String, Completer<void>> slow = <String, Completer<void>>{};

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async {
    if (fails > 0) {
      fails -= 1;
      throw CatalogSearchException(cause: cause);
    }
    return CatalogMatches(<CatalogDrink>[
      for (final MapEntry(:key, :value) in _byName.entries)
        if (query.contains(key)) value,
    ]);
  }

  @override
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  }) async {
    scans.add(scanPhoto);
    final found = await super.findLabelDrinks(lines, cut: cut);
    if (photo == null || found.drinks.isEmpty) return found;
    judged += 1;
    await slow[found.drinks.first.id]?.future;
    return found;
  }
}

/// The bottles of each photo by its path; a photo not listed shows none
/// and reads nothing whole.
class _Photos implements LabelTextRecognizer, LabelBottleReader {
  _Photos(this.bottles);

  final Map<String, List<BottleCut>> bottles;
  final List<String> read = <String>[];

  @override
  Future<List<BottleBox>> findBottles(String imagePath) async => <BottleBox>[
    for (final cut in bottles[imagePath] ?? const <BottleCut>[]) cut.box,
  ];

  @override
  Future<List<ReadLine>> readBottle(String imagePath, BottleBox bottle) async {
    read.add(imagePath);
    return bottles[imagePath]!
        .firstWhere((cut) => identical(cut.box, bottle))
        .lines;
  }

  @override
  Future<List<ReadLine>> recognizeLines(String imagePath) async =>
      const <ReadLine>[];

  @override
  Future<Uint8List> bottlePhoto(String imagePath, [BottleBox? bottle]) async =>
      Uint8List.fromList(const <int>[0xFF, 0xD8]);
}

class _SharingPhotos extends _Photos implements ScanPhotoEncoder {
  _SharingPhotos(super.bottles);

  final encoded = <String>[];
  @override
  Future<Uint8List?> scanPhoto(String imagePath) async {
    encoded.add(imagePath);
    return Uint8List.fromList([255, 216, 255]);
  }
}

class _FailingFit with FitRowsByJudging {
  int fails = 1;

  @override
  Future<TasteFitResponse> judge(List<String> productIds) async {
    if (fails > 0) {
      fails -= 1;
      throw const TasteFitGatewayException();
    }
    return _fit(<String, TasteFitBadge>{_ardbeg.id: TasteFitBadge.star});
  }
}

TasteFitResponse _fit(Map<String, TasteFitBadge> badges, {bool cards = true}) =>
    TasteFitResponse(
      hasCards: cards,
      verdicts: <String, TasteFitVerdict>{
        for (final MapEntry(:key, :value) in badges.entries)
          key: fitVerdict(key, value, headline: 'h'),
      },
    );

final _whiskyFit = _fit(<String, TasteFitBadge>{
  _ardbeg.id: TasteFitBadge.caution,
  _glenfiddich.id: TasteFitBadge.star,
  _jameson.id: TasteFitBadge.neutral,
  _montes.id: TasteFitBadge.noInfo,
});

final _flowKey = GlobalKey<LabelScanFlowState>();

/// The events counted, each with its details.
class _Counted implements Analytics {
  final List<String> events = <String>[];

  @override
  void screen(String name) {}

  @override
  void event(String name, [Map<String, Object> details = const {}]) =>
      events.add('$name $details');
}

/// A page with a button that opens the flow over it, as the search does.
Future<List<TasteFitSelection>> _open(
  WidgetTester tester, {
  required Map<String, List<BottleCut>> photos,
  CatalogSearchGateway? catalog,
  TasteFitGateway? fit,
  FakeDiscoveryEvents? events,
  LabelTextRecognizer? recognizer,
  ValueChanged<List<XFile>>? onMenuPhotos,
  VoidCallback? onStartRecord,
  Analytics analytics = const NoAnalytics(),
}) async {
  final selected = <TasteFitSelection>[];
  final search = catalog ?? _Catalog();
  final fitCheck = fit ?? FakeTasteFit(_whiskyFit, catalog: search);
  final judgments = FitJudgmentLog(
    FakeFitJudgments(
      catalog: search,
      fit: fitCheck,
      drinks: _byName.values.toList(),
    ),
  );
  useTestViewport(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => LabelScanFlow(
                    key: _flowKey,
                    catalogSearchGateway: search,
                    recognizer: recognizer ?? _Photos(photos),
                    judgments: judgments,
                    tasteFitGateway: fitCheck,
                    discoveryEvents: events,
                    onSelect: selected.add,
                    onMenuPhotos: onMenuPhotos,
                    onStartRecord: onStartRecord,
                    analytics: analytics,
                  ),
                ),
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

Future<void> _shoot(
  WidgetTester tester,
  String path, {
  Rect shown = const Rect.fromLTWH(0, 0, 1, 1),
}) async {
  _flowKey.currentState!.addShot(LabelShot(XFile(path), shown: shown));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey<String>(key));

/// The iPhone's swipe in from the left edge of the page.
Future<void> _swipeFromEdge(WidgetTester tester) async {
  await tester.dragFrom(
    tester.getTopLeft(find.byKey(const ValueKey('edge-swipe-back'))) +
        const Offset(5, 300),
    const Offset(200, 0),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

double _top(WidgetTester tester, CatalogDrink drink) =>
    tester.getTopLeft(find.text(drink.displayName)).dy;

/// Every drink row the results list.
final Finder _listed = find.byWidgetPredicate((widget) {
  final key = widget.key;
  return key is ValueKey<String> && key.value.startsWith('label-find:');
});

Finder _row(CatalogDrink drink) => _key('label-find:${drink.id}');

void main() {
  testWidgets(
    'camera shares only after confirmation, including an unreadable shot',
    (tester) async {
      final reader = _SharingPhotos({
        'a.jpg': [_ardbegCut(.05)],
      });
      final catalog = _Catalog();
      await _open(
        tester,
        photos: reader.bottles,
        recognizer: reader,
        catalog: catalog,
      );
      for (final path in ['a.jpg', 'blank.jpg']) {
        _flowKey.currentState!.addShot(
          LabelShot(
            XFile(path, lastModified: DateTime.utc(2026, 12, 1)),
            shown: const Rect.fromLTWH(0, 0, 1, 1),
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(reader.encoded, isEmpty);
      await tester.tap(_key('label-camera-results'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(catalog.scans, isEmpty);
      expect(find.text('자세히 보기'), findsNothing);
      expect(reader.encoded, isEmpty);
      await tester.tap(find.text('동의하기'));
      await tester.pumpAndSettle();
      expect(reader.encoded, containsAll(['a.jpg', 'blank.jpg']));
      expect(catalog.scans.length, 2);
      expect(catalog.scans.map((s) => s?.id).toSet().length, 2);
      expect(
        catalog.scans.every((s) => s?.source == FitJudgmentSource.bottle),
        isTrue,
      );
      expect(_listed, findsOneWidget);
    },
  );

  testWidgets('photos are read together and their drinks listed best fit '
      'first, the ones without a face left out', (tester) async {
    final events = FakeDiscoveryEvents();
    final selected = await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
        'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
        'c.jpg': <BottleCut>[_montesCut(.05)],
        'd.jpg': <BottleCut>[_jamesonCut(.05)],
      },
      events: events,
    );
    for (final photo in <String>['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg']) {
      await _shoot(tester, photo);
    }
    expect(
      find.descendant(of: _key('label-camera-shots'), matching: find.text('4')),
      findsOneWidget,
    );

    await _tap(tester, 'label-camera-results');

    expect(find.byType(LabelResultsScreen), findsOneWidget);
    // Smile, plain, frown under 확인; the wine nobody has a record to judge
    // by waits at the bottom of 추측.
    expect(find.text('확인 3'), findsOneWidget);
    expect(find.text('추측 1'), findsOneWidget);
    expect(_listed, findsNWidgets(3));
    expect(_top(tester, _glenfiddich), lessThan(_top(tester, _jameson)));
    expect(_top(tester, _jameson), lessThan(_top(tester, _ardbeg)));
    expect(_row(_montes), findsNothing);
    expect(find.text(_montes.displayName), findsNothing);
    // The rows lie on the tab's card.
    expect(
      tester.getTopLeft(_key('label-find:${_glenfiddich.id}')).dx,
      AppSpacing.sheetX + AppSpacing.lg,
    );
    for (final (place, drink) in <(String, CatalogDrink)>[
      ('1', _glenfiddich),
      ('2', _jameson),
      ('3', _ardbeg),
    ]) {
      expect(
        find.descendant(
          of: _key('label-find:${drink.id}'),
          matching: find.text(place),
        ),
        findsOneWidget,
      );
    }
    // No heart on a row: a find among 내 술 저장고 looks like any other.
    expect(
      find.byKey(const ValueKey<String>('label-find-saved')),
      findsNothing,
    );
    // What a label found or missed is counted by the server.
    expect(events.events, isEmpty);

    await _tap(tester, 'label-find:${_glenfiddich.id}');
    expect(selected.single.drink, _glenfiddich);
    expect(selected.single.verdict?.badge, TasteFitBadge.star);
    expect(selected.single.judged, isTrue);
    expect(events.events, <String>[
      'fit_view taste_fit ${_glenfiddich.id} null',
    ]);
  });

  testWidgets('a member with no records sees no finds, only the reason', (
    tester,
  ) async {
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
        'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
      },
      fit: FakeTasteFit(_fit(const <String, TasteFitBadge>{}, cards: false)),
    );
    await _shoot(tester, 'a.jpg');
    await _shoot(tester, 'b.jpg');
    await _tap(tester, 'label-camera-results');

    expect(find.text(labelResultsUnjudgedTitle), findsOneWidget);
    expect(find.text(labelResultsUnjudgedNote), findsOneWidget);
    expect(find.text(labelResultsRankTitle), findsNothing);
    expect(_key('label-results-ranked'), findsNothing);
    expect(_listed, findsNothing);
    expect(find.text(_ardbeg.displayName), findsNothing);
    expect(find.text(_glenfiddich.displayName), findsNothing);
  });

  testWidgets('a member without a card sees the drinks found with no tab and '
      'no face; 기록하기 closes the list without asking and starts the record', (
    tester,
  ) async {
    const note = '첫 기록을 남기시면 나와 잘 맞는 술인지 바로 알려드릴게요.';
    var started = 0;
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
        'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
      },
      fit: FakeTasteFit(
        TasteFitResponse(
          hasCards: false,
          noCardsNote: note,
          verdicts: <String, TasteFitVerdict>{
            for (final drink in <CatalogDrink>[_ardbeg, _glenfiddich])
              drink.id: fitVerdict(drink.id, TasteFitBadge.noInfo),
          },
        ),
      ),
      onStartRecord: () => started += 1,
    );
    await _shoot(tester, 'a.jpg');
    await _shoot(tester, 'b.jpg');
    await _tap(tester, 'label-camera-results');

    expect(find.text(note), findsOneWidget);
    expect(find.textContaining('미확인'), findsNothing);
    expect(find.textContaining('추측'), findsNothing);
    expect(find.text(_ardbeg.displayName), findsOneWidget);
    expect(find.text(_glenfiddich.displayName), findsOneWidget);
    expect(find.byType(TasteFitRowBadge), findsNothing);

    await _tap(tester, 'label-results-record');
    await tester.pumpAndSettle();
    expect(started, 1);
    // No question first: the page is gone.
    expect(find.text(labelResultsLeaveTitle), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('photos that show no drink say so, with 다시 찍기 and 이름으로 '
      '검색 under the line instead of the chips above', (tester) async {
    await _open(tester, photos: const <String, List<BottleCut>>{});
    await _shoot(tester, 'empty.jpg');
    await _tap(tester, 'label-camera-results');

    expect(find.text(labelResultsUnreadTitle), findsOneWidget);
    expect(find.text(labelResultsUnreadNote), findsOneWidget);
    expect(_key('label-results-more'), findsNothing);
    expect(_key('label-results-search'), findsNothing);
    expect(find.text(labelResultsRetakeLabel), findsOneWidget);
    expect(find.text(labelResultsSearchByNameLabel), findsOneWidget);

    await _tap(tester, 'label-results-none-search');
    expect(find.text(labelSearchTitle), findsOneWidget);
    await tester.tap(find.byTooltip('이전 화면으로 이동'));
    await tester.pumpAndSettle();

    await _tap(tester, 'label-results-none-retake');
    expect(_key('label-camera-shoot'), findsOneWidget);
    expect(_key('label-camera-shots'), findsNothing);
  });

  testWidgets('a photo is read on the phone as it is taken, and sent once '
      'the list is asked for', (tester) async {
    final photos = _Photos(<String, List<BottleCut>>{
      'a.jpg': <BottleCut>[_ardbegCut(.05)],
      'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
    });
    final catalog = _Catalog();
    await _open(
      tester,
      photos: photos.bottles,
      recognizer: photos,
      catalog: catalog,
    );
    await _shoot(tester, 'a.jpg');
    await _shoot(tester, 'b.jpg');
    expect(photos.read, <String>['a.jpg', 'b.jpg']);
    expect(catalog.judged, 0, reason: 'nothing leaves the phone yet');

    await _tap(tester, 'label-camera-results');
    expect(photos.read, <String>['a.jpg', 'b.jpg'], reason: 'not read again');
    expect(catalog.judged, 2);
    expect(find.text(_ardbeg.displayName), findsOneWidget);
    expect(find.text(_glenfiddich.displayName), findsOneWidget);
  });

  testWidgets('a photo answered late does not hold the list: it opens with '
      'the others, says a bottle is still checked, and takes the late drink '
      'in at its place', (tester) async {
    final catalog = _Catalog()..slow[_glenfiddich.id] = Completer<void>();
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
        'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
        'c.jpg': <BottleCut>[_jamesonCut(.05)],
      },
      catalog: catalog,
    );
    await _shoot(tester, 'a.jpg');
    await _shoot(tester, 'b.jpg');
    await _shoot(tester, 'c.jpg');
    await tester.tap(_key('label-camera-results'));
    await tester.pump(labelListWait - const Duration(milliseconds: 100));
    expect(find.byType(LabelReadingScreen), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byType(LabelResultsScreen), findsOneWidget);
    expect(_listed, findsNWidgets(2));
    expect(find.text(labelResultsCheckingNote(1)), findsOneWidget);
    expect(find.text(_glenfiddich.displayName), findsNothing);

    catalog.slow[_glenfiddich.id]!.complete();
    await tester.pump();
    await tester.pump();
    expect(_listed, findsNWidgets(3));
    expect(_key('label-results-checking'), findsNothing);
    expect(
      _top(tester, _glenfiddich),
      lessThan(_top(tester, _jameson)),
      reason: 'the smile ranks first',
    );
  });

  testWidgets('with no photo answered yet the list says it is checking, and '
      'an answer that has not come in time is no longer waited for', (
    tester,
  ) async {
    final catalog = _Catalog()..slow[_ardbeg.id] = Completer<void>();
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
      },
      catalog: catalog,
    );
    await _shoot(tester, 'a.jpg');
    await tester.tap(_key('label-camera-results'));
    await tester.pump(labelListWait);
    await tester.pump();
    expect(find.text(labelResultsCheckingTitle), findsOneWidget);
    expect(find.text(labelResultsNoneTitle), findsNothing);

    await tester.pump(labelLateWait);
    expect(find.text(labelResultsCheckingTitle), findsNothing);
    expect(find.text(labelResultsNoneTitle), findsOneWidget);

    catalog.slow[_ardbeg.id]!.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text(_ardbeg.displayName), findsNothing);
  });

  testWidgets('더 찍기 while a bottle is still checked keeps waiting for it', (
    tester,
  ) async {
    final catalog = _Catalog()..slow[_glenfiddich.id] = Completer<void>();
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
        'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
        'c.jpg': <BottleCut>[_jamesonCut(.05)],
      },
      catalog: catalog,
    );
    await _shoot(tester, 'a.jpg');
    await _shoot(tester, 'b.jpg');
    await tester.tap(_key('label-camera-results'));
    await tester.pump(labelListWait);
    await tester.pump();
    await tester.tap(_key('label-results-more'));
    await tester.pump();
    await _shoot(tester, 'c.jpg');
    await tester.tap(_key('label-camera-close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(_key('label-leave'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(labelResultsCheckingNote(1)), findsOneWidget);

    catalog.slow[_glenfiddich.id]!.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text(_glenfiddich.displayName), findsOneWidget);
    expect(find.text(_jameson.displayName), findsNothing);
  });

  testWidgets('a photo taken out on its small ✕ is not listed, and the last '
      'one gone returns to the camera', (tester) async {
    final photos = _Photos(<String, List<BottleCut>>{
      'a.jpg': <BottleCut>[_ardbegCut(.05)],
      'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
    });
    final catalog = _Catalog();
    await _open(
      tester,
      photos: photos.bottles,
      recognizer: photos,
      catalog: catalog,
    );
    await _shoot(tester, 'a.jpg');
    await _shoot(tester, 'b.jpg');

    await _tap(tester, 'label-camera-shots');
    expect(find.byType(LabelShotsReviewScreen), findsOneWidget);
    expect(find.text('2 / 2'), findsOneWidget);
    await _tap(tester, 'label-shot-delete-0');
    expect(find.text('1 / 1'), findsOneWidget);
    await _tap(tester, 'label-shots-back');
    expect(find.byType(LabelShotsReviewScreen), findsNothing);

    await _tap(tester, 'label-camera-results');
    expect(catalog.judged, 1, reason: 'the photo taken out is never sent');
    expect(find.text(_glenfiddich.displayName), findsOneWidget);
    expect(find.text(_ardbeg.displayName), findsNothing);

    await _tap(tester, 'label-results-more');
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-shots');
    await _tap(tester, 'label-shot-delete-0');
    expect(find.byType(LabelShotsReviewScreen), findsNothing);
    expect(_key('label-camera-shots'), findsNothing);
  });

  testWidgets('더 찍기 opens the camera with an empty stack and a way back, and '
      'adds what the new photos show once', (tester) async {
    final photos = _Photos(<String, List<BottleCut>>{
      'a.jpg': <BottleCut>[_ardbegCut(.05)],
      'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
      'c.jpg': <BottleCut>[_glenfiddichCut(.05)],
      'd.jpg': <BottleCut>[_jamesonCut(.05)],
    });
    await _open(tester, photos: photos.bottles, recognizer: photos);
    await _shoot(tester, 'a.jpg');
    await _shoot(tester, 'b.jpg');
    await _tap(tester, 'label-camera-results');
    expect(_listed, findsNWidgets(2));

    await _tap(tester, 'label-results-more');
    expect(_key('label-camera-shots'), findsNothing);
    // The way back with nothing taken asks nothing.
    await _tap(tester, 'label-camera-close');
    expect(_listed, findsNWidgets(2));

    await _tap(tester, 'label-results-more');
    photos.read.clear();
    await _shoot(tester, 'c.jpg');
    await _shoot(tester, 'd.jpg');
    await _tap(tester, 'label-camera-results');
    // Only the new photos are read.
    expect(photos.read.toSet(), <String>{'c.jpg', 'd.jpg'});
    expect(_listed, findsNWidgets(3));
    expect(find.text(_glenfiddich.displayName), findsOneWidget);
    expect(_top(tester, _glenfiddich), lessThan(_top(tester, _jameson)));
    expect(_top(tester, _jameson), lessThan(_top(tester, _ardbeg)));
  });

  testWidgets('the way back from 더 찍기 with photos taken asks once and drops '
      'them', (tester) async {
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
        'b.jpg': <BottleCut>[_jamesonCut(.05)],
      },
    );
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-results');
    await _tap(tester, 'label-results-more');
    await _shoot(tester, 'b.jpg');

    await _tap(tester, 'label-camera-close');
    expect(find.text(labelCameraLeaveTitle), findsOneWidget);
    await tester.tap(find.text(labelCameraStayLabel));
    await tester.pumpAndSettle();
    expect(_key('label-camera-shots'), findsOneWidget);

    await _tap(tester, 'label-camera-close');
    await _tap(tester, 'label-leave');
    expect(_listed, findsOneWidget);
    expect(_row(_ardbeg), findsOneWidget);
    expect(_row(_jameson), findsNothing);
    await _tap(tester, 'label-results-more');
    expect(_key('label-camera-shots'), findsNothing);
  });

  testWidgets('a label read and answered with no drink says the drink is '
      'being prepared', (tester) async {
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[
          bottleCut(.05, const <String>['우리 막걸리', '생']),
        ],
      },
    );
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-results');

    expect(find.text(labelResultsPreparingTitle), findsOneWidget);
    expect(find.text(labelResultsPreparingNote), findsOneWidget);
    expect(find.text(labelResultsNoneTitle), findsNothing);
    expect(_key('label-results-none-retake'), findsOneWidget);
    expect(_key('label-results-none-search'), findsOneWidget);
  });

  testWidgets('leaving 찾지 못했어요 is counted with nothing found', (tester) async {
    final counted = _Counted();
    await _open(
      tester,
      photos: const <String, List<BottleCut>>{},
      analytics: counted,
    );
    await _shoot(tester, 'empty.jpg');
    await _tap(tester, 'label-camera-results');
    expect(find.text(labelResultsUnreadTitle), findsOneWidget);
    await _tap(tester, 'label-results-close');
    await _tap(tester, 'label-leave');
    expect(counted.events, <String>[
      'photo_find_left {kind: bottle, stage: results, photos: 0, found: 0, '
          'opened: 0}',
    ]);
  });

  testWidgets('closing the camera asks only when photos were taken, and '
      'closing the finds always asks', (tester) async {
    final counted = _Counted();
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
      },
      analytics: counted,
    );
    await _tap(tester, 'label-camera-close');
    expect(find.text('open'), findsOneWidget);
    expect(find.byType(LabelScanFlow), findsNothing);
    // The camera left with no photo is counted.
    expect(counted.events, <String>[
      'photo_find_left {kind: bottle, stage: camera, photos: 0, opened: 0}',
    ]);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-close');
    expect(find.text(labelCameraLeaveBody), findsOneWidget);
    await tester.tap(find.text(labelCameraStayLabel));
    await tester.pumpAndSettle();

    await _tap(tester, 'label-camera-results');
    await _tap(tester, 'label-results-close');
    expect(find.text(labelResultsLeaveTitle), findsOneWidget);
    await tester.tap(find.text(labelResultsStayLabel));
    await tester.pumpAndSettle();
    expect(find.byType(LabelResultsScreen), findsOneWidget);

    // The system back is the ✕.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(labelResultsLeaveTitle), findsOneWidget);
    await _tap(tester, 'label-leave');
    expect(find.byType(LabelScanFlow), findsNothing);
    // Staying is not leaving: only the two ways out are counted.
    expect(counted.events, <String>[
      'photo_find_left {kind: bottle, stage: camera, photos: 0, opened: 0}',
      'photo_find_left {kind: bottle, stage: results, photos: 0, found: 1, '
          'opened: 0}',
    ]);
  });

  testWidgets('a reading that failed says so, keeps the photos and reads '
      'them again', (tester) async {
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
      },
      catalog: _Catalog(fails: 1),
    );
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-results');

    expect(find.byType(LabelReadingScreen), findsOneWidget);
    expect(find.text(labelReadingFailedTitle), findsOneWidget);
    // Back to the camera, the photo still in its stack.
    await tester.tap(find.byTooltip('이전 화면으로 이동'));
    await tester.pumpAndSettle();
    expect(_key('label-camera-shots'), findsOneWidget);

    await _tap(tester, 'label-camera-results');
    expect(find.text(_ardbeg.displayName), findsOneWidget);
  });

  testWidgets('on the iPhone a swipe from the edge is the back of the reading '
      'and of the list; the camera takes none', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
      },
      catalog: _Catalog(fails: 1),
    );
    await _shoot(tester, 'a.jpg');
    expect(_key('edge-swipe-back'), findsNothing);

    await _tap(tester, 'label-camera-results');
    expect(find.byType(LabelReadingScreen), findsOneWidget);
    await _swipeFromEdge(tester);
    expect(_key('label-camera-shots'), findsOneWidget);

    await _tap(tester, 'label-camera-results');
    expect(find.byType(LabelResultsScreen), findsOneWidget);
    await _swipeFromEdge(tester);
    expect(find.text(labelResultsLeaveTitle), findsOneWidget);
    await _tap(tester, 'label-leave');
    expect(find.byType(LabelScanFlow), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a reading whose connection failed says so', (tester) async {
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
      },
      catalog: _Catalog(fails: 2, cause: ConnectionFailure('no route')),
    );
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-results');
    expect(find.text(ConnectionFailureWords.title), findsOneWidget);
    expect(find.text(ConnectionFailureWords.description), findsOneWidget);
    expect(find.text(labelReadingFailedTitle), findsNothing);
  });

  testWidgets('closing the finds says they can be seen again on 최근 스캔한 술, '
      'a bottle without a face too', (tester) async {
    final photos = <String, List<BottleCut>>{
      'a.jpg': <BottleCut>[_ardbegCut(.05)],
      'm.jpg': <BottleCut>[_montesCut(.05)],
    };
    await _open(tester, photos: photos);
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-results');
    await _tap(tester, 'label-results-close');
    expect(find.text(labelResultsLeaveTitle), findsOneWidget);
    expect(find.text(labelResultsLeaveBody), findsOneWidget);
    await _tap(tester, 'label-leave');

    // A bottle without a face is kept too, at the bottom of 추측.
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await _shoot(tester, 'm.jpg');
    await _tap(tester, 'label-camera-results');
    expect(find.text('추측 1'), findsOneWidget);
    await _tap(tester, 'label-results-close');
    expect(find.text(labelResultsLeaveTitle), findsOneWidget);
    expect(find.text(labelResultsLeaveBody), findsOneWidget);
  });

  testWidgets('a small photo and its ✕ are named by their place, and a tap '
      'just beside the ✕ still takes the photo out', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
        'b.jpg': <BottleCut>[_glenfiddichCut(.05)],
      },
    );
    await _shoot(tester, 'a.jpg');
    await _shoot(tester, 'b.jpg');
    await _tap(tester, 'label-camera-shots');
    expect(find.bySemanticsLabel(labelShotsThumbLabel(2)), findsOneWidget);
    expect(find.bySemanticsLabel(labelShotsDeleteLabel(2)), findsOneWidget);

    final x = tester.getCenter(_key('label-shot-delete-1'));
    await tester.tapAt(x + const Offset(-16, 16));
    await tester.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('verdicts that did not come are asked for again without '
      'reading the photos twice', (tester) async {
    final photos = _Photos(<String, List<BottleCut>>{
      'a.jpg': <BottleCut>[_ardbegCut(.05)],
    });
    await _open(
      tester,
      photos: photos.bottles,
      recognizer: photos,
      fit: _FailingFit(),
    );
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-results');
    expect(find.text(labelReadingFailedTitle), findsOneWidget);

    await _tap(tester, 'label-reading-retry');
    expect(find.text(_ardbeg.displayName), findsOneWidget);
    expect(photos.read, <String>['a.jpg']);
  });

  testWidgets('a photo of several bottles says so above the shutter, and '
      'only the one nearest the middle is read', (tester) async {
    final photos = _Photos(<String, List<BottleCut>>{
      'a.jpg': <BottleCut>[
        _ardbegCut(.0),
        _glenfiddichCut(.35),
        _jamesonCut(.7),
      ],
      'b.jpg': <BottleCut>[_montesCut(.35)],
    });
    await _open(tester, photos: photos.bottles, recognizer: photos);
    await _shoot(tester, 'b.jpg');
    // The test's phone has no camera to draw the line over, so the line
    // is read where the camera is handed it.
    LabelCameraScreen camera() =>
        tester.widget<LabelCameraScreen>(find.byType(LabelCameraScreen));
    expect(camera().notice, isNull);
    await _shoot(tester, 'a.jpg');
    expect(camera().notice, labelCameraSeveralHint);

    await _tap(tester, 'label-camera-results');
    expect(photos.read, <String>['b.jpg', 'a.jpg']);
    // The wine of the first photo has no face, so only the bottle in the
    // middle of the second is listed.
    expect(_listed, findsOneWidget);
    expect(_row(_glenfiddich), findsOneWidget);
    expect(_row(_montes), findsNothing);
    expect(find.text(_ardbeg.displayName), findsNothing);
    expect(find.text(_jameson.displayName), findsNothing);
  });

  testWidgets('a bottle outside what the viewfinder showed is not read, '
      'however near the middle', (tester) async {
    final photos = _Photos(<String, List<BottleCut>>{
      'a.jpg': <BottleCut>[
        (
          box: const BottleBox(left: 0, top: .3, right: .1, bottom: .7),
          lines: labelLines(const <String>['아드벡', '10년']),
        ),
        (
          box: const BottleBox(left: .4, top: 0, right: .6, bottom: .2),
          lines: labelLines(const <String>['제임슨']),
        ),
      ],
    });
    await _open(tester, photos: photos.bottles, recognizer: photos);
    await _shoot(tester, 'a.jpg', shown: const Rect.fromLTRB(0, .125, 1, .875));
    expect(
      tester.widget<LabelCameraScreen>(find.byType(LabelCameraScreen)).notice,
      isNull,
      reason: 'one bottle was in the picture',
    );
    await _tap(tester, 'label-camera-results');

    expect(find.text(_ardbeg.displayName), findsOneWidget);
    expect(find.text(_jameson.displayName), findsNothing);
  });

  testWidgets('the shutter rests at five photos', (tester) async {
    await _open(tester, photos: const <String, List<BottleCut>>{});
    for (var i = 0; i < labelCameraShotsMax + 1; i++) {
      await _shoot(tester, '$i.jpg');
    }
    expect(
      find.descendant(
        of: _key('label-camera-shots'),
        matching: find.text('$labelCameraShotsMax'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('검색 adds the drink chosen by name at its place, and says so; '
      'one listed already is not added twice', (tester) async {
    await _open(
      tester,
      photos: <String, List<BottleCut>>{
        'a.jpg': <BottleCut>[_ardbegCut(.05)],
      },
    );
    await _shoot(tester, 'a.jpg');
    await _tap(tester, 'label-camera-results');

    await _tap(tester, 'label-results-search');
    expect(find.text(labelSearchTitle), findsOneWidget);
    expect(_key('taste-fit-label-button'), findsNothing);
    await typeSearch(tester, '글렌피딕');
    await tester.pumpAndSettle();
    await tester.tap(find.text(_glenfiddich.displayName));
    await tester.pumpAndSettle();

    expect(find.byType(LabelResultsScreen), findsOneWidget);
    expect(
      find.text(labelSearchAddedNotice(_glenfiddich.displayName)),
      findsOneWidget,
    );
    expect(_top(tester, _glenfiddich), lessThan(_top(tester, _ardbeg)));
    expect(_listed, findsNWidgets(2));

    await _tap(tester, 'label-results-search');
    await typeSearch(tester, '아드벡');
    await tester.pumpAndSettle();
    await tester.tap(find.text(_ardbeg.displayName).last);
    await tester.pumpAndSettle();
    expect(find.text(labelSearchListedNotice), findsOneWidget);
    expect(_listed, findsNWidgets(2));

    // Leaving the search adds nothing.
    await _tap(tester, 'label-results-search');
    await tester.tap(find.byTooltip('이전 화면으로 이동'));
    await tester.pumpAndSettle();
    expect(_listed, findsNWidgets(2));
  });

  testWidgets('with a menu way on, 술병 and 메뉴판 stand over the shutter: '
      'menu photos are only taken and handed on whole, and the modes rest '
      'once a photo is taken', (tester) async {
    final handed = <List<String>>[];
    await _open(
      tester,
      photos: const <String, List<BottleCut>>{},
      onMenuPhotos: (photos) =>
          handed.add(<String>[for (final photo in photos) photo.path]),
    );
    await _tap(tester, 'label-camera-mode-menu');
    await _shoot(tester, 'menu-1.jpg');
    await _shoot(tester, 'menu-2.jpg');

    // A second kind would mix in: the modes rest until the photos go.
    await _tap(tester, 'label-camera-mode-bottle');
    await _tap(tester, 'label-camera-results');
    expect(handed, <List<String>>[
      <String>['menu-1.jpg', 'menu-2.jpg'],
    ]);
    expect(find.byType(LabelReadingScreen), findsNothing);
  });

  testWidgets('without a menu way on, the camera shows no modes', (
    tester,
  ) async {
    await _open(tester, photos: const <String, List<BottleCut>>{});
    expect(_key('label-camera-mode-menu'), findsNothing);
  });
}
