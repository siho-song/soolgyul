import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/explore/presentation/explore_screens.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/friend_invite.dart';
import 'package:soolgyul/src/features/friends/presentation/friends_tab.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

Future<void> _pumpFeed(
  WidgetTester tester, {
  VoidCallback? onAddFriend,
  Widget? friends,
}) async {
  await pumpTestScreen(
    tester,
    FeedScreen(
      magazine: (header) => Column(children: <Widget>[header, const Text('글')]),
      friends: friends ?? const Text('친구 목록'),
      onAddFriend: onAddFriend ?? () {},
      onRefresh: () {},
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpTab(
  WidgetTester tester,
  FakeFriends gateway, {
  VoidCallback? onInvite,
}) async {
  await pumpTestScreen(
    tester,
    SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: FriendsTab(gateway: gateway, onInvite: onInvite ?? () {}),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the feed opens on 친구; the two names switch the parts, and '
      '매거진 carries the same names', (tester) async {
    await _pumpFeed(tester);
    expect(find.text('친구 목록').hitTestable(), findsOneWidget);
    expect(_key('feed-add-friend'), findsOneWidget);
    expect(find.text('모임'), findsNothing);
    await tester.tap(_key('feed-tab-magazine').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('글').hitTestable(), findsOneWidget);
    expect(find.text('친구 목록').hitTestable(), findsNothing);
    // The magazine's header has both names, and no + 친구.
    expect(_key('feed-tab-friends').hitTestable(), findsOneWidget);
    await tester.tap(_key('feed-tab-friends').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('친구 목록').hitTestable(), findsOneWidget);
  });

  testWidgets('+ 친구 asks to add a friend', (tester) async {
    var added = 0;
    await _pumpFeed(tester, onAddFriend: () => added += 1);
    await tester.tap(_key('feed-add-friend'));
    expect(added, 1);
  });

  testWidgets('a note shows the bottle, the line, the wish to drink it '
      'again and the fit', (tester) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(1, curious: 2),
          testFriendNote(
            2,
            revisit: 'do_not_want_again',
            badge: TasteFitBadge.noInfo,
            note: null,
          ),
        ],
    );
    expect(find.text('라프로익 1년'), findsOneWidget);
    expect(find.text('연기가 부드러웠어요'), findsOneWidget);
    expect(find.text('또 마시고 싶대요'), findsOneWidget);
    expect(find.text('딱 맞음'), findsOneWidget);
    expect(find.text('나도 궁금해요 2'), findsOneWidget);
    // The other: no line, a refusal to drink it again, no badge.
    expect(find.text('다시는 안 마신대요'), findsOneWidget);
    expect(find.text('무난'), findsNothing);
  });

  testWidgets('나도 궁금해요 flips at once and is kept; a refusal puts it '
      'back', (tester) async {
    final gateway = FakeFriends()..notes = <FriendNote>[testFriendNote(1)];
    await _pumpTab(tester, gateway);
    await tester.tap(_key('note-curious-note-1'));
    await tester.pumpAndSettle();
    expect(find.text('나도 궁금해요 1'), findsOneWidget);
    expect(gateway.done.last, 'curious:note-1');
    await tester.tap(_key('note-curious-note-1'));
    await tester.pumpAndSettle();
    expect(find.text('나도 궁금해요'), findsOneWidget);

    gateway.curiousFailure = const FriendsGatewayException(code: 'x');
    await tester.tap(_key('note-curious-note-1'));
    await tester.pumpAndSettle();
    expect(find.text('나도 궁금해요'), findsOneWidget);
    expect(find.text('나도 궁금해요 1'), findsNothing);
  });

  testWidgets('the notes come in pages, the next read from the last one '
      'shown', (tester) async {
    final gateway = FakeFriends()
      ..pageSize = 2
      ..notes = <FriendNote>[
        testFriendNote(3),
        testFriendNote(2),
        testFriendNote(1),
      ];
    await _pumpTab(tester, gateway);
    expect(_key('note-note-1'), findsNothing);
    await _tap(tester, _key('friends-notes-more'));
    expect(gateway.done.last, startsWith('feed:2026-12-03'));
    expect(_key('note-note-1'), findsOneWidget);
    expect(_key('friends-notes-more'), findsNothing);
  });

  testWidgets('with no friend, what friends give and the way in show', (
    tester,
  ) async {
    var invited = 0;
    await _pumpTab(
      tester,
      FakeFriends(<Friend>[]),
      onInvite: () => invited += 1,
    );
    expect(_key('friends-onboarding'), findsOneWidget);
    expect(find.text(FriendsWords.onboardTitle), findsOneWidget);
    expect(find.text('친구 기록과 내 입맛 판정'), findsOneWidget);
    expect(find.text('친구 초대하기'), findsOneWidget);
    await _tap(tester, _key('friends-empty-invite'));
    expect(invited, 1);
  });

  testWidgets('+ 친구 shows my invitation and sends its link with my name', (
    tester,
  ) async {
    final shared = <String>[];
    await pumpTestScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showAddFriendSheet(
            context,
            gateway: FakeFriends(),
            share: (text) async => shared.add(text),
            myName: '가람',
          ),
          child: const Text('열기'),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text(FriendsWords.inviteLasts), findsOneWidget);
    await tester.tap(_key('friend-invite-share'));
    await tester.pump();
    expect(
      shared.single,
      '${FriendsWords.shareText('가람')}\n'
      'https://soolgyul.com/friend/#f=friendtokenfriendtokenfriendtoken',
    );
  });

  testWidgets('a friend invitation link shows who invites and takes it on '
      'the button', (tester) async {
    final gateway = FakeFriends();
    final made = <Friend?>[];
    await pumpTestScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => made.add(
            await acceptFriendByToken(context, gateway: gateway, token: 'tok'),
          ),
          child: const Text('열기'),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text(FriendsWords.linkTitle('하린')), findsOneWidget);
    // Opening the link alone makes no friend.
    expect(gateway.done, isEmpty);
    await tester.tap(_key('friend-invitation-take'));
    await tester.pumpAndSettle();
    expect(gateway.done, <String>['accept:tok']);
    expect(made.single?.id, 'f2');
  });
}
