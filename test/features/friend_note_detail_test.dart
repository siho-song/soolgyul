import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/friends_tab.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

Future<void> _pumpTab(WidgetTester tester, FakeFriends gateway) async {
  await pumpTestScreen(
    tester,
    SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: FriendsTab(gateway: gateway, onInvite: () {}),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openDetail(WidgetTester tester) async {
  await tester.tap(find.text('라프로익 1년'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a tap on a card opens its page with the bottle, the line and '
      'the wish to drink it again', (tester) async {
    await _pumpTab(
      tester,
      FakeFriends()..notes = <FriendNote>[testFriendNote(1)],
    );
    await _openDetail(tester);
    expect(_key('note-detail-note-1'), findsOneWidget);
    expect(find.text('라프로익 1년'), findsOneWidget);
    expect(find.text('“연기가 부드러웠어요”'), findsOneWidget);
    expect(find.text('또 마시고 싶대요'), findsOneWidget);
    expect(find.text(FriendsWords.noteFitLead), findsOneWidget);
    expect(find.text('딱 맞음'), findsOneWidget);
    expect(find.text('도윤'), findsOneWidget);
    // Back to the feed.
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(_key('note-detail-note-1'), findsNothing);
    expect(_key('note-note-1'), findsOneWidget);
  });

  testWidgets('나도 궁금해요 on the page calls the gateway and the card '
      'follows', (tester) async {
    final gateway = FakeFriends()..notes = <FriendNote>[testFriendNote(1)];
    await _pumpTab(tester, gateway);
    await _openDetail(tester);
    await tester.tap(_key('note-detail-curious'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'curious:note-1');
    expect(find.text('나도 궁금해요 1'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(find.text('나도 궁금해요 1'), findsOneWidget);
  });
}
