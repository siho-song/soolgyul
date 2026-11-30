import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';
import 'package:soolgyul/src/features/taste_fit/data/saved_drinks_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/fit_judgments_screens.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_scan_flow.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_results_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_search_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/fit_judgments_section.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';
import 'package:soolgyul/src/widgets/app_button.dart';

import '../support/app_test_harness.dart';
import '../support/fake_fit_judgments.dart';
import '../support/fake_search.dart';

const _balvenie = CatalogDrink(
  id: 'balvenie-12',
  displayName: '발베니 더블우드 12년',
  category: DrinkCategory.whisky,
);
const _dassai = CatalogDrink(
  id: 'dassai-45',
  displayName: '닷사이 준마이 다이긴죠 45',
  category: DrinkCategory.sake,
);
const _montes = CatalogDrink(
  id: 'montes',
  displayName: '몬테스 알파 시라',
  category: DrinkCategory.redWine,
);

FitJudgment _judgment(
  String id,
  FitJudgmentSource source,
  List<CatalogDrink> drinks,
) => FitJudgment(
  id: id,
  source: source,
  judgedAt: DateTime(2026, 11, 30),
  drinks: drinks,
);

final _menu = _judgment('menu-1', FitJudgmentSource.menu, const <CatalogDrink>[
  _montes,
  _balvenie,
  _dassai,
]);
final _album = _judgment(
  'album-1',
  FitJudgmentSource.album,
  const <CatalogDrink>[_dassai],
);
final _bottle = _judgment(
  'bottle-1',
  FitJudgmentSource.bottle,
  const <CatalogDrink>[_balvenie],
);
final _older = _judgment(
  'bottle-0',
  FitJudgmentSource.bottle,
  const <CatalogDrink>[_montes],
);

class _Faces implements TasteFitGateway {
  @override
  Future<TasteFitResponse> judge(List<String> productIds) async =>
      TasteFitResponse(
        hasCards: true,
        verdicts: <String, TasteFitVerdict>{
          _montes.id: TasteFitVerdict(
            productId: _montes.id,
            badge: TasteFitBadge.caution,
            headline: '',
          ),
          _dassai.id: TasteFitVerdict(
            productId: _dassai.id,
            badge: TasteFitBadge.star,
            headline: '',
          ),
        },
      );
}

/// The saved drinks gateway as the app has it: it keeps the judgments too.
class _Account extends FakeFitJudgments implements SavedDrinksGateway {
  _Account({super.stored});

  @override
  Future<SavedDrinksPage> fetch({int offset = 0}) async =>
      const SavedDrinksPage(drinks: <CatalogDrink>[], total: 0);

  @override
  Future<bool> isSaved(String drinkId) async => false;

  @override
  Future<void> save(String drinkId, {TasteFitBadge? badge}) async {}

  @override
  Future<void> unsave(String drinkId) async {}
}

