import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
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
const _traditional = LineupCard(
  key: 'market-traditional',
  kind: DrinkType.koreanTraditional,
  note: '가격대별 인기 술',
  count: 60,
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
        'only its 주종 and no repeated note or bottle count', (tester) async {
      await _pumpLineups(tester, <LineupCard>[_whisky, _sake, _wine]);

      expect(find.text('고르기 어려울 땐 인기 술부터'), findsOneWidget);
      expect(find.text('가격대별 인기 술 중에서 내 입맛에 맞는 술 찾기'), findsOneWidget);
      expect(find.text(HomeLineups.title), findsOneWidget);
      expect(find.text(HomeLineups.note), findsOneWidget);
      for (final card in <LineupCard>[_whisky, _sake, _wine]) {
        expect(
          find.descendant(
            of: _card(card),
            matching: find.text(card.kind.label),
          ),
          findsOneWidget,
        );
        // The card shows its 주종 alone: no note line under it.
        expect(
          find.descendant(of: _card(card), matching: find.text(card.note)),
          findsNothing,
        );
        expect(
          find.descendant(
            of: _card(card),
            matching: find.text('${card.count}병'),
          ),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey<String>('home-lineup-icon-${card.key}')),
          findsOneWidget,
        );
      }
      // Every card stands the same height, so the 2×2 rows line up.
      expect(tester.getSize(_card(_whisky)).height, 124);
      expect(
        tester.getSize(_card(_sake)).height,
        tester.getSize(_card(_whisky)).height,
      );
      expect(
        tester.getSize(_card(_wine)).height,
        tester.getSize(_card(_whisky)).height,
      );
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

    testWidgets('each 주종 card takes its pastel and its official icon', (
      tester,
    ) async {
      await _pumpLineups(tester, <LineupCard>[
        _whisky,
        _sake,
        _wine,
        _traditional,
      ]);
      Color tintOf(LineupCard card) => tester
          .widget<Material>(
            find
                .descendant(of: _card(card), matching: find.byType(Material))
                .first,
          )
          .color!;
      String iconOf(LineupCard card) =>
          (tester
                      .widget<Image>(
                        find.byKey(
                          ValueKey<String>('home-lineup-icon-${card.key}'),
                        ),
                      )
                      .image
                  as AssetImage)
              .assetName;

      expect(tintOf(_whisky), AppColors.lineupWhisky);
      expect(tintOf(_sake), AppColors.lineupSake);
      expect(tintOf(_wine), AppColors.lineupWine);
      expect(tintOf(_traditional), AppColors.lineupTraditional);
      // A note that repeats across the cards is not drawn inside them.
      expect(find.text('가격대별 인기 술'), findsNothing);
      for (final card in <LineupCard>[_whisky, _sake, _wine, _traditional]) {
        expect(
          find.descendant(of: _card(card), matching: find.byType(Text)),
          findsOneWidget,
        );
      }
      expect(iconOf(_whisky), 'assets/icons/drinks/whisky.webp');
      expect(iconOf(_sake), 'assets/icons/drinks/sake.webp');
      expect(iconOf(_wine), 'assets/icons/drinks/wine.webp');
      expect(iconOf(_traditional), 'assets/icons/drinks/traditional.webp');
      expect(tester.takeException(), isNull);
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
