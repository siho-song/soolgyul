import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/contract/api.g.dart' show NoteOrigin;
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/friend_note_card.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

FriendNote _note({String? place, NoteOrigin? origin, DateTime? recordedAt}) =>
    testFriendNote(
      1,
      place: place,
      placeShort: place,
      origin: origin,
      recordedAt: recordedAt ?? DateTime.now(),
      drink: testContractDrink('d1', '탈리스커 10년', nameEn: 'Talisker 10'),
    );

Future<void> _pumpCard(WidgetTester tester, FriendNote note) async {
  await pumpTestScreen(
    tester,
    SingleChildScrollView(
      child: FriendNoteCard(note: note, onOpen: () {}),
    ),
  );
}

void main() {
  test('the recorded day: today, N days ago, this year, an earlier year', () {
    final now = DateTime(2026, 12, 17, 15);
    String day(DateTime at) => FriendsWords.recordedDay(at, now);
    expect(day(DateTime(2026, 12, 17, 1)), '오늘');
    expect(day(DateTime(2026, 12, 16, 23)), '1일 전');
    expect(day(DateTime(2026, 12, 11)), '6일 전');
    expect(day(DateTime(2026, 12, 10)), '12월 10일');
    expect(day(DateTime(2026, 3, 5)), '3월 5일');
    expect(day(DateTime(2025, 12, 3)), '2025년 12월 3일');
  });

  testWidgets('the card has no revisit, no English name and no origin row; '
      'the place sits under kind · strength', (tester) async {
    await _pumpCard(
      tester,
      _note(
        place: '영국 스카이섬',
        origin: const NoteOrigin(label: '증류소', value: '탈리스커'),
      ),
    );
    expect(_key('note-revisit-note-1'), findsNothing);
    expect(find.text('꼭 다시 마시고 싶어요'), findsNothing);
    expect(find.text('Talisker 10'), findsNothing);
    expect(find.text('증류소'), findsNothing);
    expect(find.text('영국 스카이섬'), findsOneWidget);
    expect(
      tester.getTopLeft(_key('note-place-note-1')).dy,
      greaterThan(tester.getTopLeft(_key('note-meta-note-1')).dy),
    );
  });

  testWidgets('the card hides the place line when there is no place', (
    tester,
  ) async {
    await _pumpCard(tester, _note());
    expect(_key('note-place-note-1'), findsNothing);
  });

  testWidgets('the day sits left-aligned after the reactions on the card', (
    tester,
  ) async {
    await _pumpCard(tester, _note());
    final day = _key('note-recorded-note-1');
    expect(find.text('오늘'), findsOneWidget);
    expect(
      tester.getTopLeft(day).dy,
      greaterThanOrEqualTo(
        tester.getBottomLeft(_key('note-reactions-note-1')).dy,
      ),
    );
    expect(
      tester.getTopLeft(day).dx,
      tester.getTopLeft(_key('note-friend-note-1')).dx,
    );
  });
}