void main() {
  group('a judgment being made', () {
    test(
      'keeps the faced drinks of its list under one judgment as it '
      'grows; a failed write is let go and the next carries everything',
      () async {
        final kept = FakeFitJudgments();
        final log = FitJudgmentLog(kept);
        final record = log.start(FitJudgmentSource.menu);
        final faces = await _Faces().judge(const <String>[]);

        record.keep(const <CatalogDrink>[], faces);
        // No face for the whisky: nothing to keep yet.
        record.keep(const <CatalogDrink>[_balvenie], faces);
        record.keep(const <CatalogDrink>[_montes], null);
        await pumpEventQueue();
        expect(kept.stored, isEmpty);

        record.keep(const <CatalogDrink>[_montes], faces);
        await pumpEventQueue();
        kept.failWrite = true;
        record.keep(const <CatalogDrink>[_montes, _balvenie, _dassai], faces);
        await pumpEventQueue();
        kept.failWrite = false;
        record.keep(const <CatalogDrink>[_montes, _balvenie, _dassai], faces);
        await pumpEventQueue();

        expect(kept.stored, hasLength(1));
        expect(kept.stored.single.source, FitJudgmentSource.menu);
        expect(kept.drinkIdsOf(kept.stored.single.id), <String>[
          _montes.id,
          _dassai.id,
        ]);
        expect(log.changes.value, 2);
      },
    );
  });

  group('the home section', () {
    Future<List<String>> pump(
      WidgetTester tester,
      FitJudgmentLog log, {
      VoidCallback? onMore,
    }) async {
      final opened = <String>[];
      await pumpTestScreen(
        tester,
        SingleChildScrollView(
          child: FitJudgmentsSection(
            log: log,
            onOpen: (judgment) => opened.add(judgment.id),
            onMore: onMore ?? () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('shows the last ones as cards to swipe, each opening its '
        'list, and 더보기', (tester) async {
      final kept = FakeFitJudgments(
        stored: <FitJudgment>[_menu, _album, _bottle, _older],
      );
      var more = 0;
      final opened = await pump(
        tester,
        FitJudgmentLog(kept),
        onMore: () => more++,
      );

      expect(find.text(fitJudgmentsTitle), findsOneWidget);
      final first = find.byKey(const ValueKey<String>('fit-judgment-menu-1'));
      expect(
        find.descendant(of: first, matching: find.text('몬테스 알파 시라')),
        findsOneWidget,
      );
      for (final mark in <String>['메뉴판', '11.30', '3병']) {
        expect(
          find.descendant(of: first, matching: find.text(mark)),
          findsOneWidget,
        );
      }

      await tester.tap(first);
      expect(opened, <String>['menu-1']);

      await tester.drag(
        find.byKey(const ValueKey<String>('home-judgments-carousel')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('fit-judgment-album-1')),
      );
      expect(opened, <String>['menu-1', 'album-1']);

      await tester.tap(find.text(fitJudgmentsMoreLabel));
      expect(more, 1);
    });

    testWidgets('is not drawn with none, or when the list fails, and comes '
        'when one is kept', (tester) async {
      final kept = FakeFitJudgments(catalog: const <CatalogDrink>[_dassai]);
      final log = FitJudgmentLog(kept);
      await pump(tester, log);
      expect(find.text(fitJudgmentsTitle), findsNothing);

      log.start(FitJudgmentSource.album).keep(const <CatalogDrink>[
        _dassai,
      ], await _Faces().judge(const <String>[]));
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsTitle), findsOneWidget);
      expect(find.text(_dassai.displayName), findsOneWidget);

      kept.failLoad = true;
      log.changes.value++;
      await tester.pumpAndSettle();
      expect(find.text(_dassai.displayName), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the 더보기 screen', () {
    Future<(FakeFitJudgments, FitJudgmentsEditing)> pump(
      WidgetTester tester,
    ) async {
      final kept = FakeFitJudgments(
        stored: <FitJudgment>[_menu, _album, _bottle],
      );
      final editing = FitJudgmentsEditing();
      addTearDown(editing.dispose);
      await pumpTestScreen(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Align(
              alignment: Alignment.centerRight,
              child: FitJudgmentsDeleteChip(editing: editing),
            ),
            Expanded(
              child: FitJudgmentsScreen(
                log: FitJudgmentLog(kept),
                editing: editing,
                onOpen: (_) {},
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      return (kept, editing);
    }

    Finder chip() => find.byKey(const ValueKey('fit-judgments-delete-chip'));
    Finder picked() =>
        find.byKey(const ValueKey('fit-judgments-delete-picked'));
    Finder clear() => find.byKey(const ValueKey('fit-judgments-clear'));

    testWidgets('a chip keeps one source; 전체 again lists them all', (
      tester,
    ) async {
      final (kept, _) = await pump(tester);
      expect(find.byType(FitJudgmentRow), findsNWidgets(3));

      await tester.tap(find.byKey(const ValueKey('fit-judgments-filter-menu')));
      await tester.pumpAndSettle();
      expect(find.byType(FitJudgmentRow), findsOneWidget);
      expect(kept.askedSources.last, FitJudgmentSource.menu);

      await tester.tap(find.byKey(const ValueKey('fit-judgments-filter-all')));
      await tester.pumpAndSettle();
      expect(find.byType(FitJudgmentRow), findsNWidgets(3));
    });

    testWidgets('지우기 starts picking: rows are checked instead of opened, '
        'and the checked ones go; 취소 ends it', (tester) async {
      final (kept, editing) = await pump(tester);
      expect(find.text(fitJudgmentsDeleteLabel), findsOneWidget);
      expect(clear(), findsNothing);

      await tester.tap(chip());
      await tester.pumpAndSettle();
      expect(editing.selecting, isTrue);
      expect(find.text(fitJudgmentsCancelLabel), findsOneWidget);
      expect(tester.widget<AppButton>(picked()).onPressed, isNull);

      await tester.tap(find.text('닷사이 준마이 다이긴죠 45'));
      await tester.tap(find.text('발베니 더블우드 12년'));
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsDeletePickedLabel(2)), findsOneWidget);

      kept.failWrite = true;
      await tester.tap(picked());
      await tester.pumpAndSettle();
      expect(find.byType(FitJudgmentRow), findsNWidgets(3));
      expect(editing.selecting, isTrue);
      // The notice that says so goes, uncovering the bar again.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      kept.failWrite = false;
      await tester.tap(picked());
      await tester.pumpAndSettle();
      expect(kept.stored.map((one) => one.id), <String>['menu-1']);
      expect(find.byType(FitJudgmentRow), findsOneWidget);
      expect(editing.selecting, isFalse);
      expect(clear(), findsNothing);

      await tester.tap(chip());
      await tester.pumpAndSettle();
      await tester.tap(chip());
      await tester.pumpAndSettle();
      expect(editing.selecting, isFalse);
    });

    testWidgets('전체 지우기 asks first, then empties it and the chip goes', (
      tester,
    ) async {
      final (kept, _) = await pump(tester);
      await tester.tap(chip());
      await tester.pumpAndSettle();

      await tester.tap(clear());
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsClearTitle), findsOneWidget);
      await tester.tap(find.text(fitJudgmentsCancelLabel).last);
      await tester.pumpAndSettle();
      expect(kept.stored, hasLength(3));

      await tester.tap(clear());
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('fit-judgments-clear-confirm')),
      );
      await tester.pumpAndSettle();
      expect(kept.stored, isEmpty);
      expect(find.text(fitJudgmentsEmpty), findsOneWidget);
      expect(chip(), findsNothing);
    });
  });

  testWidgets('a judgment opened again ranks its drinks by the faces now, '
      'takes no more photos, and opens a drink', (tester) async {
    final selected = <TasteFitSelection>[];
    await pumpTestScreen(
      tester,
      FitJudgmentResults(
        judgment: _menu,
        tasteFitGateway: _Faces(),
        onSelect: selected.add,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(labelResultsRankNote), findsOneWidget);
    // Back at the top left, no ✕; no more photos and no name search.
    expect(find.byKey(const ValueKey('label-results-back')), findsOneWidget);
    expect(find.byKey(const ValueKey('label-results-close')), findsNothing);
    expect(find.byKey(const ValueKey('label-results-more')), findsNothing);
    expect(find.byKey(const ValueKey('label-results-search')), findsNothing);
    expect(find.text(labelResultsRankTitle), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(_dassai.displayName)).dy,
      lessThan(tester.getTopLeft(find.text(_montes.displayName)).dy),
    );

    // The whisky has no face now, so it is not listed.
    expect(find.text(_balvenie.displayName), findsNothing);

    await tester.tap(find.text(_montes.displayName));
    expect(selected.single.drink, _montes);
    expect(selected.single.verdict?.badge, TasteFitBadge.caution);
  });

  testWidgets('home leads to 더보기 and a judgment opens its list', (
    tester,
  ) async {
    final router = AppRouter(
      initialRoute: AppRoute.home,
      child: AppFlow(
        initialRoute: AppRoute.home,
        savedDrinksGateway: _Account(stored: <FitJudgment>[_menu, _album]),
        tasteFitGateway: _Faces(),
      ),
    );
    addTearDown(router.dispose);
    useTestViewport(tester, const Size(411, 1100));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerDelegate: router,
          routeInformationParser: AppRouteInformationParser(
            fallback: AppRoute.home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(fitJudgmentsTitle), findsOneWidget);

    await tester.tap(find.text(fitJudgmentsMoreLabel));
    await tester.pumpAndSettle();
    expect(router.currentRoute, AppRoute.fitJudgments);
    expect(find.byType(FitJudgmentsScreen), findsOneWidget);

    await tester.tap(find.text('몬테스 알파 시라 외 2병'));
    await tester.pumpAndSettle();
    expect(find.byType(FitJudgmentResults), findsOneWidget);
  });

  testWidgets('the home tiles open the camera and the album over the app', (
    tester,
  ) async {
    var picks = 0;
    final router = AppRouter(
      initialRoute: AppRoute.home,
      child: AppFlow(
        initialRoute: AppRoute.home,
        catalogSearchGateway: _PhotoCatalog(),
        // Closed without a photo.
        labelPhotoPicker: () async {
          picks++;
          return null;
        },
      ),
    );
    addTearDown(router.dispose);
    useTestViewport(tester, const Size(411, 1100));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerDelegate: router,
          routeInformationParser: AppRouteInformationParser(
            fallback: AppRoute.home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The camera, with its two modes; this test has no camera to show.
    await tester.tap(find.byKey(const ValueKey<String>('home-scan-camera')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(LabelScanFlow), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('label-camera-mode-menu')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey<String>('label-camera-close')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('home-find-in-photo')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(picks, 1);
  });
}

/// A catalog that can name drinks on a photo, as the app's has.
class _PhotoCatalog with SearchManyByOne implements PhotoDrinksSearch {
  @override
  Future<List<CatalogDrink>> search(
    String query, {
    int limit = 20,
    int offset = 0,
  }) async => const <CatalogDrink>[];

  @override
  Future<PhotoDrinks> drinksOnPhoto(
    List<PhotoLine> lines,
    PhotoList list,
  ) async => const PhotoDrinks(found: <CatalogDrink>[], missed: <String>[]);
}
