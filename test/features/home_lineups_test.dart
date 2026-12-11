import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/home/presentation/home_screens.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';

const _whisky = LineupCard(
  key: 'mart-whisky',
  kind: DrinkType.whisky,
  note: '마트 5~10만 원대',
  count: 12,
  photos: <String>[],
);
const _sake = LineupCard(
  key: 'easy-sake',
  kind: DrinkType.sake,
  note: '처음 마시는 사케',
  count: 7,
  photos: <String>[],
);
const _wine = LineupCard(
  key: 'daily-wine',
  kind: DrinkType.wine,
  note: '데일리 와인',
  count: 20,
  photos: <String>[],
);

Finder _card(LineupCard card) =>
    find.byKey(ValueKey<String>('home-lineup-${card.key}'));

/// A gateway whose lineups come when the test says so, or fail.
class _Lineups extends FakeTasteFit {
  _Lineups() : super(fitAnswer(const []));

  final answer = Completer<List<LineupCard>>();

  @override
  Future<List<LineupCard>> lineups() => answer.future;
}

Future<List<LineupCard>> _pumpLineups(
  WidgetTester tester,
  List<LineupCard> lineups,
) async {
  final opened = <LineupCard>[];
  await pumpTestScreen(
    tester,
    SingleChildScrollView(
      child: HomeLineups(lineups: lineups, onOpen: opened.add),
    ),
  );
  return opened;
}

void main() {
  group('HomeLineups', () {
    testWidgets('draws a card for each lineup in order, two to a row, with '
        'its 주종, count and note', (tester) async {
      await _pumpLineups(tester, <LineupCard>[_whisky, _sake, _wine]);

      expect(find.text(HomeLineups.title), findsOneWidget);
      expect(find.text(HomeLineups.note), findsOneWidget);
      for (final (card, count) in <(LineupCard, String)>[
        (_whisky, '12병'),
        (_sake, '7병'),
        (_wine, '20병'),
      ]) {
        expect(
          find.descendant(
            of: _card(card),
            matching: find.text(card.kind.label),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: _card(card), matching: find.text(count)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: _card(card), matching: find.text(card.note)),
          findsOneWidget,
        );
      }
      expect(
        tester.getCenter(_card(_whisky)).dy,
        tester.getCenter(_card(_sake)).dy,
      );
      expect(
        tester.getCenter(_card(_whisky)).dx,
        lessThan(tester.getCenter(_card(_sake)).dx),
      );
      expect(
        tester.getCenter(_card(_wine)).dy,
        greaterThan(tester.getCenter(_card(_whisky)).dy),
      );
    });

    testWidgets('a tap on a card opens that lineup', (tester) async {
      final opened = await _pumpLineups(tester, <LineupCard>[_whisky, _sake]);

      await tester.tap(_card(_sake));
      await tester.tap(_card(_whisky));

      expect(opened, <LineupCard>[_sake, _whisky]);
    });

    testWidgets('no lineup draws nothing at all', (tester) async {
      await _pumpLineups(tester, const <LineupCard>[]);

      expect(find.text(HomeLineups.title), findsNothing);
      expect(find.text(HomeLineups.note), findsNothing);
    });
  });

  group('HomeLineupsSection', () {
    Future<List<LineupCard>> pumpSection(
      WidgetTester tester,
      TasteFitGateway gateway,
    ) async {
      final opened = <LineupCard>[];
      await pumpTestScreen(
        tester,
        SingleChildScrollView(
          child: HomeLineupsSection(gateway: gateway, onOpen: opened.add),
        ),
      );
      return opened;
    }

    testWidgets('draws nothing until the lineups are read, then the cards '
        'in the gateway\'s order, and a card opens its lineup', (tester) async {
      final gateway = _Lineups();
      final opened = await pumpSection(tester, gateway);
      expect(find.text(HomeLineups.title), findsNothing);

      gateway.answer.complete(<LineupCard>[_sake, _whisky]);
      await tester.pumpAndSettle();

      expect(find.text(HomeLineups.title), findsOneWidget);
      expect(
        tester.getCenter(_card(_sake)).dx,
        lessThan(tester.getCenter(_card(_whisky)).dx),
      );
      await tester.tap(_card(_whisky));
      expect(opened, <LineupCard>[_whisky]);
    });

    testWidgets('an empty answer draws nothing', (tester) async {
      await pumpSection(tester, FakeTasteFit(fitAnswer(const [])));
      await tester.pumpAndSettle();

      expect(find.text(HomeLineups.title), findsNothing);
    });

    testWidgets('a gateway that fails draws nothing and breaks nothing', (
      tester,
    ) async {
      final gateway = _Lineups();
      await pumpSection(tester, gateway);

      gateway.answer.completeError(const TasteFitGatewayException(code: 'x'));
      await tester.pumpAndSettle();

      expect(find.text(HomeLineups.title), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
