import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/friends_manage_screen.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

void main() {
  Future<FakeFriends> pumpManage(WidgetTester tester) async {
    final gateway = FakeFriends();
    await pumpTestScreen(
      tester,
      FriendsManageScreen(gateway: gateway, onAddFriend: () {}),
    );
    await tester.pumpAndSettle();
    return gateway;
  }

  testWidgets('a friend is a name and a ⋯, with no line about the invitation '
      'and no switch for new records', (tester) async {
    await pumpManage(tester);
    expect(find.text('도윤'), findsOneWidget);
    expect(_key('friend-more-f1'), findsOneWidget);
    expect(find.text('초대로 친구가 됐어요'), findsNothing);
    expect(find.text('새 기록을 친구에게 보여 주기'), findsNothing);
    expect(find.byType(Switch), findsNothing);
    expect(find.textContaining('친구 1'), findsOneWidget);
  });

  testWidgets('the ⋯ drops a menu with 친구 끊기 only and no title', (
    tester,
  ) async {
    await pumpManage(tester);
    final more = tester.getRect(_key('friend-more-f1'));
    await tester.tap(_key('friend-more-f1'));
    await tester.pumpAndSettle();
    final row = _key('person-row-${FriendsWords.remove}');
    expect(row, findsOneWidget);
    expect(tester.getRect(row).top, greaterThan(more.bottom - 1));
    final texts = find.descendant(
      of: find.byType(BackdropFilter),
      matching: find.byType(Text),
    );
    expect(texts, findsOneWidget);
    expect(find.text(FriendsWords.remove), findsOneWidget);
  });

  testWidgets('친구 끊기 asks with a title and its buttons only', (tester) async {
    final gateway = await pumpManage(tester);
    await tester.tap(_key('friend-more-f1'));
    await tester.pumpAndSettle();
    await tester.tap(_key('person-row-${FriendsWords.remove}'));
    await tester.pumpAndSettle();
    expect(find.text(FriendsWords.removeAsk('도윤')), findsOneWidget);
    final texts = find.descendant(
      of: find.byType(BackdropFilter),
      matching: find.byType(Text),
    );
    // The title, 친구 끊기 and 취소: no description.
    expect(texts, findsNWidgets(3));
    await tester.tap(_key('confirm-action'));
    await tester.pumpAndSettle();
    expect(gateway.done, contains('remove:f1'));
  });

  testWidgets('tapping a friend row opens that friend\'s notes, not a menu', (
    tester,
  ) async {
    final gateway = await pumpManage(tester);
    gateway.notes = <FriendNote>[testFriendNote(1)];
    await tester.tap(_key('friend-f1'));
    await tester.pumpAndSettle();
    expect(_key('friend-notes'), findsOneWidget);
    expect(find.text(FriendsWords.remove), findsNothing);
    expect(gateway.done.last, startsWith('feed:f1:'));
  });

  testWidgets('the friends are listed in the server\'s order, with no sort '
      'or filter control', (tester) async {
    final gateway = FakeFriends(<Friend>[
      const Friend(id: 'f3', name: '다온'),
      const Friend(id: 'f1', name: '도윤'),
      const Friend(id: 'f2', name: '하린'),
    ]);
    await pumpTestScreen(
      tester,
      FriendsManageScreen(gateway: gateway, onAddFriend: () {}),
    );
    await tester.pumpAndSettle();
    double top(String id) => tester.getTopLeft(_key('friend-$id')).dy;
    expect(top('f3'), lessThan(top('f1')));
    expect(top('f1'), lessThan(top('f2')));
    expect(find.byType(TextField), findsNothing);
    expect(find.byIcon(Icons.sort), findsNothing);
  });

  group('requests', () {
    FriendRequest request(String id, String name) => FriendRequest(
      id: id,
      name: name,
      requestedAt: DateTime.utc(2026, 12, 1),
    );

    Future<FakeFriends> pumpWithRequests(WidgetTester tester) async {
      final gateway = FakeFriends()
        ..incoming = <FriendRequest>[request('p1', '하린'), request('p2', '다온')];
      await pumpTestScreen(
        tester,
        FriendsManageScreen(gateway: gateway, onAddFriend: () {}),
      );
      await tester.pumpAndSettle();
      return gateway;
    }

    testWidgets('received requests stand at the top with 수락 and 거절, over '
        'the friends', (tester) async {
      await pumpWithRequests(tester);
      expect(find.text(FriendsWords.requestsTitle(2)), findsOneWidget);
      expect(_key('request-accept-p1'), findsOneWidget);
      expect(_key('request-decline-p1'), findsOneWidget);
      expect(find.text(FriendsWords.accept), findsNWidgets(2));
      expect(find.text(FriendsWords.decline), findsNWidgets(2));
      expect(
        tester.getTopLeft(_key('request-p1')).dy,
        lessThan(tester.getTopLeft(_key('friend-f1')).dy),
      );
    });

    testWidgets('no request: no requests part', (tester) async {
      await pumpManage(tester);
      expect(_key('friend-requests'), findsNothing);
    });

    testWidgets('수락 makes the friend, who then leads the friends', (
      tester,
    ) async {
      final gateway = await pumpWithRequests(tester);
      await tester.tap(_key('request-accept-p1'));
      await tester.pumpAndSettle();
      expect(gateway.done, contains('acceptRequest:p1'));
      expect(find.text(FriendsWords.made('하린')), findsOneWidget);
      expect(_key('request-p1'), findsNothing);
      expect(_key('request-p2'), findsOneWidget);
      expect(find.text(FriendsWords.requestsTitle(1)), findsOneWidget);
      expect(
        tester.getTopLeft(_key('friend-p1')).dy,
        lessThan(tester.getTopLeft(_key('friend-f1')).dy),
      );
      expect(find.textContaining('친구 2'), findsOneWidget);
    });

    testWidgets('거절 drops the request and makes no friend', (tester) async {
      final gateway = await pumpWithRequests(tester);
      await tester.tap(_key('request-decline-p2'));
      await tester.pumpAndSettle();
      expect(gateway.done, contains('declineRequest:p2'));
      expect(_key('request-p2'), findsNothing);
      expect(_key('friend-p2'), findsNothing);
      expect(find.textContaining('친구 1'), findsOneWidget);
    });

    testWidgets('the last request answered takes the whole part away', (
      tester,
    ) async {
      final gateway = FakeFriends()
        ..incoming = <FriendRequest>[request('p1', '하린')];
      await pumpTestScreen(
        tester,
        FriendsManageScreen(gateway: gateway, onAddFriend: () {}),
      );
      await tester.pumpAndSettle();
      await tester.tap(_key('request-decline-p1'));
      await tester.pumpAndSettle();
      expect(_key('friend-requests'), findsNothing);
    });
  });
}
