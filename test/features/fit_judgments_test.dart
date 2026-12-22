import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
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

class _Faces with FitRowsByJudging {
  @override
  Future<TasteFitResponse> judge(List<String> productIds) async =>
      TasteFitResponse(
        hasCards: true,
        verdicts: <String, TasteFitVerdict>{
          _montes.id: fitVerdict(
            _montes.id,
            TasteFitBadge.caution,
            headline: '',
          ),
          _dassai.id: fitVerdict(_dassai.id, TasteFitBadge.star, headline: ''),
        },
      );
}

/// Answers with [answer], completed by the test.
class _SlowFaces with FitRowsByJudging {
  Completer<TasteFitResponse> answer = Completer<TasteFitResponse>();

  @override
  Future<TasteFitResponse> judge(List<String> productIds) => answer.future;
}

/// The saved drinks gateway as the app has it: it keeps the judgments too.
class _Account extends FakeFitJudgments implements SavedDrinksGateway {
  _Account({super.stored}) : super(fit: _Faces());

  @override
  Future<bool> isSaved(String drinkId) async => false;

  @override
  Future<void> save(String drinkId, {TasteFitBadge? badge}) async {}

  @override
  Future<void> unsave(String drinkId) async {}
}

void main() {
  group('a judgment being made', () {
    test('grows on the server under one id; 최근 스캔한 술 hears of it once '
        'it shows a drink, and the newer of two answers stands', () async {
      final kept = FakeFitJudgments(
        drinks: const <CatalogDrink>[_balvenie, _montes, _dassai],
        fit: _Faces(),
      );
      final log = FitJudgmentLog(kept);

      // The whisky has no face: it is only noted as left out.
      final none = await log.addDrink(
        'j',
        FitJudgmentSource.menu,
        _balvenie.id,
      );
      expect(none.rows, isEmpty);
      expect(none.leftOut, isTrue);
      expect(log.changes.value, 0);

      final first = await log.addDrink('j', FitJudgmentSource.menu, _montes.id);
      final second = await log.addDrink(
        'j',
        FitJudgmentSource.menu,
        _dassai.id,
      );
      expect(
        <String>[for (final row in second.rows) row.drink.id],
        <String>[_dassai.id, _montes.id],
      );
      expect(log.changes.value, 2);
      expect(first.newer(second), same(second));
      expect(second.newer(first), same(second));
      expect(kept.stored.single.source, FitJudgmentSource.menu);
    });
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

    testWidgets('shows the last three, each opening its list, and 더보기', (
      tester,
    ) async {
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
      expect(find.text('몬테스 알파 시라 외 2병'), findsOneWidget);
      expect(find.text('메뉴판 · 2026.11.30'), findsOneWidget);
      expect(find.text('앨범 · 2026.11.30'), findsOneWidget);
      expect(find.byType(FitJudgmentRow), findsNWidgets(3));

      await tester.tap(find.text('몬테스 알파 시라 외 2병'));
      expect(opened, <String>['menu-1']);
      await tester.tap(find.text(fitJudgmentsMoreLabel));
      expect(more, 1);
    });

    testWidgets('with none is not drawn at all, no title and no note; one '
        'kept takes its place; a list read again that fails keeps the rows '
        'and says so', (tester) async {
      final kept = FakeFitJudgments(
        drinks: const <CatalogDrink>[_dassai],
        fit: _Faces(),
      );
      final log = FitJudgmentLog(kept);
      await pump(tester, log);
      expect(find.text(fitJudgmentsTitle), findsNothing);
      expect(find.text(fitJudgmentsMoreLabel), findsNothing);
      // The 카메라로 찍기 tile above already opens the camera.
      expect(find.text(fitJudgmentsScanLabel), findsNothing);
      expect(find.byType(FitJudgmentRow), findsNothing);

      await tester.runAsync(
        () => log.addDrink('album-2', FitJudgmentSource.album, _dassai.id),
      );
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsTitle), findsOneWidget);
      expect(find.text(_dassai.displayName), findsOneWidget);
      expect(find.text(fitJudgmentsMoreLabel), findsOneWidget);

      kept.failLoad = true;
      log.reread();
      await tester.pumpAndSettle();
      expect(find.text(_dassai.displayName), findsOneWidget);
      expect(find.text(fitJudgmentsLoadFailed), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is not drawn while the first list loads', (tester) async {
      final kept = _Pending();
      await pumpTestScreen(
        tester,
        FitJudgmentsSection(
          log: FitJudgmentLog(kept),
          onOpen: (_) {},
          onMore: () {},
        ),
      );
      expect(find.text(fitJudgmentsTitle), findsNothing);

      // With nothing kept, the answer leaves the section undrawn too.
      kept.answer.complete();
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsTitle), findsNothing);
      expect(find.byType(FitJudgmentRow), findsNothing);
    });

    testWidgets('a list that fails at first says so with the retry, and '
        'one kept meanwhile elsewhere comes when it is read again', (
      tester,
    ) async {
      final kept = FakeFitJudgments(stored: <FitJudgment>[_album])
        ..failLoad = true;
      final log = FitJudgmentLog(kept);
      await pump(tester, log);
      expect(find.text(fitJudgmentsTitle), findsOneWidget);
      expect(find.text(fitJudgmentsLoadFailed), findsOneWidget);

      kept.failLoad = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsLoadFailed), findsNothing);
      expect(find.byType(FitJudgmentRow), findsOneWidget);

      // Kept on another phone: here when the home is read again.
      kept.stored.insert(0, _menu);
      log.reread();
      await tester.pumpAndSettle();
      expect(find.byType(FitJudgmentRow), findsNWidgets(2));
    });
  });

  group('the 더보기 screen', () {
    Future<(FakeFitJudgments, FitJudgmentsEditing)> pump(
      WidgetTester tester, {
      List<FitJudgment>? stored,
      VoidCallback? onScan,
    }) async {
      final kept = FakeFitJudgments(
        stored: stored ?? <FitJudgment>[_menu, _album, _bottle],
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
                onScan: onScan,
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

    testWidgets('picking goes on across the chips: a checked one of another '
        'kind stays checked and counted', (tester) async {
      final (kept, editing) = await pump(tester);
      await tester.tap(chip());
      await tester.pumpAndSettle();
      await tester.tap(find.text('닷사이 준마이 다이긴죠 45'));
      await tester.tap(find.text('발베니 더블우드 12년'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('fit-judgments-filter-menu')));
      await tester.pumpAndSettle();
      expect(editing.selecting, isTrue);
      expect(find.text(fitJudgmentsDeletePickedLabel(2)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fit-judgments-filter-all')));
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsDeletePickedLabel(2)), findsOneWidget);
      final marks = tester.widgetList<Semantics>(
        find.descendant(
          of: find.byType(FitJudgmentRow),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.checked != null,
          ),
        ),
      );
      expect(marks.where((mark) => mark.properties.checked!).length, 2);
      expect(kept.stored, hasLength(3));
    });

    testWidgets('a kind with none says so, and 삭제 stays for the others', (
      tester,
    ) async {
      final (kept, editing) = await pump(tester);
      kept.stored.removeWhere((one) => one.source == FitJudgmentSource.bottle);
      await tester.tap(chip());
      await tester.pumpAndSettle();
      await tester.tap(find.text('닷사이 준마이 다이긴죠 45'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('fit-judgments-filter-bottle')),
      );
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsKindEmpty), findsOneWidget);
      expect(find.text(fitJudgmentsEmpty), findsNothing);
      expect(chip(), findsOneWidget);
      expect(editing.selecting, isTrue);
      expect(find.text(fitJudgmentsDeletePickedLabel(1)), findsOneWidget);
    });

    testWidgets('with none at all it offers 술병 찍기, which opens the camera; '
        'an empty kind does not', (tester) async {
      var scans = 0;
      await pump(tester, stored: <FitJudgment>[], onScan: () => scans++);
      expect(find.text(fitJudgmentsEmpty), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('fit-judgments-scan')));
      expect(scans, 1);

      await tester.tap(
        find.byKey(const ValueKey('fit-judgments-filter-bottle')),
      );
      await tester.pumpAndSettle();
      expect(find.text(fitJudgmentsKindEmpty), findsOneWidget);
      expect(find.text(fitJudgmentsScanLabel), findsNothing);
    });

    testWidgets('with some kept there is no 술병 찍기', (tester) async {
      await pump(tester, stored: <FitJudgment>[_menu], onScan: () {});
      expect(find.byType(FitJudgmentRow), findsOneWidget);
      expect(find.text(fitJudgmentsScanLabel), findsNothing);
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
        log: FitJudgmentLog(
          FakeFitJudgments(stored: <FitJudgment>[_menu], fit: _Faces()),
        ),
        onSelect: selected.add,
      ),
    );
    await tester.pumpAndSettle();

    // Back at the top left, no ✕; no more photos and no name search.
    expect(find.byKey(const ValueKey('label-results-back')), findsOneWidget);
    expect(find.byKey(const ValueKey('label-results-close')), findsNothing);
    expect(find.byKey(const ValueKey('label-results-more')), findsNothing);
    expect(find.byKey(const ValueKey('label-results-search')), findsNothing);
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

  testWidgets('a judgment opened again that shows no drink closes for a new '
      'scan or the name search; with no camera the note names only the '
      'search', (tester) async {
    final empty = _judgment('bottle-9', FitJudgmentSource.bottle, const []);
    final done = <String>[];
    Future<void> open({required bool camera}) async {
      await pumpTestScreen(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => openFitJudgment(
              context,
              judgment: empty,
              log: FitJudgmentLog(
                FakeFitJudgments(stored: <FitJudgment>[empty], fit: _Faces()),
              ),
              onSelect: (_) {},
              onRetake: camera ? () => done.add('retake') : null,
              onSearch: () => done.add('search'),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open(camera: true);
    expect(find.text(labelResultsNoneNote), findsOneWidget);
    expect(find.byKey(const ValueKey('label-results-more')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('label-results-none-retake')));
    await tester.pumpAndSettle();
    expect(done, <String>['retake']);
    expect(find.byType(FitJudgmentResults), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('label-results-none-search')));
    await tester.pumpAndSettle();
    expect(done, <String>['retake', 'search']);
    expect(find.byType(FitJudgmentResults), findsNothing);

    await open(camera: false);
    expect(find.text(fitJudgmentNoneSearchNote), findsOneWidget);
    expect(
      find.byKey(const ValueKey('label-results-none-retake')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('label-results-none-search')),
      findsOneWidget,
    );
  });

  testWidgets('a judgment opened again says its drinks are being checked, '
      'and when the faces cannot be had, says so with the retry', (
    tester,
  ) async {
    final faces = _SlowFaces();
    await pumpTestScreen(
      tester,
      FitJudgmentResults(
        judgment: _menu,
        log: FitJudgmentLog(
          FakeFitJudgments(stored: <FitJudgment>[_menu], fit: faces),
        ),
        onSelect: (_) {},
      ),
    );
    await tester.pump();
    expect(find.text(labelResultsCheckingTitle), findsOneWidget);
    expect(find.text(labelResultsUnjudgedTitle), findsNothing);

    faces.answer.completeError(const TasteFitGatewayException());
    await tester.pumpAndSettle();
    expect(find.text(labelResultsUnjudgedTitle), findsNothing);
    expect(
      find.byKey(const ValueKey('fit-judgment-results-failed')),
      findsOneWidget,
    );

    faces.answer = Completer<TasteFitResponse>();
    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(find.text(labelResultsCheckingTitle), findsOneWidget);
    faces.answer.complete(await _Faces().judge(const <String>[]));
    await tester.pumpAndSettle();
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

  testWidgets('the search bar\'s camera sheet opens the camera and the album '
      'over the app', (tester) async {
    var picks = 0;
    final router = AppRouter(
      initialRoute: AppRoute.home,
      child: AppFlow(
        initialRoute: AppRoute.home,
        catalogSearchGateway: _PhotoCatalog(),
        savedDrinksGateway: _Account(),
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
    // The camera, with its two modes; this test has no camera to show. The
    // search bar's camera opens the sheet, and its first way in is the
    // label camera.
    await tester.tap(
      find.byKey(const ValueKey<String>('home-camera-button')),
    );
    await tester.pumpAndSettle();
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

    await tester.tap(
      find.byKey(const ValueKey<String>('home-camera-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('home-find-in-photo')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(picks, 1);
  });
}

/// A catalog with nothing in it.
class _PhotoCatalog with SearchManyByOne {
  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async => CatalogMatches(const <CatalogDrink>[]);
}

/// Judgments that answer only once [answer] completes.
class _Pending extends FakeFitJudgments {
  final Completer<void> answer = Completer<void>();

  @override
  Future<FitJudgmentsPage> judgments({
    FitJudgmentSource? source,
    int offset = 0,
    int limit = 20,
  }) async {
    await answer.future;
    return super.judgments(source: source, offset: offset, limit: limit);
  }
}
