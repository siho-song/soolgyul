import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_card/data/visitor_ranking.dart';
import 'package:soolgyul/src/features/taste_card/presentation/found_drinks_screen.dart';
import 'package:soolgyul/src/features/taste_card/presentation/web_found_drinks_screen.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_detail_screen.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/widgets/app_filter_chip.dart';
import 'package:soolgyul/src/widgets/gyeol_looking.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart' show fitVerdict, FakeCatalog;

// What a visitor's one record found: on the web and in the app.

/// A server that offers three bands, opens on 3~5만원 and ranks five bottles
/// for whichever is asked, and keeps what it was asked.
class _Server {
  bool failing = false;
  bool silent = false;
  bool empty = false;
  List<TasteFitBadge> badges = const <TasteFitBadge>[TasteFitBadge.star];
  final asked = <(DrinkType?, String?)>[];

  static const bands = <PriceBand>[
    PriceBand(key: 'lt3', label: '3만원 미만'),
    PriceBand(key: '3to5', label: '3~5만원'),
    PriceBand(key: 'any', label: '상관없어요'),
  ];

  Future<VisitorRankingView> ask({DrinkType? kind, String? band}) async {
    asked.add((kind, band));
    if (silent) return Completer<VisitorRankingView>().future;
    if (failing) throw StateError('offline');
    return VisitorRankingView(
      bands: bands,
      openingBand: '3to5',
      band: band,
      rows: <FitListRowView>[
        if (band != null && !empty)
          for (var i = 1; i <= 5; i++)
            FitListRowView(
              drink: CatalogDrink(
                id: '${kind?.key ?? 'own'}-$band-$i',
                displayName: '$i번 술',
                category: DrinkCategory.redWine,
              ),
              verdict: fitVerdict('$i', badges[(i - 1) % badges.length]),
            ),
      ],
    );
  }
}

VisitorRanking _ranking(_Server server, [DrinkType own = DrinkType.whisky]) {
  final ranking = VisitorRanking(server.ask, ownKind: own);
  addTearDown(ranking.dispose);
  return ranking;
}

bool _chosen(WidgetTester tester, String band) => tester
    .widget<AppFilterChip>(find.byKey(ValueKey<String>('price-band:$band')))
    .selected;

Finder _kind(DrinkType kind) =>
    find.byKey(ValueKey<String>('found-kind:${kind.key}'));

