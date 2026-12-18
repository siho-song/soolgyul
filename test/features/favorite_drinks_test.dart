import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/flows/app_gateways.dart';
import 'package:soolgyul/src/app/flows/flow_host.dart';
import 'package:soolgyul/src/app/flows/share_coordinator.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/data/share_gateway.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/fake_share.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

class _Host implements FlowHost {
  _Host(this.context);

  @override
  final BuildContext context;

  @override
  bool get mounted => true;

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
  late FakeShare share;
  late FakeShareCardSender sender;
  late ShareCoordinator coordinator;
  late List<FavoriteDrink> opened;
  late int toRecords;

  Future<void> pumpFavorites(WidgetTester tester) async {
    share = FakeShare();
    sender = FakeShareCardSender();
    opened = <FavoriteDrink>[];
    toRecords = 0;
    await pumpTestScreen(
      tester,
      Builder(
        builder: (context) {
          coordinator = ShareCoordinator(
            _Host(context),
            AppGateways(
              sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
              share: share,
              shareCardSender: sender,
            ),
            overPages: () => context,
            openRecord: (favorite) async => opened.add(favorite),
            openRecords: () => toRecords++,
          );
          return TextButton(
            onPressed: () => unawaited(coordinator.openFavorites()),
            child: const Text('열기'),
          );
        },
      ),
    );
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  group('내 노트함 screen', () {
    testWidgets('lists the drinks with the stars, the date and a share button, '
        'with no add button and no ⋯', (tester) async {
      await pumpFavorites(tester);
      share.favs = <FavoriteDrink>[
        testFavorite(1, name: '라프로익 10년', rating: 4.5, memo: '연기가 좋았어요'),
        testFavorite(2, name: '글렌피딕', rating: null),
      ];
      await open(tester);
      expect(find.text(ShareWords.favoritesTitle), findsOneWidget);
      expect(find.text('라프로익 10년'), findsOneWidget);
      expect(find.text('4.5'), findsOneWidget);
      expect(find.text('연기가 좋았어요'), findsNothing);
      expect(find.text('2026.11.01'), findsWidgets);
      expect(find.text('글렌피딕'), findsOneWidget);
      expect(_key('favorite-share-drink-1'), findsOneWidget);
      expect(_key('favorite-more-drink-1'), findsNothing);
      expect(_key('favorites-add'), findsNothing);
      expect(find.byTooltip('추가'), findsNothing);
      expect(find.byTooltip('더 보기'), findsNothing);
    });

    testWidgets('a row\'s share button opens the share sheet of its record', (
      tester,
    ) async {
      await pumpFavorites(tester);
      share.favs = <FavoriteDrink>[testFavorite(1)];
      share.cards['rec-1'] = testShareCard('rec-1', rating: 2);
      await open(tester);
      await tester.tap(_key('favorite-share-drink-1'));
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.composerTitle), findsOneWidget);
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(sender.sent.single.card.recordId, 'rec-1');
      expect(opened, isEmpty);
    });

    testWidgets('a row opens the record\'s own screen', (tester) async {
      await pumpFavorites(tester);
      share.favs = <FavoriteDrink>[testFavorite(1), testFavorite(2)];
      await open(tester);
      await tester.tap(find.text('술 2'));
      await tester.pumpAndSettle();
      expect(opened.single.recordId, 'rec-2');
    });

    testWidgets('a record taken out on its own screen is gone from the list '
        'when the member comes back', (tester) async {
      await pumpFavorites(tester);
      share.favs = <FavoriteDrink>[testFavorite(1), testFavorite(2)];
      await open(tester);
      expect(_key('favorite-drink-1'), findsOneWidget);
      final context = tester.element(find.text(ShareWords.favoritesTitle));
      await coordinator.setFavorite(context, 'rec-1', favorite: false);
      await tester.pumpAndSettle();
      expect(share.done, contains('favorite:rec-1:false'));
      expect(_key('favorite-drink-1'), findsNothing);
      expect(_key('favorite-drink-2'), findsOneWidget);
    });

    testWidgets('empty, it says so; 내 기록 보러가기 closes it for the 기록 tab', (
      tester,
    ) async {
      await pumpFavorites(tester);
      await open(tester);
      expect(find.text('아직 노트함에 저장한 노트가 없어요'), findsOneWidget);
      expect(_key('favorites-add'), findsNothing);
      expect(_key('favorites-pick'), findsNothing);
      await tester.tap(_key('favorites-to-records'));
      await tester.pumpAndSettle();
      expect(toRecords, 1);
      expect(find.text('아직 노트함에 저장한 노트가 없어요'), findsNothing);
      expect(find.text('열기'), findsOneWidget);
    });
  });

  group('the card\'s ⋯ favourite', () {
    testWidgets('isFavorite reads the list; setFavorite with a known record '
        'tells with 카드 공유 unless it was offered', (tester) async {
      await pumpFavorites(tester);
      share.favs = <FavoriteDrink>[testFavorite(1)];
      expect(await coordinator.isFavorite('rec-1'), isTrue);
      expect(await coordinator.isFavorite('rec-9'), isFalse);
      final context = tester.element(find.text('열기'));
      await coordinator.setFavorite(context, 'rec-5', favorite: true);
      await tester.pump();
      expect(find.text(ShareWords.favoriteMade), findsOneWidget);
      expect(find.text(ShareWords.shareCard), findsOneWidget);
      coordinator.offered.add('rec-6');
      await coordinator.setFavorite(context, 'rec-6', favorite: true);
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.favoriteMade), findsOneWidget);
      expect(find.text(ShareWords.shareCard), findsNothing);
    });
  });
}
