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
      child: FriendsTab(gateway: gateway),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('with nobody reacting only the + shows, no chips, no zeros', (
    tester,
  ) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[testFriendNote(1, reactions: testReactions())],
    );
    expect(_key('note-reaction-add-note-1'), findsOneWidget);
    for (final kind in NoteReactionKind.known) {
      expect(_key('note-reaction-${kind.wire}-note-1'), findsNothing);
    }
    expect(find.text('0'), findsNothing);
  });

  testWidgets('the + stays while one reaction is unshown and goes once all '
      'four are shown; a chip still toggles', (tester) async {
    final gateway = FakeFriends()
      ..notes = <FriendNote>[
        testFriendNote(
          1,
          reactions: testReactions(
            null,
            <NoteReactionKind, int>{
              for (final kind in NoteReactionKind.known) kind: 1,
            }..remove(NoteReactionKind.known.last),
          ),
        ),
      ];
    await _pumpTab(tester, gateway);
    expect(_key('note-reaction-add-note-1'), findsOneWidget);
    await tester.tap(_key('note-reaction-add-note-1'));
    await tester.pumpAndSettle();
    await tester.tap(
      _key('note-reaction-pick-${NoteReactionKind.known.last.wire}'),
    );
    await tester.pumpAndSettle();
    for (final kind in NoteReactionKind.known) {
      expect(_key('note-reaction-${kind.wire}-note-1'), findsOneWidget);
    }
    expect(_key('note-reaction-add-note-1'), findsNothing);
    await tester.tap(
      _key('note-reaction-${NoteReactionKind.known.first.wire}-note-1'),
    );
    await tester.pumpAndSettle();
    expect(gateway.done.last, startsWith('react:note-1:'));
  });

  testWidgets('the + opens the four with picture and name, and a pick '
      'reacts and closes it', (tester) async {
    final gateway = FakeFriends()
      ..notes = <FriendNote>[testFriendNote(1, reactions: testReactions())];
    await _pumpTab(tester, gateway);
    await tester.tap(_key('note-reaction-add-note-1'));
    await tester.pumpAndSettle();
    for (final kind in NoteReactionKind.known) {
      final row = _key('note-reaction-pick-${kind.wire}');
      expect(row, findsOneWidget);
      expect(
        find.descendant(
          of: row,
          matching: find.text(FriendsWords.reactionLabel(kind)),
        ),
        findsOneWidget,
      );
      final picture = tester.widget<Image>(
        find.descendant(of: row, matching: find.byType(Image)),
      );
      expect(
        (picture.image as AssetImage).assetName,
        FriendsWords.reactionPicture(kind),
      );
    }
    await tester.tap(_key('note-reaction-pick-yummy'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'react:note-1:yummy');
    expect(_key('note-reaction-pick-yummy'), findsNothing);
    expect(_key('note-reaction-yummy-note-1'), findsOneWidget);
    expect(_key('note-reaction-picture-yummy-note-1'), findsOneWidget);
    expect(_key('note-reaction-cheers-note-1'), findsNothing);
    expect(_key('note-reaction-add-note-1'), findsOneWidget);
  });

  testWidgets('counts show only above 0, and mine is marked', (tester) async {
    await _pumpTab(
      tester,
      FakeFriends()
        ..notes = <FriendNote>[
          testFriendNote(
            1,
            reactions: testReactions(
              null,
              <NoteReactionKind, int>{NoteReactionKind.yummy: 2},
              <NoteReactionKind>{NoteReactionKind.yummy},
            ),
          ),
        ],
    );
    expect(find.text('2'), findsOneWidget);
    expect(_key('note-reaction-count-cheers-note-1'), findsNothing);
    expect(
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: _key('note-reaction-yummy-note-1'),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .selected,
      isTrue,
    );
  });

  testWidgets('a tap sets a reaction, takes the server\'s state, and a second '
      'tap clears it', (tester) async {
    final gateway = FakeFriends()
      ..notes = <FriendNote>[testFriendNote(1, reactions: testReactions())];
    await _pumpTab(tester, gateway);
    await tester.tap(_key('note-reaction-add-note-1'));
    await tester.pumpAndSettle();
    await tester.tap(_key('note-reaction-pick-cheers'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'react:note-1:cheers');
    expect(
      tester.widget<Text>(_key('note-reaction-count-cheers-note-1')).data,
      '1',
    );
    await tester.tap(_key('note-reaction-cheers-note-1'));
    await tester.pumpAndSettle();
    expect(_key('note-reaction-count-cheers-note-1'), findsNothing);
  });

  testWidgets('a refused reaction is put back and said', (tester) async {
    final gateway = FakeFriends()
      ..reactFailure = const FriendsGatewayException(code: 'x')
      ..notes = <FriendNote>[
        testFriendNote(
          1,
          reactions: testReactions(null, <NoteReactionKind, int>{
            NoteReactionKind.tried: 1,
          }),
        ),
      ];
    await _pumpTab(tester, gateway);
    await tester.tap(_key('note-reaction-add-note-1'));
    await tester.pumpAndSettle();
    await tester.tap(_key('note-reaction-pick-cheers'));
    await tester.pumpAndSettle();
    expect(_key('note-reaction-count-cheers-note-1'), findsNothing);
    expect(find.text(FriendsWords.actionFailed), findsOneWidget);
  });

  testWidgets('a note without reactions (not reactable) shows no row', (
    tester,
  ) async {
    await _pumpTab(
      tester,
      FakeFriends()..notes = <FriendNote>[testFriendNote(1)],
    );
    expect(_key('note-reaction-cheers-note-1'), findsNothing);
    expect(_key('note-reaction-add-note-1'), findsNothing);
  });

  test('NoteReaction state round trips', () {
    final one = NoteReaction.fromJson(const <String, Object?>{
      'kind': 'cheers',
      'count': 2,
      'mine': true,
    });
    expect(one.kind, NoteReactionKind.cheers);
    expect(one.mine, isTrue);
  });
}
