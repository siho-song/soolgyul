import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';
import 'package:soolgyul/src/features/explore/presentation/explore_screens.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/notices_screen.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

const _haerin = Friend(id: 'f2', name: '하린');

void main() {
  group('the bell', () {
    Future<void> pumpFeed(
      WidgetTester tester, {
      required int unread,
      VoidCallback? onOpenNotices,
      VoidCallback? onShown,
    }) async {
      await pumpTestScreen(
        tester,
        FeedScreen(
          magazine: (header) => header,
          friends: const Text('친구 목록'),
          onAddFriend: () {},
          onRefresh: () {},
          unread: unread,
          onOpenNotices: onOpenNotices,
          onShown: onShown,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('has a dot while something is unread', (tester) async {
      await pumpFeed(tester, unread: 2, onOpenNotices: () {});
      expect(_key('feed-notices'), findsOneWidget);
      expect(_key('feed-notices-dot'), findsOneWidget);
      // The bell is the app's own line icon.
      expect(
        tester.widget<AppIcon>(_key('feed-notices-bell')).icon,
        AppIconAsset.bell,
      );
    });

    testWidgets('has no dot when nothing is unread', (tester) async {
      await pumpFeed(tester, unread: 0, onOpenNotices: () {});
      expect(_key('feed-notices'), findsOneWidget);
      expect(_key('feed-notices-dot'), findsNothing);
    });

    testWidgets('opens 알림 on a tap and tells when the tab shows', (
      tester,
    ) async {
      var opened = 0;
      var shown = 0;
      await pumpFeed(
        tester,
        unread: 0,
        onOpenNotices: () => opened += 1,
        onShown: () => shown += 1,
      );
      await tester.tap(_key('feed-notices'));
      expect(opened, 1);
      expect(shown, 1);
    });
  });

  group('the inbox', () {
    Future<FakeFriends> pumpInbox(
      WidgetTester tester,
      List<FriendNotice> notices, {
      ValueChanged<Friend>? onOpenFriend,
      VoidCallback? onFriendsChanged,
      int pageSize = 30,
    }) async {
      final gateway = FakeFriends()
        ..noticeList = notices
        ..noticePageSize = pageSize
        ..unread = notices.where((each) => !each.read).length;
      await pumpTestScreen(
        tester,
        NoticesScreen(
          gateway: gateway,
          onOpenFriend: onOpenFriend ?? (_) {},
          onFriendsChanged: onFriendsChanged,
          now: () => DateTime.utc(2026, 12, 1, 5, 30),
        ),
      );
      await tester.pumpAndSettle();
      return gateway;
    }

    testWidgets('has a row for each kind, the unread ones marked', (
      tester,
    ) async {
      await pumpInbox(tester, <FriendNotice>[
        testNotice(3, 'friend_made', actor: _haerin),
        testNotice(2, 'friend_request', requestState: 'pending', read: false),
        testNotice(1, 'friend_request', requestState: 'friends'),
      ]);
      expect(_key('notices'), findsOneWidget);
      expect(find.text('하린님과 친구가 되었어요'), findsOneWidget);
      expect(find.text('도윤님이 친구 요청을 보냈어요'), findsNWidgets(2));
      expect(find.text('4시간 전'), findsOneWidget);
      expect(find.text('2시간 전'), findsOneWidget);
      expect(_key('notice-unread-n3'), findsNothing);
      expect(_key('notice-unread-n2'), findsOneWidget);
      // Only the pending request has buttons.
      expect(_key('notice-accept-n2'), findsOneWidget);
      expect(_key('notice-decline-n2'), findsOneWidget);
      expect(_key('notice-accept-n1'), findsNothing);
    });

    testWidgets('marks every notice read when opened, and reads none itself', (
      tester,
    ) async {
      final gateway = await pumpInbox(tester, <FriendNotice>[
        testNotice(1, 'friend_made', actor: _haerin, read: false),
      ]);
      expect(gateway.done, <String>['notices:null', 'readNotices']);
      expect(gateway.unread, 0);
      // The row keeps its mark until the page is left.
      expect(_key('notice-unread-n1'), findsOneWidget);
    });

    testWidgets('says so quietly when there is nothing', (tester) async {
      await pumpInbox(tester, <FriendNotice>[]);
      expect(_key('notices-empty'), findsOneWidget);
      expect(find.text(FriendsWords.noticesEmpty), findsOneWidget);
    });

    testWidgets('accepts a request in its row', (tester) async {
      var changed = 0;
      final gateway = await pumpInbox(tester, <FriendNotice>[
        testNotice(1, 'friend_request', requestState: 'pending'),
      ], onFriendsChanged: () => changed += 1);
      gateway.incoming = <FriendRequest>[
        FriendRequest(
          id: 'f1',
          name: '도윤',
          requestedAt: DateTime.utc(2026, 12),
        ),
      ];
      await tester.tap(_key('notice-accept-n1'));
      await tester.pumpAndSettle();
      expect(gateway.done, contains('acceptRequest:f1'));
      // Answered, the request's row goes.
      expect(_key('notice-n1'), findsNothing);
      expect(changed, 1);
    });

    testWidgets('declines a request in its row', (tester) async {
      final gateway = await pumpInbox(tester, <FriendNotice>[
        testNotice(1, 'friend_request', requestState: 'pending'),
      ]);
      await tester.tap(_key('notice-decline-n1'));
      await tester.pumpAndSettle();
      expect(gateway.done, contains('declineRequest:f1'));
      expect(_key('notice-n1'), findsNothing);
    });

    testWidgets('a row slid left shows a trash button that deletes it', (
      tester,
    ) async {
      final gateway = await pumpInbox(tester, <FriendNotice>[
        testNotice(2, 'friend_made', actor: _haerin),
        testNotice(1, 'friend_made', actor: _haerin),
      ]);
      expect(_key('notice-delete-n2'), findsNothing);
      await tester.drag(_key('notice-n2'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AppIcon>(
              find.descendant(
                of: _key('notice-delete-n2'),
                matching: find.byType(AppIcon),
              ),
            )
            .icon,
        AppIconAsset.trash,
      );
      await tester.tap(_key('notice-delete-n2'));
      await tester.pumpAndSettle();
      expect(gateway.done, contains('deleteNotice:n2'));
      expect(_key('notice-n2'), findsNothing);
      expect(_key('notice-n1'), findsOneWidget);
    });

    testWidgets('a short slide springs back, and a tap closes an open row', (
      tester,
    ) async {
      Friend? opened;
      await pumpInbox(tester, <FriendNotice>[
        testNotice(1, 'friend_made', actor: _haerin),
      ], onOpenFriend: (friend) => opened = friend);
      await tester.timedDrag(
        _key('notice-n1'),
        const Offset(-20, 0),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(_key('notice-delete-n1'), findsNothing);
      await tester.drag(_key('notice-n1'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(_key('notice-delete-n1'), findsOneWidget);
      // The tap closes the row; it does not open the friend.
      await tester.tap(_key('notice-n1'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(_key('notice-delete-n1'), findsNothing);
      expect(opened, isNull);
    });

    testWidgets('a notice the server would not delete comes back', (
      tester,
    ) async {
      final gateway = await pumpInbox(tester, <FriendNotice>[
        testNotice(1, 'friend_made', actor: _haerin),
      ]);
      gateway.failDelete = true;
      await tester.drag(_key('notice-n1'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      await tester.tap(_key('notice-delete-n1'));
      await tester.pumpAndSettle();
      expect(_key('notice-n1'), findsOneWidget);
      expect(find.text(FriendsWords.actionFailed), findsOneWidget);
    });

    testWidgets('deleting the last row of a page reads the older ones', (
      tester,
    ) async {
      final gateway = await pumpInbox(tester, <FriendNotice>[
        testNotice(2, 'friend_made', actor: _haerin),
        testNotice(1, 'friend_made', actor: _haerin),
      ], pageSize: 1);
      await tester.drag(_key('notice-n2'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      await tester.tap(_key('notice-delete-n2'));
      await tester.pumpAndSettle();
      expect(_key('notice-n1'), findsOneWidget);
      expect(_key('notices-empty'), findsNothing);
      // The older page is read from the deleted row's time.
      expect(gateway.done, contains('notices:2026-12-01T02:00:00.000Z'));
    });

    testWidgets('a new friend\'s row opens that friend\'s notes', (
      tester,
    ) async {
      Friend? opened;
      await pumpInbox(tester, <FriendNotice>[
        testNotice(1, 'friend_made', actor: _haerin),
      ], onOpenFriend: (friend) => opened = friend);
      await tester.tap(_key('notice-n1'));
      expect(opened?.id, 'f2');
    });

    testWidgets('a request row opens nothing', (tester) async {
      var opened = 0;
      await pumpInbox(tester, <FriendNotice>[
        testNotice(1, 'friend_request', requestState: 'friends'),
      ], onOpenFriend: (_) => opened += 1);
      await tester.tap(_key('notice-n1'));
      expect(opened, 0);
    });

    testWidgets('reads the next page with the last time', (tester) async {
      final gateway = await pumpInbox(tester, <FriendNotice>[
        testNotice(3, 'friend_made', actor: _haerin),
        testNotice(2, 'friend_made', actor: _haerin),
        testNotice(1, 'friend_made', actor: _haerin),
      ], pageSize: 2);
      expect(_key('notice-n3'), findsOneWidget);
      expect(_key('notice-n1'), findsNothing);
      await tester.ensureVisible(_key('notices-more'));
      await tester.tap(_key('notices-more'));
      await tester.pumpAndSettle();
      expect(_key('notice-n1'), findsOneWidget);
      expect(gateway.done, contains('notices:2026-12-01T02:00:00.000Z'));
      expect(_key('notices-more'), findsNothing);
    });
  });

  test('a notice of the day before says 어제', () {
    final now = DateTime(2026, 12, 10, 12);
    String ago(DateTime at) => FriendsWords.ago(at, now);
    expect(ago(DateTime(2026, 12, 9, 13)), '23시간 전');
    expect(ago(DateTime(2026, 12, 9, 11)), '어제');
    expect(ago(DateTime(2026, 12, 8, 13)), '1일 전');
    expect(ago(DateTime(2026, 12, 7, 12)), '3일 전');
  });

  testWidgets('the bell stands at the right of 친구 추가', (tester) async {
    await pumpTestScreen(
      tester,
      FeedScreen(
        magazine: (header) => header,
        friends: const Text('친구 목록'),
        onAddFriend: () {},
        onRefresh: () {},
        unread: 1,
        onOpenNotices: () {},
        onShown: () {},
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(_key('feed-notices')).dx,
      greaterThan(tester.getTopRight(_key('feed-add-friend')).dx),
    );
  });
}
