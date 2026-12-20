import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/flows/app_gateways.dart';
import 'package:soolgyul/src/app/flows/first_verdict_note_coordinator.dart';
import 'package:soolgyul/src/app/flows/flow_host.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_fit/data/first_verdict_note_memory.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/first_verdict_note.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/fit_lineup_screen.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';

const _balvenie = CatalogDrink(
  id: 'balvenie-12',
  displayName: '발베니 12년 더블우드',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트 위스키',
  abvPercent: 40,
);

/// What this phone remembers of the note; `null` is nobody signed in.
class _Note implements FirstVerdictNoteMemory {
  _Note([this.state = false]);

  bool? state;

  @override
  Future<bool?> shown() async => state;

  @override
  Future<void> rememberShown() async => state = true;
}

Future<void> _pumpApp(WidgetTester tester, _Note note, {int cards = 1}) async {
  useTestViewport(tester);
  openAppAtDebugRoute(AppRoute.tasteFitSearch);
  final catalog = FakeCatalog(const <CatalogDrink>[_balvenie]);
  await tester.pumpWidget(
    App(
      catalogSearchGateway: catalog,
      tasteFitGateway: FakeTasteFit(
        catalog: catalog,
        fitAnswer(<TasteFitVerdict>[
          fitVerdict(_balvenie.id, TasteFitBadge.star, headline: 'headline'),
        ], hasCards: cards > 0),
      ),
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      cardCountLoader: () async => cards,
      firstVerdictNoteMemory: note,
    ),
  );
  await tester.pumpAndSettle();
  // The search starts on 와인; the bottle is a whisky.
  await tester.tap(find.text('위스키'));
  await tester.pumpAndSettle();
}

/// Picks the bottle from the search: its fit opens with the verdict.
Future<void> _openFit(WidgetTester tester) async {
  await typeSearch(tester, '발베니');
  await tester.tap(find.text('발베니 12년 더블우드'));
  await tester.pumpAndSettle();
}

/// Back from the fit to the search.
Future<void> _leaveFit(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  for (var i = 0; i < 3; i++) {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Long enough for the verdict to have been on screen alone.
Future<void> _waitForNote(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

class _Host implements FlowHost {
  @override
  bool get mounted => true;

  @override
  BuildContext get context => throw UnimplementedError();

  @override
  AppRouter get router => throw UnimplementedError();

  @override
  void refresh(VoidCallback update) => update();

  @override
  void showFeedback(String message, {bool success = false}) {}

  @override
  void back() {}
}

void main() {
  testWidgets('a member with a record sees the note once, a moment after '
      'their first verdict, and 확인 closes it', (tester) async {
    final note = _Note();
    await _pumpApp(tester, note);

    await _openFit(tester);
    expect(find.text(firstVerdictNoteTitle), findsNothing);
    await _waitForNote(tester);
    expect(find.text(firstVerdictNoteTitle), findsOneWidget);
    expect(find.text(firstVerdictNoteBody), findsOneWidget);
    expect(note.state, isTrue);

    await tester.tap(
      find.byKey(const ValueKey<String>('first-verdict-note-ok')),
    );
    await tester.pumpAndSettle();
    expect(find.text(firstVerdictNoteTitle), findsNothing);
    expect(find.text('발베니 12년 더블우드'), findsWidgets);

    await _leaveFit(tester);
    await _openFit(tester);
    await _waitForNote(tester);
    expect(find.text(firstVerdictNoteTitle), findsNothing);
  });

  testWidgets('a member without a record never sees it', (tester) async {
    final note = _Note();
    await _pumpApp(tester, note, cards: 0);

    await _openFit(tester);
    await _waitForNote(tester);
    expect(find.text(firstVerdictNoteTitle), findsNothing);
    expect(note.state, isFalse);
  });

  testWidgets('a member who saw it on this phone does not see it again', (
    tester,
  ) async {
    await _pumpApp(tester, _Note(true));

    await _openFit(tester);
    await _waitForNote(tester);
    expect(find.text(firstVerdictNoteTitle), findsNothing);
  });

  testWidgets('a fit left at once shows nothing over the page behind; the '
      'next fit shows the note', (tester) async {
    final note = _Note();
    await _pumpApp(tester, note);

    await _openFit(tester);
    await _leaveFit(tester);
    await _waitForNote(tester);
    expect(find.text(firstVerdictNoteTitle), findsNothing);
    expect(note.state, isFalse);

    await _openFit(tester);
    await _waitForNote(tester);
    expect(find.text(firstVerdictNoteTitle), findsOneWidget);
  });

  testWidgets('a list of verdicts, as the 인기 술 opened from the web, '
      'reports its page once the faces are on it', (tester) async {
    final reported = <BuildContext>[];
    const lineup = LineupCard(
      key: 'whisky',
      kind: DrinkType.whisky,
      note: '가격대별 인기 술',
      count: 1,
      photos: <String>[],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FirstVerdictNoteScope(
          onVerdictShown: reported.add,
          child: FitLineupResults(
            lineup: lineup,
            gateway: FakeTasteFit(
              fitAnswer(<TasteFitVerdict>[
                fitVerdict(_balvenie.id, TasteFitBadge.star, headline: 'h'),
              ]),
              lineupCardList: const <LineupCard>[lineup],
              lineupDrinks: const <CatalogDrink>[_balvenie],
            ),
            onSelect: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('발베니 12년 더블우드'), findsOneWidget);
    expect(reported, hasLength(1));

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(reported, hasLength(1));
  });

  group('FirstVerdictNoteCoordinator', () {
    Future<BuildContext> pumpPage(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('ranking'))),
      );
      return tester.element(find.text('ranking'));
    }

    FirstVerdictNoteCoordinator coordinator(_Note note) =>
        FirstVerdictNoteCoordinator(
          _Host(),
          AppGateways(
            sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
            firstVerdictNote: note,
          ),
          cardCount: () async => 1,
        );

    testWidgets('waits for a notice on screen to go before the note', (
      tester,
    ) async {
      final page = await pumpPage(tester);
      final note = _Note();
      final notes = coordinator(note)..noticeShown();

      final shown = notes.verdictShown(page);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text(firstVerdictNoteTitle), findsNothing);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text(firstVerdictNoteTitle), findsOneWidget);
      expect(notes.takeJustShown(), isTrue);
      expect(notes.takeJustShown(), isFalse);

      await tester.tap(
        find.byKey(const ValueKey<String>('first-verdict-note-ok')),
      );
      await tester.pumpAndSettle();
      await shown;
    });

    testWidgets('shows nothing on the web, or to nobody signed in', (
      tester,
    ) async {
      final page = await pumpPage(tester);
      final web = FirstVerdictNoteCoordinator(
        _Host(),
        AppGateways(
          sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
          isWeb: true,
          firstVerdictNote: _Note(),
        ),
        cardCount: () async => 1,
      );
      final signedOut = coordinator(_Note(null));

      final both = Future.wait(<Future<void>>[
        web.verdictShown(page),
        signedOut.verdictShown(page),
      ]);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await both;
      expect(find.text(firstVerdictNoteTitle), findsNothing);
    });
  });
}
