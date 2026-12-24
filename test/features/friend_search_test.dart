import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/friend_search_screen.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/social_ui.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

// 친구 추가: a friend is found by the whole nickname and the row's action
// follows how the two stand.

Finder _key(String key) => find.byKey(ValueKey<String>(key));

FriendSearchPerson _person(String status) =>
    FriendSearchPerson(id: 'p1', name: '하린', status: status);

void main() {
  Future<(FakeFriends, List<int>)> pumpSearch(
    WidgetTester tester, {
    String? status,
  }) async {
    final gateway = FakeFriends();
    if (status != null) gateway.people['하린'] = _person(status);
    final changed = <int>[];
    await pumpTestScreen(
      tester,
      FriendSearchScreen(
        gateway: gateway,
        onChanged: () => changed.add(changed.length),
      ),
    );
    await tester.pumpAndSettle();
    return (gateway, changed);
  }

  Future<void> search(WidgetTester tester, String nickname) async {
    await tester.enterText(_key('friend-search-field'), nickname);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  testWidgets('the page is a pushed page with the top bar and a field, and '
      'shows nothing before a search', (tester) async {
    await pumpSearch(tester);
    expect(find.text(FriendsWords.searchTitle), findsOneWidget);
    expect(_key('friend-search-field'), findsOneWidget);
    expect(_key('friend-search-result'), findsNothing);
    expect(_key('friend-search-none'), findsNothing);
  });

  testWidgets('nobody with that nickname: one quiet line', (tester) async {
    final (gateway, _) = await pumpSearch(tester);
    await search(tester, '없는사람');
    expect(gateway.done, <String>['search:없는사람']);
    expect(find.text(FriendsWords.searchNone), findsOneWidget);
    expect(_key('friend-search-result'), findsNothing);
    // Typing again clears the answer.
    await tester.enterText(_key('friend-search-field'), '없는');
    await tester.pump();
    expect(find.text(FriendsWords.searchNone), findsNothing);
  });

  testWidgets('the field has a clear button once written in, which takes the '
      'answer away too', (tester) async {
    await pumpSearch(tester, status: 'none');
    expect(find.byTooltip('입력 내용 삭제'), findsNothing);
    await search(tester, '하린');
    expect(_key('friend-search-result'), findsOneWidget);
    await tester.tap(find.byTooltip('입력 내용 삭제'));
    await tester.pumpAndSettle();
    expect(_key('friend-search-result'), findsNothing);
    expect(find.text(FriendsWords.searchHint), findsOneWidget);
    expect(find.byTooltip('입력 내용 삭제'), findsNothing);
  });

  testWidgets('a nickname is searched whole, whatever its case and the outer '
      'spaces', (tester) async {
    final (gateway, _) = await pumpSearch(tester, status: 'none');
    gateway.people['harin'] = _person('none');
    await search(tester, '  Harin ');
    expect(gateway.done.last, 'search:Harin');
    expect(_key('friend-search-result'), findsOneWidget);
  });

  testWidgets('none: 친구 추가 asks, then the row reads 요청했어요 with a way to '
      'take it back', (tester) async {
    final (gateway, _) = await pumpSearch(tester, status: 'none');
    await search(tester, '하린');
    expect(
      find.descendant(
        of: _key('friend-search-result'),
        matching: find.text('하린'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _key('friend-search-add'),
        matching: find.text(FriendsWords.addFriend),
      ),
      findsOneWidget,
    );
    await tester.tap(_key('friend-search-add'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'request:p1');
    // No word of its own: only the cancel button is left.
    expect(_key('friend-search-cancel'), findsOneWidget);
    expect(find.text(FriendsWords.requestSent), findsOneWidget);
    expect(_key('friend-search-add'), findsNothing);
    await tester.tap(_key('friend-search-cancel'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'cancelRequest:p1');
    expect(_key('friend-search-add'), findsOneWidget);
  });

  testWidgets('asking someone who had asked first makes friends at once', (
    tester,
  ) async {
    final (gateway, changed) = await pumpSearch(tester, status: 'none');
    gateway.requesting = 'friends';
    await search(tester, '하린');
    await tester.tap(_key('friend-search-add'));
    await tester.pumpAndSettle();
    expect(find.text(FriendsWords.alreadyFriends), findsOneWidget);
    expect(find.text(FriendsWords.made('하린')), findsOneWidget);
    expect(changed, hasLength(1));
  });

  testWidgets('requested: only 취소 shows from the start', (tester) async {
    await pumpSearch(tester, status: 'requested');
    await search(tester, '하린');
    expect(_key('friend-search-cancel'), findsOneWidget);
    expect(_key('friend-search-add'), findsNothing);
  });

  testWidgets('incoming: 수락 makes the two friends', (tester) async {
    final (gateway, changed) = await pumpSearch(tester, status: 'incoming');
    gateway.incoming = <FriendRequest>[
      FriendRequest(id: 'p1', name: '하린', requestedAt: DateTime.utc(2026, 12)),
    ];
    await search(tester, '하린');
    expect(find.text(FriendsWords.accept), findsOneWidget);
    expect(_key('friend-search-add'), findsNothing);
    await tester.tap(_key('friend-search-accept'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'acceptRequest:p1');
    expect(find.text(FriendsWords.alreadyFriends), findsOneWidget);
    expect(find.text(FriendsWords.made('하린')), findsOneWidget);
    expect(changed, hasLength(1));
  });

  testWidgets('friends: 친구 and no button', (tester) async {
    await pumpSearch(tester, status: 'friends');
    await search(tester, '하린');
    expect(find.text('친구'), findsOneWidget);
    expect(find.byType(SocialPill), findsNothing);
  });

  testWidgets('self: 나 and no button', (tester) async {
    await pumpSearch(tester, status: 'self');
    await search(tester, '하린');
    expect(find.text('나'), findsOneWidget);
    expect(find.byType(SocialPill), findsNothing);
  });

  testWidgets('a search that fails tells so and keeps the page', (
    tester,
  ) async {
    final (gateway, _) = await pumpSearch(tester, status: 'none');
    gateway.failure = const FriendsGatewayException(code: 'x');
    await search(tester, '하린');
    expect(find.text(FriendsWords.actionFailed), findsOneWidget);
    expect(_key('friend-search-result'), findsNothing);
  });
}
