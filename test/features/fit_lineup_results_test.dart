import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/fit_lineup_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_results_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_search_screen.dart';

import 'package:soolgyul/src/design/app_theme.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';

const _card = LineupCard(
  key: 'mart-whisky',
  kind: DrinkType.whisky,
  note: '마트 5~10만 원대',
  count: 3,
  photos: <String>[],
);
const _macallan = CatalogDrink(
  id: 'macallan-12',
  displayName: '맥캘란 12년 셰리 오크',
  category: DrinkCategory.whisky,
);
const _laphroaig = CatalogDrink(
  id: 'laphroaig-10',
  displayName: '라프로익 10년',
  category: DrinkCategory.whisky,
);

/// Each drink of the lineup judged as the fake's answer says; one that is
/// guessed lands under 추측.
class _Lineup extends FakeTasteFit {
  _Lineup(super.response) : super(lineupDrinks: const [_macallan, _laphroaig]);

  @override
  List<LineupCard> get lineupCards => const <LineupCard>[_card];

  /// While set, every read of the lineup fails.
  bool failing = false;
  int reads = 0;

  @override
  Future<LineupFitView> lineup(String key) {
    reads++;
    if (failing) throw const TasteFitGatewayException(code: 'lineup_failed');
    return super.lineup(key);
  }
}

_Lineup _gateway() => _Lineup(
  fitAnswer(<TasteFitVerdict>[
    fitVerdict(_macallan.id, TasteFitBadge.star),
    fitVerdict(_laphroaig.id, TasteFitBadge.neutral, guessed: true),
  ]),
);

Future<List<TasteFitSelection>> _pump(
  WidgetTester tester,
  TasteFitGateway gateway,
) async {
  final selected = <TasteFitSelection>[];
  await pumpTestScreen(
    tester,
    FitLineupResults(lineup: _card, gateway: gateway, onSelect: selected.add),
  );
  await tester.pumpAndSettle();
  return selected;
}

Finder _row(CatalogDrink drink) =>
    find.byKey(ValueKey<String>('label-find:${drink.id}'));

void main() {
  testWidgets('with a guess among its bottles, shows the title and the 확인 '
      'and 추측 tabs, and no 미확인', (tester) async {
    await _pump(tester, _gateway());

    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey<String>('label-results-title')),
          )
          .data,
      fitLineupTitle(_card),
    );
    expect(fitLineupTitle(_card), '위스키 · 마트 5~10만 원대');
    expect(find.text('확인 1'), findsOneWidget);
    expect(find.text('추측 1'), findsOneWidget);
    expect(find.textContaining(LabelResultsGroup.unjudged.tab), findsNothing);
    expect(_row(_macallan), findsOneWidget);
    expect(_row(_laphroaig), findsNothing);

    await tester.tap(find.text('추측 1'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(labelResultsGuessNote), findsOneWidget);
    expect(_row(_laphroaig), findsOneWidget);
    expect(_row(_macallan), findsNothing);
  });

  testWidgets('with no guess, is one ranked list under its line and no tabs', (
    tester,
  ) async {
    await _pump(
      tester,
      _Lineup(
        fitAnswer(<TasteFitVerdict>[
          fitVerdict(_macallan.id, TasteFitBadge.star),
          fitVerdict(_laphroaig.id, TasteFitBadge.neutral),
        ]),
      ),
    );

    for (final group in LabelResultsGroup.values) {
      expect(find.textContaining('${group.tab} '), findsNothing);
    }
    expect(find.text(labelResultsRankNoteGrouped), findsOneWidget);
    expect(_row(_macallan), findsOneWidget);
    expect(_row(_laphroaig), findsOneWidget);
  });

  testWidgets('with guesses alone, opens on the 추측 tab', (tester) async {
    await _pump(
      tester,
      _Lineup(
        fitAnswer(<TasteFitVerdict>[
          fitVerdict(_macallan.id, TasteFitBadge.neutral, guessed: true),
          fitVerdict(_laphroaig.id, TasteFitBadge.neutral, guessed: true),
        ]),
      ),
    );

    expect(find.text('확인 0'), findsOneWidget);
    expect(find.text('추측 2'), findsOneWidget);
    expect(find.text(labelResultsGuessNote), findsOneWidget);
    // Guesses are placed in the server's order, as the judged are.
    expect(
      find.descendant(of: _row(_macallan), matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _row(_laphroaig), matching: find.text('2')),
      findsOneWidget,
    );
  });

  testWidgets('opened from the side, on the iPhone a swipe from the left '
      'edge leads back', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final gateway = _gateway();
    useTestViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => openFitLineup(
                  context,
                  lineup: _card,
                  gateway: gateway,
                  onSelect: (_) {},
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
    expect(find.byType(FitLineupResults), findsOneWidget);

    await tester.dragFrom(const Offset(5, 400), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.byType(FitLineupResults), findsNothing);
    expect(find.text('open'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a tap on a row selects its drink with its verdict, judged', (
    tester,
  ) async {
    final selected = await _pump(tester, _gateway());

    await tester.tap(_row(_macallan));

    expect(selected, hasLength(1));
    expect(selected.single.drink, _macallan);
    expect(selected.single.verdict?.badge, TasteFitBadge.star);
    expect(selected.single.judged, isTrue);
  });

  testWidgets('a lineup that fails to read says so, and the retry reads it '
      'again', (tester) async {
    final gateway = _gateway()..failing = true;
    await _pump(tester, gateway);

    expect(
      find.byKey(const ValueKey<String>('fit-lineup-failed')),
      findsOneWidget,
    );
    expect(gateway.reads, 1);

    gateway.failing = false;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(gateway.reads, 2);
    expect(
      find.byKey(const ValueKey<String>('fit-lineup-failed')),
      findsNothing,
    );
    expect(_row(_macallan), findsOneWidget);
  });
}
