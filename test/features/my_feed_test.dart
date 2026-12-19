import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/my_feed_screen.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

const _me = Friend(id: 'me', name: '나');

const _reactions = <NoteReaction>[
  NoteReaction(kind: NoteReactionKind.cheers, count: 2, mine: false),
  NoteReaction(kind: NoteReactionKind.yummy, count: 0, mine: false),
  NoteReaction(kind: NoteReactionKind.tried, count: 0, mine: false),
  NoteReaction(kind: NoteReactionKind.drinkTogether, count: 1, mine: false),
];

FriendNote _own(int n, {String? cardId}) => testFriendNote(
  n,
  friend: _me,
  reactions: _reactions,
  rating: 4,
  cardId: cardId,
);

Future<void> _pump(
  WidgetTester tester,
  FakeFriends gateway, {
  ValueChanged<String>? onOpenRecord,
  ValueChanged<CatalogDrink>? onOpenDrink,
  Listenable? changes,
}) async {
  await pumpTestScreen(
    tester,
    MyFeedScreen(
      gateway: gateway,
      onOpenRecord: onOpenRecord,
      onOpenDrink: onOpenDrink,
      changes: changes,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists the member\'s own notes as the feed draws them, with no '
      'friend line, no 찜 and no fit', (tester) async {
    final gateway = FakeFriends()..myNotes = <FriendNote>[_own(2), _own(1)];
    await _pump(tester, gateway);
    expect(gateway.done, <String>['feed:mine:null']);
    expect(_key('note-note-2'), findsOneWidget);
    expect(_key('note-note-1'), findsOneWidget);
    expect(find.text('라프로익 2년'), findsOneWidget);
    expect(_key('note-friend-note-2'), findsNothing);
    expect(_key('note-curious-note-2'), findsNothing);
    expect(_key('note-fit-face'), findsNothing);
    expect(find.text(FriendsWords.myFeedTitle), findsOneWidget);
  });

  testWidgets('the reactions are counts only, with no plus and no share icon', (
    tester,
  ) async {
    final gateway = FakeFriends()..myNotes = <FriendNote>[_own(1)];
    await _pump(tester, gateway);
    expect(_key('note-reactions-note-1'), findsOneWidget);
    expect(_key('note-reaction-add-note-1'), findsNothing);
    // Only the kinds somebody gave are shown, each with its count, and a
    // chip takes no touch.
    expect(find.text('2'), findsOneWidget);
    expect(_key('note-reaction-cheers-note-1'), findsOneWidget);
    expect(_key('note-reaction-yummy-note-1'), findsNothing);
    expect(
      tester.widget<InkWell>(_key('note-reaction-cheers-note-1')).onTap,
      isNull,
    );
    expect(_key('note-share-note-1'), findsNothing);
  });

  testWidgets('a tap on a card opens its record through the card, not the '
      'drink', (tester) async {
    final gateway = FakeFriends()
      ..myNotes = <FriendNote>[
        _own(2, cardId: 'card-2'),
        _own(1, cardId: 'card-1'),
      ];
    final records = <String>[];
    final drinks = <CatalogDrink>[];
    await _pump(
      tester,
      gateway,
      onOpenRecord: records.add,
      onOpenDrink: drinks.add,
    );
    await tester.tap(find.text('라프로익 1년'));
    await tester.pumpAndSettle();
    expect(records, <String>['card-1']);
    expect(drinks, isEmpty);
    expect(_key('note-detail-note-1'), findsNothing);
  });

  testWidgets('back from a record, the notes are read again: a note hidden '
      'or deleted there is gone', (tester) async {
    final gateway = FakeFriends()
      ..myNotes = <FriendNote>[
        _own(2, cardId: 'card-2'),
        _own(1, cardId: 'card-1'),
      ];
    final back = ValueNotifier<int>(0);
    addTearDown(back.dispose);
    await _pump(tester, gateway, onOpenRecord: (_) {}, changes: back);
    expect(_key('note-note-1'), findsOneWidget);
    gateway.myNotes = <FriendNote>[_own(2, cardId: 'card-2')];
    back.value++;
    await tester.pumpAndSettle();
    expect(gateway.done, <String>['feed:mine:null', 'feed:mine:null']);
    expect(_key('note-note-2'), findsOneWidget);
    expect(_key('note-note-1'), findsNothing);
  });

  testWidgets('a note the server names no card for opens its drink', (
    tester,
  ) async {
    final gateway = FakeFriends()..myNotes = <FriendNote>[_own(2), _own(1)];
    final records = <String>[];
    final opened = <CatalogDrink>[];
    await _pump(
      tester,
      gateway,
      onOpenRecord: records.add,
      onOpenDrink: opened.add,
    );
    await tester.tap(find.text('라프로익 1년'));
    await tester.pumpAndSettle();
    expect(records, isEmpty);
    expect(opened.map((drink) => drink.id), <String>['drink-1']);
    expect(opened.single.displayName, '라프로익 1년');
    expect(_key('my-feed'), findsOneWidget);
  });

  Future<void> changeVisibility(
    WidgetTester tester,
    String noteId,
    String option,
  ) async {
    await tester.tap(_key('my-feed-visibility-$noteId'));
    await tester.pumpAndSettle();
    await tester.tap(_key('visibility-$option'));
    await tester.pump();
    await tester.tap(_key('visibility-confirm'));
    await tester.pumpAndSettle();
  }

  testWidgets('the eye opens 공개 범위 at once, no menu; 나만 보기 removes the '
      'card and says so, with no drink page opened', (tester) async {
    final gateway = FakeFriends()
      ..myNotes = <FriendNote>[_own(2), _own(1)]
      ..records['note-1'] = true;
    final opened = <CatalogDrink>[];
    await _pump(tester, gateway, onOpenDrink: opened.add);
    expect(_key('my-feed-more-note-1'), findsNothing);
    expect(find.byTooltip(FriendsWords.visibilityTitle), findsNWidgets(2));
    await tester.tap(_key('my-feed-visibility-note-1'));
    await tester.pumpAndSettle();
    expect(_key('visibility-private'), findsOneWidget);
    expect(opened, isEmpty);
    await tester.tap(_key('visibility-private'));
    await tester.pump();
    await tester.tap(_key('visibility-confirm'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'public:note-1:false');
    expect(_key('note-note-1'), findsNothing);
    expect(_key('note-note-2'), findsOneWidget);
    expect(find.text(FriendsWords.myFeedMadePrivate), findsOneWidget);
    expect(find.text('나만 보기로 바꿨어요'), findsOneWidget);
  });

  testWidgets('choosing 내 친구 again keeps the card', (tester) async {
    final gateway = FakeFriends()
      ..myNotes = <FriendNote>[_own(1)]
      ..records['note-1'] = true;
    await _pump(tester, gateway);
    await changeVisibility(tester, 'note-1', 'friends');
    expect(_key('note-note-1'), findsOneWidget);
    expect(find.text(FriendsWords.myFeedMadePrivate), findsNothing);
  });

  List<FriendNote> manyOwn() => <FriendNote>[
    for (var n = 16; n >= 1; n--) _own(n),
  ];

  Future<void> scrollTo(WidgetTester tester, double fromEnd) async {
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent - fromEnd);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('reads the next page from the last note\'s time by itself near '
      'the end, not before', (tester) async {
    final gateway = FakeFriends()
      ..pageSize = 12
      ..myNotes = manyOwn();
    await _pump(tester, gateway);
    expect(_key('my-feed-more'), findsNothing);
    await scrollTo(tester, 3000);
    expect(gateway.done, <String>['feed:mine:null']);
    await scrollTo(tester, 200);
    await scrollTo(tester, 100);
    await tester.pumpAndSettle();
    expect(gateway.done.length, 2);
    expect(gateway.done.last, startsWith('feed:mine:2026'));
    expect(_key('note-note-1'), findsOneWidget);
    await scrollTo(tester, 0);
    await tester.pumpAndSettle();
    expect(gateway.done.length, 2);
  });

  testWidgets('a page that fails shows a retry row and reads again on it', (
    tester,
  ) async {
    final gateway = FakeFriends()
      ..pageSize = 12
      ..myNotes = manyOwn()
      ..morePageFailure = const FriendsGatewayException();
    await _pump(tester, gateway);
    await scrollTo(tester, 200);
    await tester.pumpAndSettle();
    await scrollTo(tester, 10);
    await tester.pumpAndSettle();
    expect(gateway.done.length, 1);
    expect(_key('feed-more-failed'), findsOneWidget);
    gateway.morePageFailure = null;
    await tester.ensureVisible(_key('feed-more-retry'));
    await tester.tap(_key('feed-more-retry'));
    await tester.pumpAndSettle();
    expect(gateway.done.length, 2);
    expect(_key('note-note-1'), findsOneWidget);
  });

  testWidgets('says so when no note is shown to friends', (tester) async {
    await _pump(tester, FakeFriends());
    expect(find.text(FriendsWords.myFeedEmpty), findsOneWidget);
    expect(find.text('친구에게 보이는 기록이 아직 없어요.'), findsOneWidget);
  });

  testWidgets('a read that fails says so and can be retried', (tester) async {
    final gateway = FakeFriends()..myNotes = <FriendNote>[_own(1)];
    gateway.feedFailure = const FriendsGatewayException();
    await _pump(tester, gateway);
    expect(find.text(FriendsWords.myFeedFailed), findsOneWidget);
  });
}
