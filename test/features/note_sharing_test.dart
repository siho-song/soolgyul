import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/note_sharing.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

bool _switchOn(WidgetTester tester) => tester
    .widget<Switch>(
      find.descendant(
        of: _key('note-sharing-switch'),
        matching: find.byType(Switch),
      ),
    )
    .value;

void main() {
  Future<void> openAsk(WidgetTester tester, FakeFriends gateway) async {
    await pumpTestScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => askNoteSharing(context, gateway, recordId: 'rec-1'),
          child: const Text('열기'),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  testWidgets('the ask says what friends see; yes shows this record and the '
      'next ones', (tester) async {
    final gateway = FakeFriends();
    await openAsk(tester, gateway);
    expect(find.text(FriendsWords.sharingTitle), findsOneWidget);
    expect(find.text(FriendsWords.sharingBody), findsOneWidget);
    await tester.tap(_key('sharing-yes'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'sharing:true:rec-1:true');
    expect(gateway.shareNew, isTrue);
    expect(gateway.records['rec-1'], isTrue);
  });

  testWidgets('no keeps both to myself', (tester) async {
    final gateway = FakeFriends();
    await openAsk(tester, gateway);
    await tester.tap(_key('sharing-no'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'sharing:false:rec-1:false');
    expect(gateway.shareNew, isFalse);
  });

  testWidgets('a record\'s row reads its switch and flips it', (tester) async {
    final gateway = FakeFriends()..records['rec-1'] = true;
    await pumpTestScreen(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: NoteSharingRow(gateway: gateway, recordId: 'rec-1'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_switchOn(tester), isTrue);
    await tester.tap(_key('note-sharing-switch'));
    await tester.pumpAndSettle();
    expect(gateway.done.last, 'sharing:null:rec-1:false');
    expect(_switchOn(tester), isFalse);
  });
}