void main() {
  group('in the app', () {
    testWidgets('three bottles of the record\'s own 주종 in the band the server '
        'opens on, and the card that has come under them', (tester) async {
      final server = _Server();
      var opened = 0;
      await pumpTestScreen(
        tester,
        FoundDrinksScreen(
          ranking: _ranking(server),
          onOpenCard: () => opened++,
        ),
        viewport: const Size(390, 844),
      );
      await tester.pumpAndSettle();
      expect(server.asked, [(null, null), (null, '3to5')]);
      expect(_chosen(tester, '3to5'), isTrue);
      expect(find.text('가격대별 인기 술을 내 입맛 순서로 골랐어요'), findsOneWidget);
      expect(find.text('3번 술'), findsOneWidget);
      expect(find.text('4번 술'), findsNothing);
      expect(find.text('딱 맞는'), findsNWidgets(3));
      expect(
        tester.getTopLeft(_kind(DrinkType.whisky)).dx,
        lessThan(tester.getTopLeft(_kind(DrinkType.wine)).dx),
      );

      await tester.tap(find.text('술결 카드도 도착했어요'));
      await tester.tap(find.text('내 술결 카드 열어 보기'));
      expect(opened, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('another 주종 is only guessed at, and says so; a verdict that '
        'is not for it is told as it is', (tester) async {
      final server = _Server()
        ..badges = const <TasteFitBadge>[
          TasteFitBadge.star,
          TasteFitBadge.neutral,
          TasteFitBadge.caution,
        ];
      await pumpTestScreen(
        tester,
        FoundDrinksScreen(ranking: _ranking(server), onOpenCard: () {}),
      );
      await tester.pumpAndSettle();
      await tester.tap(_kind(DrinkType.wine));
      await tester.pumpAndSettle();
      expect(server.asked.skip(2), [
        (DrinkType.wine, null),
        (DrinkType.wine, '3to5'),
      ]);
      expect(find.text('와인을 한 병 기록하면 더 정확해져요'), findsOneWidget);
      expect(find.text('맞을 것 같은'), findsNWidgets(2));
      expect(find.text('아쉬운'), findsOneWidget);
      expect(FoundDrinksScreen.object(DrinkType.sake), '사케를');

      // Back on the first, nothing is asked again.
      await tester.tap(_kind(DrinkType.whisky));
      await tester.pumpAndSettle();
      expect(server.asked, hasLength(4));
      expect(find.text('무난한'), findsOneWidget);
    });

    testWidgets('결이 looks until the first ranking comes, and no longer than '
        'a moment', (tester) async {
      final server = _Server()..silent = true;
      await pumpTestScreen(
        tester,
        FoundDrinksScreen(ranking: _ranking(server), onOpenCard: () {}),
      );
      expect(find.byType(GyeolLooking), findsOneWidget);
      expect(find.text('입맛을 정리하고 있어요'), findsOneWidget);
      await tester.pump(VisitorRanking.longestWait);
      await tester.pump();
      expect(find.byType(GyeolLooking), findsNothing);
      expect(find.text('내 술결 카드 열어 보기'), findsOneWidget);
    });

    testWidgets('a ranking that cannot be had says so and is asked again; the '
        'card opens all the same', (tester) async {
      final server = _Server()..failing = true;
      await pumpTestScreen(
        tester,
        FoundDrinksScreen(ranking: _ranking(server), onOpenCard: () {}),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('visitor-ranking-failed')),
        findsOneWidget,
      );
      expect(find.text('내 술결 카드 열어 보기'), findsOneWidget);
      server.failing = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.text('1번 술'), findsOneWidget);
    });

    testWidgets('a band with no bottle says to pick another', (tester) async {
      await pumpTestScreen(
        tester,
        FoundDrinksScreen(
          ranking: _ranking(_Server()..empty = true),
          onOpenCard: () {},
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('이 가격대에서는 아직 골라 드릴 술이 없어요.\n다른 가격대를 골라 보세요.'),
        findsOneWidget,
      );
    });

    testWidgets('nothing overflows with large text on a small phone', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpTestScreen(
        tester,
        FoundDrinksScreen(ranking: _ranking(_Server()), onOpenCard: () {}),
        viewport: const Size(320, 640),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('on the web', () {
    for (final withSearch in [false, true]) {
      testWidgets('ranking search group $withSearch, replay and second tap', (
        tester,
      ) async {
        const drink = CatalogDrink(
          id: 'whisky',
          displayName: '맥캘란 12년',
          category: DrinkCategory.whisky,
        );
        final catalog = FakeCatalog([
          drink,
          const CatalogDrink(
            id: 'wine',
            displayName: '와인 예시',
            category: DrinkCategory.redWine,
          ),
        ]);
        final events = <String>[];
        var opened = 0;
        FitListRowView? stored;
        Future<void> show() async {
          await pumpTestScreen(
            tester,
            WebFoundDrinksScreen(
              key: UniqueKey(),
              ranking: _ranking(_Server()),
              drinkName: '발베니 12년',
              buildDetail: TasteFitDetailScreen.visitor,
              catalog: catalog,
              search: (action, {drinkId}) async {
                events.add(action);
                if (action == 'judge') {
                  expect(drinkId, drink.id);
                  stored = FitListRowView(
                    drink: drink,
                    verdict: fitVerdict(
                      drink.id,
                      TasteFitBadge.star,
                      headline: '내 입맛에 딱 맞아요',
                    ),
                  );
                }
                return (withSearch: withSearch, result: stored);
              },
              onOpenApp: () => opened++,
            ),
            viewport: const Size(375, 667),
          );
          await tester.pumpAndSettle();
        }

        await show();
        expect(events, ['expose']);
        final entry = find.text('위스키 이름이나 브랜드 검색');
        expect(entry, withSearch ? findsOneWidget : findsNothing);
        if (!withSearch) return;
        await tester.tap(entry);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '맥캘란');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        expect(catalog.kinds, [DrinkType.whisky]);
        expect(find.text('와인 예시'), findsNothing);
        await tester.tap(find.text('맥캘란 12년').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('내 입맛에 맞는지 확인하기'));
        await tester.pumpAndSettle();
        expect(find.text('내 입맛에 딱 맞아요'), findsOneWidget);
        expect(events, ['expose', 'open', 'judge']);
        await tester.tap(find.byTooltip('이전 화면으로 이동'));
        await tester.pumpAndSettle();
        final again = find.text('다른 위스키 검색하기');
        await tester.tap(again);
        await tester.pumpAndSettle();
        expect(find.text('다른 술도 궁금하신가요?'), findsOneWidget);
        await tester.tap(find.text('조금 더 볼게요'));
        await tester.pumpAndSettle();
        final replay = find.text('방금 확인한 술 다시 보기');
        await tester.ensureVisible(replay);
        await tester.pumpAndSettle();
        await tester.tap(replay);
        await tester.pumpAndSettle();
        expect(find.text('맥캘란 12년'), findsOneWidget);
        await show();
        await tester.tap(again);
        await tester.pumpAndSettle();
        await tester.tap(find.text('앱에서 확인하기'));
        await tester.pumpAndSettle();
        expect(events, [
          'expose',
          'open',
          'judge',
          'repeat',
          'expose',
          'repeat',
          'repeat_click',
        ]);
        expect(opened, 1);
      });
    }

    testWidgets(
      'three bottles by the recorded one, a band picked, and the sheet '
      'that says what the app keeps',
      (tester) async {
        final server = _Server();
        var opened = 0;
        var sheets = 0;
        await pumpTestScreen(
          tester,
          WebFoundDrinksScreen(
            ranking: _ranking(server),
            drinkName: '발베니 12년',
            onOpenApp: () => opened++,
            onSheetOpened: () => sheets++,
          ),
          viewport: const Size(390, 844),
        );
        await tester.pumpAndSettle();
        expect(find.text('내 입맛에 맞는 위스키 TOP 3'), findsOneWidget);
        expect(
          find.text('발베니 12년을 기준으로 인기 위스키를\n내 입맛에 맞는 순서로 골랐어요.'),
          findsOneWidget,
        );
        expect(find.text('3번 술'), findsOneWidget);
        expect(find.text('4번 술'), findsNothing);
        expect(_kind(DrinkType.wine), findsNothing);

        await tester.tap(find.byKey(const ValueKey<String>('price-band:lt3')));
        await tester.pumpAndSettle();
        expect(server.asked.last, (null, 'lt3'));

        await tester.tap(find.text('앱에서 계속 찾아보기'));
        await tester.pumpAndSettle();
        expect(sheets, 1);
        expect(find.text('마신 술을 기록할수록 더 정확하게'), findsOneWidget);
        await tester.tap(find.text('술결 앱에서 계속하기'));
        expect(opened, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('back from the store the sheet comes up by itself: the '
        'installed app first, the store under it', (tester) async {
      final pressed = <String>[];
      await pumpTestScreen(
        tester,
        WebFoundDrinksScreen(
          ranking: _ranking(_Server()),
          drinkName: '발베니 12년',
          onOpenApp: () => pressed.add('store'),
          onReopenApp: () => pressed.add('app'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('방금 본 결과를 앱에서 그대로 이어볼 수 있어요'), findsOneWidget);
      expect(find.text('마신 술을 기록할수록 더 정확하게'), findsNothing);
      await tester.tap(find.text('설치한 앱에서 이어 보기'));
      await tester.tap(find.text('앱이 아직 없어요'));
      expect(pressed, ['app', 'store']);
    });
  });
}
