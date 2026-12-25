import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/label_results_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';
import 'package:soolgyul/src/widgets/app_ring.dart';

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

const _macallanDouble = CatalogDrink(
  id: 'macallan-12-double',
  displayName: '맥캘란 12년 더블 캐스크',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트 위스키',
  abvPercent: 40,
);

Finder _name(String name) => find.byKey(ValueKey<String>('label-name:$name'));

Future<void> _pump(
  WidgetTester tester, {
  List<FitListRowView> rows = const <FitListRowView>[],
  List<FitListRowView> guessRows = const <FitListRowView>[],
  List<FitListRowView> unjudgedRows = const <FitListRowView>[],
  List<FitListNameView> names = const <FitListNameView>[],
  void Function(FitListNameView name, FitListRowView bottle)? onChoose,
  int checking = 0,
  ValueChanged<FitListRowView>? onSelect,
  String? noCardsNote,
  VoidCallback? onStartRecord,
}) => pumpTestScreen(
  tester,
  LabelResultsScreen(
    rows: rows,
    guessRows: guessRows,
    unjudgedRows: unjudgedRows,
    names: names,
    onChoose: onChoose,
    tabbed: true,
    noCardsNote: noCardsNote,
    onStartRecord: onStartRecord,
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
    'the finds stand under 확인 and 추측 with their counts, placed in order; an empty one says so, and there is no third tab',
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
      expect(find.textContaining('미확인'), findsNothing);
      // No title in a tab: one line says what it holds.
      expect(find.text(labelResultsRankTitle), findsNothing);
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
    },
  );

  testWidgets('a tab without a drink says so', (tester) async {
    await _pump(
      tester,
      rows: <FitListRowView>[_judged(_macallan, TasteFitBadge.star)],
    );

    await _open(tester, '추측 0');
    expect(find.text(labelResultsNoGuessedNote), findsOneWidget);
    expect(find.text(labelResultsGuessNote), findsNothing);
  });

  testWidgets('a member without a card sees every drink found in one list, '
      'with no face, place or tab, under the note; 기록하기 stays at the '
      'bottom of the screen', (tester) async {
    var started = 0;
    const note = '첫 기록을 남기시면 나와 잘 맞는 술인지 바로 알려드릴게요.';
    await _pump(
      tester,
      unjudgedRows: <FitListRowView>[_unjudged(_macallan), _unjudged(_sake)],
      noCardsNote: note,
      onStartRecord: () => started += 1,
    );

    expect(find.text(note), findsOneWidget);
    expect(find.textContaining('확인'), findsNothing);
    expect(find.textContaining('추측'), findsNothing);
    expect(find.text(labelResultsNoGroundNote), findsNothing);
    for (final drink in <CatalogDrink>[_macallan, _sake]) {
      expect(_row(drink), findsOneWidget);
      expect(_faceIn(drink), findsNothing);
    }
    expect(
      find.descendant(of: _row(_macallan), matching: find.text('1')),
      findsNothing,
    );
    // The note stands over the drinks; the button under them, at the
    // bottom of the screen and outside what scrolls.
    expect(
      tester.getTopLeft(find.text(note)).dy,
      lessThan(tester.getTopLeft(_row(_macallan)).dy),
    );
    final button = find.byKey(const ValueKey<String>('label-results-record'));
    expect(
      tester.getTopLeft(button).dy,
      greaterThan(tester.getBottomLeft(_row(_sake)).dy),
    );
    expect(
      tester.getBottomLeft(button).dy,
      greaterThan(
        tester.view.physicalSize.height / tester.view.devicePixelRatio - 80,
      ),
    );
    expect(
      find.ancestor(of: button, matching: find.byType(Scrollable)),
      findsNothing,
    );

    await tester.tap(find.text(labelResultsRecordLabel));
    expect(started, 1);
  });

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

      // What could not be checked stands under the guesses, with no place.
      await _open(tester, '추측 2');
      expect(
        tester.getTopLeft(_row(_cabernet)).dy,
        lessThan(tester.getTopLeft(_row(_sake)).dy),
      );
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
      final ring = find.byType(AppRing);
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
        tester.getTopLeft(find.byType(AppRing)).dy,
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

  testWidgets(
    'a name several bottles go by stands among the judged with the one face '
    'its bottles wear, at the place the server gave, and counts in its tab',
    (tester) async {
      await _pump(
        tester,
        rows: <FitListRowView>[
          _judged(_laphroaig, TasteFitBadge.star),
          _judged(_cabernet, TasteFitBadge.caution),
        ],
        names: <FitListNameView>[
          FitListNameView(
            name: '맥켈란 12y',
            bottles: <FitListRowView>[
              _judged(_macallan, TasteFitBadge.neutral),
              _judged(_macallanDouble, TasteFitBadge.neutral),
            ],
            group: FitListGroup.judged,
            above: 1,
          ),
        ],
      );

      expect(find.text('확인 3'), findsOneWidget);
      expect(find.textContaining('미확인'), findsNothing);
      // Among drinks no line asks for a choice.
      expect(find.text(labelResultsOneOfNote), findsNothing);
      expect(find.text(labelResultsOneOfCount(2)), findsOneWidget);
      final tops = <double>[
        tester.getTopLeft(_row(_laphroaig)).dy,
        tester.getTopLeft(_name('맥켈란 12y')).dy,
        tester.getTopLeft(_row(_cabernet)).dy,
      ];
      expect(tops, orderedEquals(<double>[...tops]..sort()));
      expect(
        tester
            .widget<TasteFitRowBadge>(
              find.descendant(
                of: _name('맥켈란 12y'),
                matching: find.byType(TasteFitRowBadge),
              ),
            )
            .badge,
        TasteFitBadge.neutral,
      );
      // Placed second of three.
      expect(
        find.descendant(of: _name('맥켈란 12y'), matching: find.text('2')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a name whose bottles fit differently stands at the bottom of 추측, to be '
    'told the bottle of: its sheet lists the bottles with their faces, and '
    'the one pressed is handed over',
    (tester) async {
      final chosen = <(String, String)>[];
      final name = FitListNameView(
        name: '맥켈란 12y',
        bottles: <FitListRowView>[
          _judged(_macallan, TasteFitBadge.star),
          _judged(_macallanDouble, TasteFitBadge.caution),
        ],
        group: FitListGroup.unjudged,
        above: 0,
      );
      await _pump(
        tester,
        rows: <FitListRowView>[_judged(_laphroaig, TasteFitBadge.star)],
        unjudgedRows: <FitListRowView>[_unjudged(_sake)],
        names: <FitListNameView>[name],
        onChoose: (name, bottle) => chosen.add((name.name, bottle.drink.id)),
      );

      expect(find.text('확인 1'), findsOneWidget);
      expect(find.text('추측 2'), findsOneWidget);
      await _open(tester, '추측 2');
      expect(find.text(labelResultsOneOfNote), findsOneWidget);
      expect(find.text(labelResultsNoGroundNote), findsOneWidget);
      expect(
        tester.getTopLeft(_name('맥켈란 12y')).dy,
        lessThan(tester.getTopLeft(_row(_sake)).dy),
      );
      // No face before the bottle is told.
      expect(
        find.descendant(
          of: _name('맥켈란 12y'),
          matching: find.byType(TasteFitRowBadge),
        ),
        findsNothing,
      );

      await tester.tap(_name('맥켈란 12y'));
      await tester.pumpAndSettle();
      expect(find.text(labelResultsOneOfSheetNote), findsOneWidget);
      expect(find.text(_macallan.displayName), findsOneWidget);
      expect(find.text(_macallanDouble.displayName), findsOneWidget);
      await tester.tap(find.text(_macallanDouble.displayName));
      await tester.pumpAndSettle();
      expect(find.text(labelResultsOneOfSheetNote), findsNothing);
      expect(chosen, <(String, String)>[('맥켈란 12y', _macallanDouble.id)]);
    },
  );

  testWidgets(
    'a drink picked for a name several bottles go by is listed as any '
    'other and says so before its face; that opens the bottles with the '
    'pick marked, and the one pressed is handed over',
    (tester) async {
      final chosen = <(String, String)>[];
      final selected = <String>[];
      final name = FitListNameView(
        name: '맥켈란 12y',
        bottles: <FitListRowView>[
          _judged(_macallan, TasteFitBadge.star),
          _judged(_macallanDouble, TasteFitBadge.caution),
        ],
        group: FitListGroup.judged,
        above: 1,
        picked: _macallan.id,
      );
      await _pump(
        tester,
        rows: <FitListRowView>[
          _judged(_laphroaig, TasteFitBadge.star),
          _judged(_macallan, TasteFitBadge.star),
        ],
        names: <FitListNameView>[name],
        onChoose: (name, bottle) => chosen.add((name.name, bottle.drink.id)),
        onSelect: (row) => selected.add(row.drink.id),
      );

      // The name is no row of its own and counts for nothing.
      expect(find.text('확인 2'), findsOneWidget);
      expect(find.textContaining('미확인'), findsNothing);
      expect(_name('맥켈란 12y'), findsNothing);
      expect(find.text(labelResultsOneOfNote), findsNothing);
      final mark = find.descendant(
        of: _row(_macallan),
        matching: find.text(labelResultsOneOfCount(2)),
      );
      expect(mark, findsOneWidget);
      expect(_faceIn(_macallan), findsOneWidget);
      expect(
        find.descendant(
          of: _row(_laphroaig),
          matching: find.text(labelResultsOneOfCount(2)),
        ),
        findsNothing,
      );

      // The row itself still opens the drink.
      await tester.tap(find.text(_macallan.displayName));
      await tester.pumpAndSettle();
      expect(selected, <String>[_macallan.id]);
      expect(find.text(labelResultsOneOfPickedSheetNote), findsNothing);

      await tester.tap(mark);
      await tester.pumpAndSettle();
      expect(find.text(labelResultsOneOfPickedSheetNote), findsOneWidget);
      expect(find.text('맥켈란 12y'), findsOneWidget);
      await tester.tap(find.text(_macallanDouble.displayName));
      await tester.pumpAndSettle();
      expect(find.text(labelResultsOneOfPickedSheetNote), findsNothing);
      expect(chosen, <(String, String)>[('맥켈란 12y', _macallanDouble.id)]);
      expect(selected, <String>[_macallan.id]);
    },
  );

  testWidgets(
    'a list of names alone opens on 추측 with only the line that asks for '
    'a choice',
    (tester) async {
      await _pump(
        tester,
        names: <FitListNameView>[
          FitListNameView(
            name: '맥켈란 12y',
            bottles: <FitListRowView>[
              _judged(_macallan, TasteFitBadge.star),
              _unjudged(_macallanDouble),
            ],
            group: FitListGroup.unjudged,
            above: 0,
          ),
        ],
      );
      expect(find.text('추측 1'), findsOneWidget);
      expect(_name('맥켈란 12y'), findsOneWidget);
      expect(find.text(labelResultsOneOfNote), findsOneWidget);
      expect(find.text(labelResultsNoGroundNote), findsNothing);
      expect(find.text(labelResultsNoneTitle), findsNothing);
    },
  );
}
