import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/widgets/app_page_indicator.dart';
import 'package:soolgyul/src/widgets/app_star_rating.dart';
import 'package:soolgyul/src/core/contract/api.g.dart'
    show NoteOrigin, NoteReactionKind, NoteServing;
import 'package:soolgyul/src/design/app_typography.dart';
import 'package:soolgyul/src/features/explore/presentation/explore_screens.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/taste_card/presentation/widgets/taste_card_note_read.dart'
    show TasteCardNoteStars;
import 'package:soolgyul/src/features/friends/presentation/friend_note_card.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/friends/presentation/friends_tab.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/social_ui.dart';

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
  ValueChanged<CatalogDrink>? onOpenDrink,
}) async {
  await pumpTestScreen(
    tester,
    SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: FriendsTab(gateway: gateway, onOpenDrink: onOpenDrink),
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
          testFriendNote(1),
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
    // The wish to drink it again is the page's.
    expect(find.text('꼭 다시 마시고 싶어요'), findsNothing);
    // The fit face is the page's: the card has neither it nor a chip.
    expect(find.text('딱 맞음'), findsNothing);
    expect(_key('note-fit-face-note-1'), findsNothing);
    // 찜 has no number.
    expect(find.text('2'), findsNothing);
    expect(find.text('아니요, 다른 술을 마셔볼래요'), findsNothing);
  });

  testWidgets('a card reads: friend and day, 총평, pairing, the bottle with '
      'its stars, the reactions; no fit face', (tester) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(
            1,
            rating: 4.5,
            pairing: '훈제 치즈',
            fitLine: '시호님 입맛에는 잘 맞을 수 있어요',
            drink: testContractDrink(
              'd1',
              '라프로익 10년',
              abv: 43,
              region: 'scotland/islay',
            ),
            placeShort: '영국 아일라',
            origin: const NoteOrigin(label: '증류소', value: '라프로익 증류소'),
          ),
        ],
    );
    // The friend's line stands alone, with no 총평 label.
    expect(find.text('총평'), findsNothing);
    expect(find.text('연기가 부드러웠어요'), findsOneWidget);
    expect(_key('note-rating-note-1'), findsOneWidget);
    expect(
      find.descendant(
        of: _key('note-rating-note-1'),
        matching: find.text('4.5'),
      ),
      findsOneWidget,
    );
    expect(find.byType(AppStarRating), findsOneWidget);
    final meta = tester.widget<Text>(_key('note-meta-note-1')).data!;
    expect(meta, startsWith('싱글 몰트 · 43%'));
    expect(find.textContaining('#'), findsNothing);
    expect(find.text('훈제 치즈'), findsOneWidget);
    // The wish to drink it again is the page's, not the card's.
    expect(find.text('꼭 다시 마시고 싶어요'), findsNothing);
    expect(_key('note-revisit-note-1'), findsNothing);
    expect(find.text('시호님 입맛에는 잘 맞을 수 있어요'), findsNothing);
    double top(String key) => tester.getTopLeft(_key(key)).dy;
    expect(top('note-friend-note-1'), lessThan(top('note-line-note-1')));
    expect(top('note-line-note-1'), lessThan(top('note-doings-note-1')));
    expect(top('note-doings-note-1'), lessThan(top('note-drink-note-1')));
    expect(top('note-meta-note-1'), lessThan(top('note-place-note-1')));
    expect(top('note-drink-note-1'), lessThan(top('note-reactions-note-1')));
    // The stars stand in the bottle's strip, right of its facts.
    expect(
      find.descendant(
        of: _key('note-drink-note-1'),
        matching: _key('note-rating-note-1'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(_key('note-rating-note-1')).dx,
      greaterThan(tester.getTopRight(_key('note-meta-note-1')).dx),
    );
    expect(find.text('딱 맞음'), findsNothing);
    // No 찜 on the card.
    expect(_key('note-curious-note-1'), findsNothing);
    // The origin row is the page's: the card has the place line instead.
    expect(find.text('증류소'), findsNothing);
    expect(find.text('라프로익 증류소'), findsNothing);
    expect(find.text('산지'), findsNothing);
    // The friend's face and name are on the top line.
    expect(
      find.descendant(
        of: _key('note-friend-note-1'),
        matching: find.byType(SocialAvatar),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a long 총평 shows three lines; a tap shows all of it, another '
      'folds it, and neither opens the drink', (tester) async {
    final long = List<String>.filled(80, '아주 긴 총평입니다.').join(' ');
    final opened = <CatalogDrink>[];
    await _pumpTab(
      tester,
      FakeFriends()..notes = <FriendNote>[testFriendNote(1, note: long)],
      onOpenDrink: opened.add,
    );
    final memo = find.descendant(
      of: _key('note-line-note-1'),
      matching: find.byType(Text),
    );
    Text text() => tester.widget<Text>(memo);
    expect(text().maxLines, 3);
    expect(text().overflow, TextOverflow.ellipsis);
    final folded = tester.getSize(memo).height;
    expect(folded, closeTo(3 * 27, 1));
    await _tap(tester, _key('note-line-note-1'));
    expect(text().data!.replaceAll('\n', ' '), long);
    expect(text().maxLines, isNull);
    expect(text().overflow, isNot(TextOverflow.ellipsis));
    expect(tester.getSize(memo).height, greaterThan(folded));
    await _tap(tester, _key('note-line-note-1'));
    expect(text().maxLines, 3);
    expect(opened, isEmpty);
  });

  testWidgets('a 총평 keeps its own line breaks', (tester) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[testFriendNote(1, note: '달다.\n끝이 길다.')],
    );
    expect(find.text('달다.\n끝이 길다.'), findsOneWidget);
  });

  testWidgets('how it was drunk shows with its picture, before the pairing', (
    tester,
  ) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(
            1,
            pairing: '훈제 치즈',
            serving: const <NoteServing>[NoteServing(key: 'neat', label: '니트')],
          ),
        ],
    );
    final picture = tester.widget<Image>(
      find.descendant(
        of: _key('note-doings-note-1'),
        matching: find.byType(Image),
      ),
    );
    expect(
      (picture.image as AssetImage).assetName,
      'assets/icons/serving/neat.webp',
    );
    expect(
      tester.getTopLeft(find.text('니트')).dx,
      lessThan(tester.getTopLeft(find.text('훈제 치즈')).dx),
    );
  });

  testWidgets('the drink name breaks between words, two lines at most, with '
      'the photo at its left', (tester) async {
    const name = '샹베르탱 그랑 크뤼 프리미에르 도멘 뒤 클로 드 라 로슈 레 장티 에디션';
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(
            1,
            drink: testContractDrink(
              'd1',
              name,
              photoUrl: 'https://example.test/bottle.png',
            ),
          ),
        ],
    );
    final shown = tester
        .widgetList<Text>(find.byType(Text))
        .where(
          (text) => (text.data ?? '').replaceAll('\n', ' ').startsWith('샹베르탱'),
        )
        .single;
    expect(shown.maxLines, 2);
    expect(shown.overflow, TextOverflow.ellipsis);
    // Lines break at the spaces only: every line is whole words.
    final lines = shown.data!.split('\n');
    for (final line in lines) {
      for (final word in line.split(' ')) {
        expect(name.split(' '), contains(word), reason: line);
      }
    }
    // The name is smaller than the tasting note's own (17).
    expect(shown.style!.fontSize, lessThan(17));
    // The name reads as one label to a screen reader.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == name,
      ),
      findsOneWidget,
    );
    // The photo stands left of the name, a 4:5 frame.
    final photo = tester.getRect(_key('note-photo-note-1'));
    expect(photo.right, lessThan(tester.getTopLeft(find.text(shown.data!)).dx));
    expect(photo.width / photo.height, closeTo(4 / 5, .01));
  });

  testWidgets('a short name stays on one line and a word is never split', (
    tester,
  ) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(1, drink: testContractDrink('d1', '샹베르탱 그랑 크뤼')),
        ],
    );
    final shown = tester.widget<Text>(find.text('샹베르탱 그랑 크뤼'));
    expect(shown.maxLines, 2);
  });

  testWidgets('the card writes the country and the region under it only', (
    tester,
  ) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(
            1,
            place: '프랑스 꼬뜨 드 뉘',
            placeShort: '프랑스 부르고뉴',
            sheet: testNoteSheet(),
          ),
        ],
    );
    expect(find.text('프랑스 부르고뉴'), findsOneWidget);
    expect(find.text('프랑스 꼬뜨 드 뉘'), findsNothing);
  });

  testWidgets('the reactions are pictures, not emoji text', (tester) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(
            1,
            reactions: testReactions(null, <NoteReactionKind, int>{
              for (final kind in NoteReactionKind.known) kind: 1,
            }),
          ),
        ],
    );
    for (final kind in NoteReactionKind.known) {
      final picture = tester.widget<Image>(
        _key('note-reaction-picture-${kind.wire}-note-1'),
      );
      expect(
        (picture.image as AssetImage).assetName,
        startsWith('assets/icons/reactions/'),
      );
    }
  });

  testWidgets('the parts of a card stand apart: 총평, pairing, the bottle, '
      'the reactions; the day is on the friend\'s line', (tester) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(
            1,
            pairing: '훈제 치즈',
            rating: 4,
            reactions: testReactions(),
          ),
        ],
    );
    double top(String key) => tester.getTopLeft(_key(key)).dy;
    double bottom(String key) => tester.getBottomLeft(_key(key)).dy;
    expect(
      top('note-line-note-1') - bottom('note-friend-note-1'),
      greaterThanOrEqualTo(12),
    );
    expect(
      top('note-doings-note-1') - bottom('note-line-note-1'),
      greaterThanOrEqualTo(12),
    );
    expect(
      top('note-drink-note-1') - bottom('note-doings-note-1'),
      greaterThanOrEqualTo(16),
    );
    expect(
      top('note-reaction-add-note-1') - bottom('note-drink-note-1'),
      greaterThanOrEqualTo(14),
    );
    expect(
      find.descendant(
        of: _key('note-friend-note-1'),
        matching: _key('note-recorded-note-1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a card without stars or pairing leaves them out', (
    tester,
  ) async {
    await _pumpTab(
      tester,
      FakeFriends()..notes = <FriendNote>[testFriendNote(1)],
    );
    expect(_key('note-rating-note-1'), findsNothing);
    expect(find.byType(AppStarRating), findsNothing);
    expect(_key('note-doings-note-1'), findsNothing);
  });

  List<FriendNote> manyNotes() => <FriendNote>[
    for (var n = 14; n >= 1; n--) testFriendNote(n),
  ];

  Future<void> scrollTo(WidgetTester tester, {required double fromEnd}) async {
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent - fromEnd);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('the next page loads by itself near the end, not before, and '
      'once', (tester) async {
    final gateway = FakeFriends()
      ..pageSize = 10
      ..notes = manyNotes();
    await _pumpTab(tester, gateway);
    expect(_key('friends-notes-more'), findsNothing);
    expect(gateway.done, <String>['feed:null']);
    // Far from the end: nothing is read.
    await scrollTo(tester, fromEnd: 3000);
    expect(gateway.done, <String>['feed:null']);
    // Within a screen of the end: one read, from the last note shown.
    await scrollTo(tester, fromEnd: 300);
    await scrollTo(tester, fromEnd: 200);
    expect(
      gateway.done.where((line) => line.startsWith('feed:2026')).length,
      1,
    );
    await tester.pumpAndSettle();
    expect(_key('note-note-1'), findsOneWidget);
    // No more page: no spinner, no row, no further read.
    await scrollTo(tester, fromEnd: 0);
    await tester.pumpAndSettle();
    expect(gateway.done.length, 2);
    expect(_key('feed-more-loading'), findsNothing);
    expect(_key('feed-more-failed'), findsNothing);
  });

  testWidgets('a page that fails shows a retry row, not a loop; the retry '
      'reads again', (tester) async {
    final gateway = FakeFriends()
      ..pageSize = 10
      ..notes = manyNotes()
      ..morePageFailure = const FriendsGatewayException();
    await _pumpTab(tester, gateway);
    await scrollTo(tester, fromEnd: 200);
    await tester.pumpAndSettle();
    expect(gateway.done.length, 1);
    await scrollTo(tester, fromEnd: 0);
    await scrollTo(tester, fromEnd: 10);
    await tester.pumpAndSettle();
    expect(gateway.done.length, 1);
    expect(_key('feed-more-failed'), findsOneWidget);
    gateway.morePageFailure = null;
    await _tap(tester, _key('feed-more-retry'));
    expect(gateway.done.length, 2);
    expect(_key('note-note-1'), findsOneWidget);
    expect(_key('feed-more-failed'), findsNothing);
  });

  testWidgets('with no friend, what friends give shows, with no add button '
      'of its own', (tester) async {
    await _pumpTab(tester, FakeFriends(<Friend>[]));
    expect(_key('friends-onboarding'), findsOneWidget);
    // The headline is the first slide's own title and line, over the
    // example.
    final slides = _key('friends-onboarding-slides');
    Finder inSlides(Finder finder) =>
        find.descendant(of: slides, matching: finder);
    expect(inSlides(find.text('어젯밤 내 친구는 뭐 마셨을까?')), findsOneWidget);
    expect(inSlides(find.text('친구와 기록을 공유하고 취향을 넓혀보세요')), findsOneWidget);
    expect(find.text('예시'), findsNothing);
    // The dots sit at the foot of the slides, under the example's day.
    expect(
      tester.getTopLeft(find.byType(AppPageIndicator)).dy,
      greaterThan(
        tester.getBottomLeft(inSlides(_key('note-recorded-example-note'))).dy,
      ),
    );
    expect(find.text('친구 추가'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    // The example card shows the bundled bottle photo.
    expect(
      find.descendant(
        of: _key('friends-example-note'),
        matching: find.byWidgetPredicate((widget) {
          if (widget is! Image) return false;
          final image = widget.image;
          return image is ResizeImage &&
              image.imageProvider is AssetImage &&
              (image.imageProvider as AssetImage).assetName ==
                  'assets/images/friends/example_talisker_10.webp';
        }),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('초대'), findsNothing);
  });

  testWidgets('with friends who show nothing yet, the feed shows the same '
      'as with no friend', (tester) async {
    await _pumpTab(
      tester,
      FakeFriends(<Friend>[const Friend(id: 'f1', name: '도윤')]),
    );
    expect(_key('friends-onboarding'), findsOneWidget);
    expect(find.text('친구가 기록을 보여 주면 여기에 떠요'), findsNothing);
  });

  testWidgets('one friend\'s page with nothing says their records come here', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      SingleChildScrollView(
        child: FriendsTab(
          gateway: FakeFriends(<Friend>[const Friend(id: 'f1', name: '도윤')]),
          friendId: 'f1',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_key('friend-notes-empty'), findsOneWidget);
    expect(_key('friends-onboarding'), findsNothing);
  });

  testWidgets('the empty feed shows one example note: the real '
      'card, with nothing to touch', (tester) async {
    await _pumpTab(tester, FakeFriends(<Friend>[]));
    final example = _key('friends-example-note');
    Finder inExample(Finder finder) =>
        find.descendant(of: example, matching: finder);
    expect(example, findsOneWidget);
    expect(
      find.descendant(of: example, matching: find.byType(FriendNoteCard)),
      findsOneWidget,
    );
    Finder inMain(Finder finder) => find.descendant(
      of: inExample(_key('note-example-note')),
      matching: finder,
    );
    // A whisky: its place shows, not its distillery or its wish to drink it
    // again, and what is felt agrees with the bottle.
    expect(inExample(find.text('영국 스카이섬')), findsOneWidget);
    expect(find.text('증류소'), findsNothing);
    expect(find.text('Talisker 10 Year Old'), findsNothing);
    expect(find.text('꼭 다시 마시고 싶어요'), findsNothing);
    expect(
      tester
          .widget<TasteCardNoteStars>(inMain(find.byType(TasteCardNoteStars)))
          .rating,
      greaterThanOrEqualTo(4),
    );
    expect(inExample(_key('note-fit-face-example-note')), findsNothing);
    expect(_key('friends-empty-add'), findsNothing);
    // The reactions are shown with their counts, and nothing to touch.
    for (final kind in ['cheers', 'yummy', 'tried', 'drink_together']) {
      expect(
        inExample(_key('note-reaction-$kind-example-note')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<InkWell>(
              inExample(_key('note-reaction-$kind-example-note')),
            )
            .onTap,
        isNull,
      );
    }
    for (final count in ['3', '5', '2', '1']) {
      expect(inExample(find.text(count)), findsOneWidget);
    }
    expect(inExample(find.textContaining('병째로 순삭함.')), findsOneWidget);
    // Last night's news and one reaction told by a bubble.
    expect(inExample(find.text('어젯밤')), findsOneWidget);
    expect(inExample(_key('note-reaction-hint')), findsOneWidget);
    expect(inExample(find.text('민수님이 \'같이 마시자\'를 눌렀어요')), findsOneWidget);
    expect(
      tester.getBottomLeft(inExample(_key('note-reaction-hint'))).dy,
      lessThanOrEqualTo(
        tester
            .getTopLeft(
              inExample(_key('note-reaction-drink_together-example-note')),
            )
            .dy,
      ),
    );
    expect(find.text('하린'), findsNothing);
    expect(inExample(_key('note-reaction-add-example-note')), findsNothing);
    final card = tester.widget<FriendNoteCard>(
      inExample(find.byType(FriendNoteCard)).first,
    );
    expect(card.onOpen, isNull);
    expect(card.onReact, isNull);
    await tester.tap(inExample(find.text('탈리스커 10년')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(inExample(find.byType(FriendNoteCard)), findsOneWidget);
  });

  testWidgets('the example moves on by itself to the recommendation card, '
      'like the first screen', (tester) async {
    await _pumpTab(tester, FakeFriends(<Friend>[]));
    expect(find.text('혼자 알기 아까운 술이라면'), findsWidgets);
    final slides = _key('friends-onboarding-slides');
    expect(
      find.descendant(of: slides, matching: _key('friends-example-card')),
      findsNothing,
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    final card = find.descendant(
      of: slides,
      matching: _key('friends-example-card'),
    );
    expect(card, findsOneWidget);
    expect(
      find.descendant(
        of: card,
        // The card keeps its words whole across lines.
        matching: find.textContaining('괜찮잖아?'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('아메리칸 오크')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on a card\'s bottle opens that drink; the reactions keep '
      'their own tap and open nothing', (tester) async {
    final opened = <CatalogDrink>[];
    final gateway = FakeFriends()
      ..notes = <FriendNote>[testFriendNote(1, reactions: testReactions())];
    await _pumpTab(tester, gateway, onOpenDrink: opened.add);
    await _tap(tester, _key('note-reaction-add-note-1'));
    await _tap(tester, _key('note-reaction-pick-yummy'));
    expect(opened, isEmpty);
    expect(_key('note-curious-note-1'), findsNothing);
    expect(gateway.done, contains('react:note-1:yummy'));
    await _tap(tester, find.text('라프로익 1년'));
    expect(opened.map((drink) => drink.id), <String>['drink-1']);
    expect(find.byType(FriendsTab), findsOneWidget);
  });

  testWidgets('the feed tabs are set a step smaller than a social title', (
    tester,
  ) async {
    await _pumpFeed(tester);
    final tab = tester.widget<Text>(
      find.descendant(
        of: _key('feed-tab-friends'),
        matching: find.byType(Text),
      ),
    );
    expect(tab.style!.fontSize, lessThan(AppTextStyles.socialTitle.fontSize!));
  });

  testWidgets('the friend line of a card opens that friend\'s notes', (
    tester,
  ) async {
    final gateway =
        FakeFriends(<Friend>[
            const Friend(id: 'f1', name: '도윤'),
            const Friend(id: 'f2', name: '하린'),
          ])
          ..notes = <FriendNote>[
            testFriendNote(
              2,
              friend: const Friend(id: 'f2', name: '하린'),
            ),
            testFriendNote(1),
          ];
    await _pumpTab(tester, gateway);
    await _tap(tester, _key('note-friend-open-note-2'));
    expect(_key('friend-notes'), findsOneWidget);
    expect(find.text('하린'), findsWidgets);
    expect(gateway.done.last, startsWith('feed:f2:'));
    // Only that friend's notes, and no further friend line opens.
    expect(_key('note-note-2'), findsOneWidget);
    expect(_key('note-note-1'), findsNothing);
  });
}
