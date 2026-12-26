import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/core/analytics.dart';
import 'package:soolgyul/src/core/errors/connection_failure.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_layout.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_text_recognizer.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_results_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_scan_flow.dart'
    show labelCameraLeaveTitle, labelSearchAddedNotice, labelSearchListedNotice;
import 'package:soolgyul/src/features/taste_fit/presentation/photo_drinks_flow.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_search_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/label_reading_screen.dart';
import 'package:soolgyul/src/widgets/failure_words.dart';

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
class _SharingReader extends _Reader implements ScanPhotoEncoder {
  final encoded = <String>[];

  @override
  Future<Uint8List?> scanPhoto(String imagePath) async {
    encoded.add(imagePath);
    if (imagePath == 'deal') throw const LabelTextRecognitionException();
    return Uint8List.fromList([255, 216, 255]);
  }
}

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

/// Reads each photo as the label camera would a shot: one line, on a phone
/// that cuts no bottle out.
class _Label implements LabelTextRecognizer {
  @override
  Future<List<ReadLine>> recognizeLines(String imagePath) async => <ReadLine>[
    ReadLine(
      text: 'label of $imagePath',
      left: 0.2,
      top: 0.3,
      width: 0.5,
      height: 0.1,
    ),
  ];
}

/// Names what each photo's line says, as the server would; fails [fails]
/// times first, and always on the photos of [failing], with [cause]. While
/// [hold] is set, every answer waits for it.
class _Catalog with SearchManyByOne {
  _Catalog({this.fails = 0, this.failing = const <String>{}, this.cause});

  int fails;
  final Set<String> failing;
  final Object? cause;
  Completer<void>? hold;

  /// What each photo asked about was said to be a list of.
  final List<PhotoList> asked = <PhotoList>[];

  static const Map<String, List<CatalogDrink>> _photos =
      <String, List<CatalogDrink>>{
        'cart': <CatalogDrink>[_dassai, _kubota],
        'deal': <CatalogDrink>[_kubota, _montes],
        'none': <CatalogDrink>[],
      };

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async => CatalogMatches(const <CatalogDrink>[]);

