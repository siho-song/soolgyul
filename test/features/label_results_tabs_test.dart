import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_results_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';

const _macallan = CatalogDrink(
  id: 'macallan-12',
  displayName: '맥캘란 12년 셰리 오크',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트 위스키',
  abvPercent: 40,
);

const _laphroaig = CatalogDrink(
  id: 'laphroaig-10',
  displayName: '라프로익 10년',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트 위스키',
  abvPercent: 40,
);

const _cabernet = CatalogDrink(
  id: 'cabernet-1865',
  displayName: '1865 셀렉티드 빈야드 까베르네 소비뇽',
  category: DrinkCategory.redWine,
  styleLabel: '레드 와인',
  abvPercent: 14,
);

const _sake = CatalogDrink(
  id: 'senkin-modern',
  displayName: '센킨 모던 제로시키',
  category: DrinkCategory.sake,
  styleLabel: '준마이',
  abvPercent: 13,
);

FitListRowView _judged(CatalogDrink drink, TasteFitBadge badge) =>
    FitListRowView(drink: drink, verdict: fitVerdict(drink.id, badge));

FitListRowView _guessed(CatalogDrink drink, TasteFitBadge badge) =>
    FitListRowView(
      drink: drink,
      verdict: fitVerdict(drink.id, badge, guessed: true),
    );

FitListRowView _unjudged(CatalogDrink drink) => FitListRowView(
  drink: drink,
  verdict: fitVerdict(drink.id, TasteFitBadge.noInfo),
);

Finder _row(CatalogDrink drink) =>
    find.byKey(ValueKey<String>('label-find:${drink.id}'));

Finder _faceIn(CatalogDrink drink) =>
    find.descendant(of: _row(drink), matching: find.byType(TasteFitRowBadge));

Future<void> _pump(
  WidgetTester tester, {
  List<FitListRowView> rows = const <FitListRowView>[],
  List<FitListRowView> guessRows = const <FitListRowView>[],
  List<FitListRowView> unjudgedRows = const <FitListRowView>[],
  int checking = 0,
  ValueChanged<FitListRowView>? onSelect,
}) => pumpTestScreen(
  tester,
  LabelResultsScreen(
    rows: rows,
    guessRows: guessRows,
    unjudgedRows: unjudgedRows,
    tabbed: true,
    leftOut: false,
    checking: checking,
    onClose: () {},
    onSelect: onSelect ?? (_) {},
    onMore: () {},
    onSearch: () {},
  ),
);

Future<void> _open(WidgetTester tester, String tab) async {
  await tester.tap(find.text(tab));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets(
    'the finds stand under 확인 · 추측 · 미확인 with their counts; the judged and the guessed are placed in order, and an empty tab says so',
    (tester) async {
      await _pump(
        tester,
        rows: <FitListRowView>[
          _judged(_macallan, TasteFitBadge.star),
          _judged(_laphroaig, TasteFitBadge.neutral),
        ],
        guessRows: <FitListRowView>[
          _guessed(_cabernet, TasteFitBadge.star),
          _guessed(_sake, TasteFitBadge.neutral),
        ],
      );

      expect(find.text('확인 2'), findsOneWidget);
      expect(find.text('추측 2'), findsOneWidget);
      expect(find.text('미확인 0'), findsOneWidget);
      // No title in a tab: one line says what it holds.
      expect(find.text(labelResultsRankTitle), findsNothing);
      expect(find.text(labelResultsRankNoteGrouped), findsOneWidget);
      expect(_row(_macallan), findsOneWidget);
      expect(_row(_laphroaig), findsOneWidget);
      expect(_row(_cabernet), findsNothing);
      expect(
        find.descendant(of: _row(_macallan), matching: find.text('1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _row(_laphroaig), matching: find.text('2')),
        findsOneWidget,
      );

      // A guess wears the face it leans to, and its place among the guesses.
      await _open(tester, '추측 2');
      expect(find.text(labelResultsGuessNote), findsOneWidget);
      expect(_row(_macallan), findsNothing);
      expect(_faceIn(_cabernet), findsOneWidget);
      expect(
        find.descendant(of: _row(_cabernet), matching: find.text('1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _row(_sake), matching: find.text('2')),
        findsOneWidget,
      );

      await _open(tester, '미확인 0');
      expect(find.text(labelResultsNoUnjudgedNote), findsOneWidget);
      expect(find.text(labelResultsNoGroundNote), findsNothing);
    },
  );

  testWidgets(
    'the page opens on the first tab that has a drink; a drink that could not be checked has no face',
    (tester) async {
      FitListRowView? opened;
      await _pump(
        tester,
        guessRows: <FitListRowView>[_guessed(_cabernet, TasteFitBadge.neutral)],
        unjudgedRows: <FitListRowView>[_unjudged(_sake)],
        onSelect: (row) => opened = row,
      );

      expect(find.text('확인 0'), findsOneWidget);
      expect(find.text(labelResultsGuessNote), findsOneWidget);
      expect(_row(_cabernet), findsOneWidget);

      await _open(tester, '확인 0');
      expect(find.text(labelResultsNoJudgedNote), findsOneWidget);

      await _open(tester, '미확인 1');
      expect(find.text(labelResultsNoGroundNote), findsOneWidget);
      expect(_row(_sake), findsOneWidget);
      expect(_faceIn(_sake), findsNothing);

      await tester.tap(_row(_sake));
      expect(opened?.drink, _sake);
    },
  );

  testWidgets(
    'while photos are still read, the ring and the count stand under the rows in the middle, in an empty tab too',
    (tester) async {
      await _pump(
        tester,
        rows: <FitListRowView>[_judged(_macallan, TasteFitBadge.star)],
        checking: 2,
      );

      final note = find.text(labelResultsCheckingNote(2));
      final ring = find.byType(CircularProgressIndicator);
      expect(note, findsOneWidget);
      expect(ring, findsOneWidget);
      // Under the row, the ring on a line of its own over the words.
      expect(
        tester.getTopLeft(ring).dy,
        greaterThan(tester.getBottomLeft(_row(_macallan)).dy),
      );
      expect(
        tester.getTopLeft(note).dy,
        greaterThan(tester.getBottomLeft(ring).dy),
      );
      final middle = tester.getSize(find.byType(LabelResultsScreen)).width / 2;
      expect(tester.getCenter(ring).dx, moreOrLessEquals(middle, epsilon: 1));
      expect(tester.getCenter(note).dx, moreOrLessEquals(middle, epsilon: 1));

      await _open(tester, '추측 0');
      expect(find.text(labelResultsNoGuessedNote), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(CircularProgressIndicator)).dy,
        greaterThan(
          tester.getBottomLeft(find.text(labelResultsNoGuessedNote)).dy,
        ),
      );
      expect(find.text(labelResultsCheckingNote(2)), findsOneWidget);
    },
  );

  testWidgets(
    'with no drink at all there are no tabs: the page says what happened, as it does today',
    (tester) async {
      await _pump(tester);
      expect(find.text('확인 0'), findsNothing);
      expect(find.text(labelResultsNoneTitle), findsOneWidget);

      await _pump(tester, checking: 1);
      expect(find.text('확인 0'), findsNothing);
      expect(find.text(labelResultsCheckingTitle), findsOneWidget);
      expect(find.text(labelResultsCheckingWait), findsOneWidget);
    },
  );
}
