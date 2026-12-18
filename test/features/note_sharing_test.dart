import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/social_ui.dart';
import 'package:soolgyul/src/widgets/app_glass.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/befriend_sheet.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/note_sharing.dart';

import '../support/app_test_harness.dart';
import '../support/fake_social.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

/// Whether the row [id] is the one chosen, as its radio shows it.
bool _chosen(WidgetTester tester, String id) => tester
    .widget<Semantics>(
      find
          .ancestor(
            of: _key('visibility-$id'),
            matching: find.byType(Semantics),
          )
          .first,
    )
    .properties
    .selected!;

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext context) show,
  ) async {
    await pumpTestScreen(
      tester,
      Builder(
        builder: (context) =>
            TextButton(onPressed: () => show(context), child: const Text('열기')),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> openRecord(WidgetTester tester, FakeFriends gateway) => open(
    tester,
    (context) => showRecordVisibility(context, gateway, recordId: 'rec-1'),
  );

  group('공개 범위 of a record', () {
    testWidgets('has the two rows and 확인, and a new record is 나만 보기', (
      tester,
    ) async {
      await openRecord(tester, FakeFriends());
      expect(find.text(FriendsWords.visibilityTitle), findsOneWidget);
      expect(find.text(FriendsWords.visibilityFriends), findsOneWidget);
      expect(find.text('내가 친구 추가한 사람'), findsNothing);
      expect(find.text(FriendsWords.visibilityPrivate), findsOneWidget);
      expect(find.text(FriendsWords.ok), findsOneWidget);
      expect(_chosen(tester, 'friends'), isFalse);
      expect(_chosen(tester, 'private'), isTrue);
    });

    testWidgets('its 확인 is a full-width light sand button, not glass, under '
        'a drag handle and a centred title', (tester) async {
      await openRecord(tester, FakeFriends());
      final confirm = find.byKey(const ValueKey<String>('visibility-confirm'));
      final button = tester.widget<SocialButton>(confirm);
      expect(button.tone, SocialTone.sand);
      expect(
        find.descendant(of: confirm, matching: find.byType(AppGlass)),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString().contains('DragHandle'),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.text(FriendsWords.visibilityTitle)).textAlign,
        TextAlign.center,
      );
    });

    testWidgets('내 친구 then 확인 shows the record to friends', (tester) async {
      final gateway = FakeFriends();
      await openRecord(tester, gateway);
      await tester.tap(_key('visibility-friends'));
      await tester.pump();
      expect(_chosen(tester, 'friends'), isTrue);
      expect(gateway.done, isEmpty);
      await tester.tap(_key('visibility-confirm'));
      await tester.pumpAndSettle();
      expect(gateway.done.last, 'public:rec-1:true');
      expect(gateway.records['rec-1'], isTrue);
      expect(find.text(FriendsWords.visibilityTitle), findsNothing);
    });

    testWidgets('a shown record opens on 내 친구, and 나만 보기 hides it', (
      tester,
    ) async {
      final gateway = FakeFriends()..records['rec-1'] = true;
      await openRecord(tester, gateway);
      expect(_chosen(tester, 'friends'), isTrue);
      await tester.tap(_key('visibility-private'));
      await tester.tap(_key('visibility-confirm'));
      await tester.pumpAndSettle();
      expect(gateway.records['rec-1'], isFalse);
    });

    testWidgets('확인 on what it already was changes nothing', (tester) async {
      final gateway = FakeFriends();
      await openRecord(tester, gateway);
      await tester.tap(_key('visibility-confirm'));
      await tester.pumpAndSettle();
      expect(gateway.done, isEmpty);
    });

    testWidgets('closed without 확인 leaves the record private', (tester) async {
      final gateway = FakeFriends();
      await openRecord(tester, gateway);
      await tester.tap(_key('visibility-friends'));
      await tester.pump();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text(FriendsWords.visibilityTitle), findsNothing);
      expect(gateway.done, isEmpty);
      expect(gateway.records['rec-1'], isNull);
    });
  });

  group('the common bottom sheet', () {
    void expectCommonFrame(WidgetTester tester) {
      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.backgroundColor, AppColors.surfacePrimary);
      expect(sheet.showDragHandle, isTrue);
      expect(
        sheet.shape,
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.sheet),
          ),
        ),
      );
    }

    testWidgets('the befriend sheet reads as asked, in the common frame', (
      tester,
    ) async {
      await open(tester, (context) => showBefriendSheet(context, name: '지우'));
      expect(find.text('지우님을 친구로 추가할까요?'), findsOneWidget);
      expect(find.text('피드에서 서로 마신 술과 기록을 함께 나눌 수 있어요.'), findsOneWidget);
      expect(_key('befriend-sheet'), findsOneWidget);
      expect(_key('befriend-confirm'), findsOneWidget);
      expect(find.text('친구 맺기'), findsOneWidget);
      expect(find.text('닫기'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('지우님을 친구로 추가할까요?')).textAlign,
        TextAlign.center,
      );
      expectCommonFrame(tester);
    });

    testWidgets('공개 범위 is in the same common frame', (tester) async {
      await open(
        tester,
        (context) =>
            showRecordVisibility(context, FakeFriends(), recordId: 'r'),
      );
      expectCommonFrame(tester);
    });
  });
}
