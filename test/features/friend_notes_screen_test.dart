import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/presentation/friend_notes_screen.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

Future<void> _scrollTo(WidgetTester tester, double fromEnd) async {
  final position = tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position;
  position.jumpTo(position.maxScrollExtent - fromEnd);
  await tester.pump();
  await tester.pump();
}

void main() {
  FakeFriends gateway() => FakeFriends()
    ..pageSize = 10
    ..notes = <FriendNote>[for (var n = 14; n >= 1; n--) testFriendNote(n)];

  Future<void> pump(WidgetTester tester, FakeFriends fake) async {
    await pumpTestScreen(
      tester,
      FriendNotesScreen(
        gateway: fake,
        friend: const Friend(id: 'f1', name: '도윤'),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a friend\'s notes load the next page by themselves near the '
      'end, not before', (tester) async {
    final fake = gateway();
    await pump(tester, fake);
    expect(_key('friends-notes-more'), findsNothing);
    await _scrollTo(tester, 3000);
    expect(fake.done.length, 1);
    await _scrollTo(tester, 200);
    await _scrollTo(tester, 100);
    await tester.pumpAndSettle();
    expect(fake.done.length, 2);
    expect(_key('note-note-1'), findsOneWidget);
  });

  testWidgets('a page that fails shows a retry row, and reads again on it', (
    tester,
  ) async {
    final fake = gateway()..morePageFailure = const FriendsGatewayException();
    await pump(tester, fake);
    await _scrollTo(tester, 200);
    await tester.pumpAndSettle();
    await _scrollTo(tester, 10);
    await tester.pumpAndSettle();
    expect(fake.done.length, 1);
    expect(_key('feed-more-failed'), findsOneWidget);
    fake.morePageFailure = null;
    await tester.ensureVisible(_key('feed-more-retry'));
    await tester.tap(_key('feed-more-retry'));
    await tester.pumpAndSettle();
    expect(fake.done.length, 2);
    expect(_key('note-note-1'), findsOneWidget);
  });
}