  Future<List<CatalogDrink>> name(List<PhotoLine> lines, PhotoList list) async {
    asked.add(list);
    if (hold case final hold?) await hold.future;
    if (fails > 0 || failing.contains(lines.first.text)) {
      if (fails > 0) fails -= 1;
      throw FitListException(cause: cause);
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
/// [asks] records whether each pick was asked for from the list, and
/// [kept] the photos each pick opened with.
Future<List<TasteFitSelection>> _open(
  WidgetTester tester, {
  List<String> photos = const <String>[],
  List<List<String>>? batches,
  PhotoList list = PhotoList.cart,
  _Catalog? catalog,
  _Reader? reader,
  LabelTextRecognizer? bottleRecognizer,
  List<bool>? asks,
  List<List<String>>? kept,
  FitJudgmentLog? judgments,
  Analytics analytics = const NoAnalytics(),
  bool settle = true,
}) async {
  final search = catalog ?? _Catalog();
  final selected = <TasteFitSelection>[];
  final picks =
      batches?.toList() ??
      <List<String>>[
        for (final photo in photos) <String>[photo],
      ];
  final keptLog = kept;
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
                bottleRecognizer: bottleRecognizer,
                pickPhotos:
                    ({
                      bool more = false,
                      List<XFile> kept = const <XFile>[],
                    }) async {
                      asks?.add(more);
                      keptLog?.add(<String>[
                        for (final photo in kept) photo.path,
                      ]);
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
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await _pumpFrames(tester);
  }
  return selected;
}

/// Lets the page move on without waiting for the reading's animation.
Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 10; i += 1) {
    await tester.pump(const Duration(milliseconds: 100));
  }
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
  testWidgets(
    'album opt-in is per selection and compression failure leaves recognition intact',
    (tester) async {
      final reader = _SharingReader();
      final kept = _kept(_Catalog());
      await _open(
        tester,
        batches: [
          ['cart', 'deal'],
        ],
        reader: reader,
        judgments: FitJudgmentLog(kept),
        settle: false,
      );
      expect(find.text('스캔 사진 보관해도 괜찮을까요?'), findsOneWidget);
      expect(
        find.text(
          '서비스 개선에만 쓰고 자동 삭제돼요.\n'
          '동의 없이도 이용하실 수 있어요.',
        ),
        findsOneWidget,
      );
      expect(find.text('자세히 보기'), findsNothing);
      expect(find.text('동의 안 함'), findsOneWidget);
      expect(reader.encoded, isEmpty);
      await tester.tap(find.text('동의하기'));
      await tester.pumpAndSettle();
      expect(reader.encoded, ['cart', 'deal']);
      expect(kept.scanPhotos.first?.source, FitJudgmentSource.album);
      expect(kept.scanPhotos.first?.capturedAt, isNull);
      expect(kept.scanPhotos.first?.consentVersion, 'scan-v1');
      expect(kept.scanPhotos.first?.jpeg, '/9j/');
      expect(kept.scanPhotos.last, isNull);
      expect(_listed, findsNWidgets(3));
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'declining a menu keeps the scan and never encodes a full photo',
    (tester) async {
      final reader = _SharingReader();
      final kept = _kept(_Catalog());
      await _open(
        tester,
        photos: ['cart'],
        reader: reader,
        list: PhotoList.menu,
        judgments: FitJudgmentLog(kept),
        settle: false,
      );
      await tester.tap(find.text('동의 안 함'));
      await tester.pumpAndSettle();
      expect(reader.encoded, isEmpty);
      expect(kept.scanPhotos, [null]);
      expect(_listed, findsNWidgets(2));
    },
  );

  testWidgets('an album retry reuses the consent and the same scan ID', (
    tester,
  ) async {
    final kept = _kept(_Catalog(fails: 1));
    await _open(
      tester,
      photos: ['cart'],
      reader: _SharingReader(),
      judgments: FitJudgmentLog(kept),
      settle: false,
    );
    await tester.tap(find.text('동의하기'));
    await tester.pumpAndSettle();
    await tester.tap(_key('label-reading-retry'));
    await tester.pumpAndSettle();
    expect(kept.scanPhotos.first, isNotNull);
    expect(kept.scanPhotos.length, 2);
    expect(kept.scanPhotos.first!.id, kept.scanPhotos.last!.id);
    expect(_listed, findsNWidgets(2));
  });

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

  testWidgets('several album photos picked at once are read together, as a '
      'cart: their drinks listed once each', (tester) async {
    final catalog = _Catalog();
    final reader = _Reader();
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart', 'deal'],
      ],
      catalog: catalog,
      reader: reader,
    );
    expect(reader.read, <String>['cart', 'deal']);
    expect(catalog.asked, <PhotoList>[PhotoList.cart, PhotoList.cart]);
    expect(_listed, findsNWidgets(3));
    expect(_row(_kubota), findsOneWidget);
    expect(_row(_montes), findsOneWidget);
  });

  testWidgets('a photo from the album goes with how it reads as a bottle, '
      'for the server to tell a bottle from a list', (tester) async {
    final catalog = _Catalog();
    final kept = _kept(catalog);
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart', 'blank'],
      ],
      catalog: catalog,
      judgments: FitJudgmentLog(kept),
      bottleRecognizer: _Label(),
    );
    // A photo that reads nothing as a list is not sent at all.
    final bottle = kept.bottles.single!;
    expect(
      <String>[for (final line in bottle.lines) line.text],
      <String>['label of cart'],
    );
    expect((bottle.cut, bottle.photo), (false, null));
    expect(_listed, findsNWidgets(2));
  });

  testWidgets('a menu shot with the camera is a list, and is sent as one '
      'alone', (tester) async {
    final catalog = _Catalog();
    final kept = _kept(catalog);
    await _open(
      tester,
      photos: <String>['menu'],
      list: PhotoList.menu,
      catalog: catalog,
      judgments: FitJudgmentLog(kept),
      bottleRecognizer: _Label(),
    );
    expect(kept.bottles, <BottleOfPhoto?>[null]);
  });

  testWidgets('one of several photos whose answer did not come is left '
      'out, and the others are listed', (tester) async {
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart', 'deal'],
      ],
      list: PhotoList.menu,
      catalog: _Catalog(failing: <String>{'deal'}),
    );
    expect(find.text(labelReadingFailedTitle), findsNothing);
    expect(_listed, findsNWidgets(2));
    expect(_row(_dassai), findsOneWidget);
    expect(_row(_montes), findsNothing);
  });

  testWidgets('photos none of which was answered fail the reading, and '
      'trying again reads them all', (tester) async {
    final reader = _Reader();
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart', 'deal'],
      ],
      list: PhotoList.menu,
      catalog: _Catalog(fails: 2),
      reader: reader,
    );
    expect(find.text(labelReadingFailedTitle), findsOneWidget);
    expect(find.text(labelReadingFailedNote), findsOneWidget);
    await tester.tap(_key('label-reading-retry'));
    await tester.pumpAndSettle();
    expect(reader.read, <String>['cart', 'deal', 'cart', 'deal']);
    expect(_listed, findsNWidgets(3));
  });

  testWidgets('on the iPhone a swipe from the edge of the list asks before '
      'it closes', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _open(tester, photos: <String>['cart']);
    expect(find.byType(LabelResultsScreen), findsOneWidget);

    await _swipeFromEdge(tester);
    expect(find.text(photoDrinksLeaveTitle), findsOneWidget);
    await tester.tap(_key('photo-drinks-leave'));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoDrinksFlow), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a reading whose connection failed says so', (tester) async {
    await _open(
      tester,
      photos: <String>['cart'],
      catalog: _Catalog(
        fails: 1,
        cause: ConnectionFailure(StateError('offline')),
      ),
    );
    expect(find.text(ConnectionFailureWords.title), findsOneWidget);
    expect(find.text(ConnectionFailureWords.description), findsOneWidget);
    expect(find.text(labelReadingFailedTitle), findsNothing);
  });

  testWidgets('back from the reading of a menu opens its camera with the '
      'photos kept, whose photos are read; from 더 찍기 the camera closed '
      'leads back to the list', (tester) async {
    final reader = _Reader();
    final kept = <List<String>>[];
    final asks = <bool>[];
    final catalog = _Catalog(fails: 2, failing: <String>{'lost'});
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart', 'deal'],
        <String>['cart', 'deal', 'none'],
        <String>['lost'],
        <String>[],
      ],
      list: PhotoList.menu,
      catalog: catalog,
      reader: reader,
      kept: kept,
      asks: asks,
    );
    expect(find.text(labelReadingFailedTitle), findsOneWidget);

    await tester.tap(find.byTooltip('이전 화면으로 이동'));
    await tester.pumpAndSettle();
    expect(kept.last, <String>['cart', 'deal']);
    expect(asks.last, isFalse);
    expect(_listed, findsNWidgets(3));
    expect(reader.read.skip(2), <String>['cart', 'deal', 'none']);

    await tester.tap(find.text(labelResultsMoreLabel));
    await tester.pumpAndSettle();
    expect(find.text(labelReadingFailedTitle), findsOneWidget);
    await tester.tap(find.byTooltip('이전 화면으로 이동'));
    await tester.pumpAndSettle();
    expect(kept.last, <String>['lost']);
    expect(asks.last, isTrue);
    expect(find.byType(LabelResultsScreen), findsOneWidget);
    expect(_listed, findsNWidgets(3));
  });

  testWidgets('back from a menu still being read, the reading goes on: the '
      'same photos asked for again wait for it, read and sent once', (
    tester,
  ) async {
    final reader = _Reader();
    final catalog = _Catalog()..hold = Completer<void>();
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart', 'deal'],
        <String>['cart', 'deal'],
      ],
      list: PhotoList.menu,
      catalog: catalog,
      reader: reader,
      settle: false,
    );
    expect(find.byType(LabelReadingScreen), findsOneWidget);
    expect(catalog.asked, hasLength(2));

    await tester.binding.handlePopRoute();
    await _pumpFrames(tester);
    expect(find.byType(LabelReadingScreen), findsOneWidget);
    expect(reader.read, <String>['cart', 'deal']);
    expect(catalog.asked, hasLength(2));

    catalog.hold!.complete();
    await tester.pumpAndSettle();
    expect(_listed, findsNWidgets(3));
    expect(reader.read, <String>['cart', 'deal']);
    expect(catalog.asked, hasLength(2));
  });

  testWidgets('back to the list from more photos still being read, their '
      'drinks join it when answered', (tester) async {
    final catalog = _Catalog();
    await _open(tester, photos: <String>['cart', 'deal'], catalog: catalog);
    expect(_listed, findsNWidgets(2));

    catalog.hold = Completer<void>();
    await tester.tap(find.text(photoDrinksMoreLabel));
    await _pumpFrames(tester);
    expect(find.byType(LabelReadingScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _pumpFrames(tester);
    expect(find.byType(LabelResultsScreen), findsOneWidget);
    expect(_row(_montes), findsNothing);

    catalog.hold!.complete();
    await tester.pumpAndSettle();
    expect(_listed, findsNWidgets(3));
    expect(_row(_montes), findsOneWidget);
  });

  testWidgets('back from the first reading of a menu, the camera closed leaves '
      'for home', (tester) async {
    await _open(
      tester,
      batches: <List<String>>[
        <String>['cart'],
        <String>[],
      ],
      list: PhotoList.menu,
      catalog: _Catalog(fails: 1),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(find.byType(PhotoDrinksFlow), findsNothing);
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

  testWidgets('the menu camera opened with photos kept shows them in its '
      'stack, and closing asks first', (tester) async {
    useTestViewport(tester);
    List<XFile>? handed;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => handed = await shootMenu(
                Navigator.of(context),
                kept: <XFile>[XFile('cart'), XFile('deal')],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(_key('label-camera-shots'), findsOneWidget);
    await tester.tap(find.byTooltip('촬영 닫기'));
    await tester.pumpAndSettle();
    expect(find.text(labelCameraLeaveTitle), findsOneWidget);
    await tester.tap(_key('menu-camera-leave'));
    await tester.pumpAndSettle();
    expect(handed, isEmpty);
  });

  testWidgets('a photo that names no catalog drink says on a menu to shoot '
      'it again', (tester) async {
    await _open(tester, photos: <String>['none'], list: PhotoList.menu);
    expect(find.text(menuDrinksNoneNote), findsOneWidget);
  });

  testWidgets('an album photo that shows no drink offers 다른 사진 고르기, '
      'which asks for more photos, under the line', (tester) async {
    final asks = <bool>[];
    await _open(tester, photos: <String>['none'], asks: asks);
    expect(find.text(labelResultsNoneTitle), findsOneWidget);
    expect(_key('label-results-more'), findsNothing);
    expect(find.text(photoDrinksRetakeLabel), findsOneWidget);
    expect(find.text(labelResultsSearchByNameLabel), findsOneWidget);

    await tester.tap(_key('label-results-none-retake'));
    await tester.pumpAndSettle();
    expect(asks, <bool>[false, true]);
  });

  testWidgets('a menu that shows no drink offers 다시 찍기', (tester) async {
    await _open(tester, photos: <String>['none'], list: PhotoList.menu);
    expect(find.text(labelResultsRetakeLabel), findsOneWidget);
    expect(find.text(photoDrinksRetakeLabel), findsNothing);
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

  testWidgets('closing the list asks first, saying it can be seen again '
      'only when it was kept, and is counted with what it held', (
    tester,
  ) async {
    final counted = _Counted();
    await _open(tester, photos: <String>['cart'], analytics: counted);
    await tester.tap(_key('label-results-close'));
    await tester.pumpAndSettle();
    expect(find.text(photoDrinksLeaveTitle), findsOneWidget);
    expect(find.text(photoDrinksLeaveBody), findsOneWidget);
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

    // Nothing kept: a list with no drink.
    await _open(tester, photos: <String>['none']);
    await tester.tap(_key('label-results-close'));
    await tester.pumpAndSettle();
    expect(find.text(photoDrinksLeaveTitle), findsOneWidget);
    expect(find.text(photoDrinksLeaveBody), findsNothing);
  });

  test('an album request cancelled by a second tap picks nothing', () async {
    expect(
      await pickPhotoFromAlbum(
        openAlbum: () async =>
            throw PlatformException(code: 'multiple_request'),
      ),
      isEmpty,
    );
    await expectLater(
      pickPhotoFromAlbum(
        openAlbum: () async => throw PlatformException(code: 'no_access'),
      ),
      throwsA(isA<PlatformException>()),
    );
  });

  test('a second tap keeps the active album picker open', () async {
    final selection = Completer<List<XFile>>();
    final first = pickPhotoFromAlbum(openAlbum: () => selection.future);
    final second = await pickPhotoFromAlbum(
      openAlbum: () async => throw StateError('opened another picker'),
    );
    expect(second, isEmpty);

    final photo = XFile('first.jpg');
    selection.complete([photo]);
    expect(await first, [photo]);
    expect(await pickPhotoFromAlbum(openAlbum: () async => [photo]), [photo]);
  });

  testWidgets('a menu name several bottles go by waits under 추측; the '
      'bottle chosen on its sheet joins the list and the name leaves', (
    tester,
  ) async {
    const sherry = CatalogDrink(
      id: 'macallan-12-sherry',
      displayName: '맥캘란 12년 셰리 오크',
      category: DrinkCategory.whisky,
      styleLabel: '싱글 몰트 위스키',
      abvPercent: 40,
    );
    const doubleCask = CatalogDrink(
      id: 'macallan-12-double',
      displayName: '맥캘란 12년 더블 캐스크',
      category: DrinkCategory.whisky,
      styleLabel: '싱글 몰트 위스키',
      abvPercent: 40,
    );
    final catalog = _Catalog();
    final kept = FakeFitJudgments(
      photos: catalog.name,
      drinks: const <CatalogDrink>[sherry, doubleCask],
      untold: const <String, List<CatalogDrink>>{
        '맥켈란 12y': <CatalogDrink>[sherry, doubleCask],
      },
      fit: FakeTasteFit(
        _fit(<String, TasteFitBadge>{
          _dassai.id: TasteFitBadge.neutral,
          _kubota.id: TasteFitBadge.star,
          sherry.id: TasteFitBadge.star,
          doubleCask.id: TasteFitBadge.caution,
        }),
      ),
    );
    await _open(
      tester,
      photos: <String>['cart'],
      list: PhotoList.menu,
      catalog: catalog,
      judgments: FitJudgmentLog(kept),
    );
    expect(find.text('확인 2'), findsOneWidget);
    expect(find.text('추측 1'), findsOneWidget);

    await tester.tap(find.text('추측 1'));
    await tester.pumpAndSettle();
    expect(find.text('맥켈란 12y'), findsOneWidget);
    expect(find.text(labelResultsOneOfCount(2)), findsOneWidget);

    await tester.tap(find.text('맥켈란 12y'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(sherry.displayName));
    await tester.pumpAndSettle();
    expect(
      find.text(labelSearchAddedNotice(sherry.displayName)),
      findsOneWidget,
    );
    expect(find.text('확인 3'), findsOneWidget);
    expect(find.text('추측 0'), findsOneWidget);
    expect(find.text('맥켈란 12y'), findsNothing);
    expect(kept.drinkIdsOf(kept.stored.single.id), <String>[
      _dassai.id,
      _kubota.id,
      sherry.id,
    ]);
  });

  for (final tellsPick in <bool>[false, true]) {
    testWidgets(
      'a bottle picked for a menu name stays listed with the name '
      'on it; told ${tellsPick ? 'itself only the name leaves' : 'another bottle it leaves for that one'}',
      (tester) async {
        const sherry = CatalogDrink(
          id: 'macallan-12-sherry',
          displayName: '맥캘란 12년 셰리 오크',
          category: DrinkCategory.whisky,
          styleLabel: '싱글 몰트 위스키',
          abvPercent: 40,
        );
        const doubleCask = CatalogDrink(
          id: 'macallan-12-double',
          displayName: '맥캘란 12년 더블 캐스크',
          category: DrinkCategory.whisky,
          styleLabel: '싱글 몰트 위스키',
          abvPercent: 40,
        );
        Future<FakeFitJudgments> opened() async {
          final catalog = _Catalog();
          final kept = FakeFitJudgments(
            photos: catalog.name,
            drinks: const <CatalogDrink>[sherry, doubleCask],
            untold: const <String, List<CatalogDrink>>{
              '맥켈란 12y': <CatalogDrink>[doubleCask, sherry],
            },
            picks: const <String, String>{'맥켈란 12y': 'macallan-12-double'},
            fit: FakeTasteFit(
              _fit(<String, TasteFitBadge>{
                _dassai.id: TasteFitBadge.neutral,
                _kubota.id: TasteFitBadge.star,
                sherry.id: TasteFitBadge.star,
                doubleCask.id: TasteFitBadge.caution,
              }),
            ),
          );
          await _open(
            tester,
            photos: <String>['cart'],
            list: PhotoList.menu,
            catalog: catalog,
            judgments: FitJudgmentLog(kept),
          );
          // The pick is one of the judged; the name is on its row alone.
          expect(find.text('확인 3'), findsOneWidget);
          expect(find.textContaining('미확인'), findsNothing);
          expect(find.text(doubleCask.displayName), findsOneWidget);
          expect(find.text('맥켈란 12y'), findsNothing);
          await tester.tap(find.text(labelResultsOneOfCount(2)));
          await tester.pumpAndSettle();
          expect(find.text(labelResultsOneOfPickedSheetNote), findsOneWidget);
          return kept;
        }

        if (!tellsPick) {
          final other = await opened();
          await tester.tap(find.text(sherry.displayName));
          await tester.pumpAndSettle();
          expect(
            find.text(labelSearchAddedNotice(sherry.displayName)),
            findsOneWidget,
          );
          expect(find.text('확인 3'), findsOneWidget);
          expect(find.text(labelResultsOneOfCount(2)), findsNothing);
          expect(other.told, <(String, String)>[(sherry.id, '맥켈란 12y')]);
          expect(other.drinkIdsOf(other.stored.single.id), <String>[
            _dassai.id,
            _kubota.id,
            sherry.id,
          ]);

          return;
        }
        final same = await opened();
        await tester.tap(find.text(doubleCask.displayName).last);
        await tester.pumpAndSettle();
        expect(find.text(labelSearchListedNotice), findsNothing);
        expect(
          find.text(labelSearchAddedNotice(doubleCask.displayName)),
          findsNothing,
        );
        expect(find.text('확인 3'), findsOneWidget);
        expect(find.text(labelResultsOneOfCount(2)), findsNothing);
        expect(same.told, <(String, String)>[(doubleCask.id, '맥켈란 12y')]);
        expect(same.drinkIdsOf(same.stored.single.id), <String>[
          _dassai.id,
          _kubota.id,
          doubleCask.id,
        ]);
      },
    );
  }
}
