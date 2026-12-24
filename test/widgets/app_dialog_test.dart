import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/profile/presentation/account_deleting_dialog.dart';
import 'package:soolgyul/src/features/profile/presentation/legal_document_link.dart';
import 'package:soolgyul/src/features/profile/presentation/policy_update_dialog.dart';
import 'package:soolgyul/src/features/profile/presentation/profile_screens.dart';
import 'package:soolgyul/src/features/taste_card/presentation/widgets/record_delete_dialog.dart';
import 'package:soolgyul/src/widgets/app_button.dart';
import 'package:soolgyul/src/widgets/app_dialog.dart';

// A popup is the app's own card on every phone.

const _stay = ValueKey<String>('stay');
const _go = ValueKey<String>('go');

/// A page whose button opens a two-button popup and keeps its answer.
Future<List<bool?>> _pumpAsker(WidgetTester tester) async {
  final answers = <bool?>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(
              await showAppDialog<bool>(
                context: context,
                builder: (context) => AppDialogBody(
                  title: '로그아웃 확인',
                  body: '로그인 상태가 해제돼요.',
                  actions: <Widget>[
                    AppButton(
                      key: _stay,
                      label: '취소',
                      variant: AppButtonVariant.neutral,
                      size: AppButtonSize.popup,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                    AppButton(
                      key: _go,
                      label: '확인',
                      size: AppButtonSize.popup,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ],
                ),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ),
  );
  return answers;
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

final _phones = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

void main() {
  testWidgets(
    'a popup is the app\'s own card with its words centred and its two '
    'buttons side by side, the way back first',
    (tester) async {
      final answers = await _pumpAsker(tester);
      await _open(tester);

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('로그아웃 확인'), findsOneWidget);
      expect(find.text('로그인 상태가 해제돼요.'), findsOneWidget);
      final middle = tester.getCenter(find.byType(AppDialogBody)).dx;
      expect(tester.getCenter(find.text('로그아웃 확인')).dx, closeTo(middle, 1));
      expect(
        tester.getCenter(find.byKey(_stay)).dx,
        lessThan(tester.getCenter(find.byKey(_go)).dx),
      );

      await tester.tap(find.byKey(_go));
      await tester.pumpAndSettle();
      await _open(tester);
      await tester.tap(find.byKey(_stay));
      await tester.pumpAndSettle();
      expect(answers, [true, false]);
    },
    variant: _phones,
  );

  testWidgets('a busy button turns and the one beside it is off, as on the '
      'card deleted from its popup', (tester) async {
    final deleting = Completer<void>();
    var deletes = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppDialog<void>(
              context: context,
              builder: (_) => RecordDeleteDialog(
                onDelete: () {
                  deletes++;
                  return deleting.future;
                },
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await _open(tester);
    const cancel = ValueKey<String>('record-delete-cancel');
    const confirm = ValueKey<String>('record-delete-confirm');
    AppButton button(Key key) => tester.widget<AppButton>(find.byKey(key));
    // Deleting is the one action drawn in red.
    expect(button(confirm).variant, AppButtonVariant.destructive);
    expect(button(cancel).variant, AppButtonVariant.neutral);

    await tester.tap(find.byKey(confirm));
    await tester.pump();
    expect(button(confirm).isLoading, isTrue);
    expect(button(cancel).isDisabled, isTrue);
    await tester.tap(find.byKey(confirm), warnIfMissed: false);
    await tester.pump();
    expect(deletes, 1);

    deleting.complete();
    await tester.pumpAndSettle();
    expect(find.byType(RecordDeleteDialog), findsNothing);
  }, variant: _phones);

  testWidgets('a screen that asks through a popup works the same on both '
      'phones: signing out', (tester) async {
    var signOuts = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: PolicyScreen(onSignOut: () async => signOuts++)),
      ),
    );
    final row = find.byKey(const ValueKey<String>('policy-sign-out'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('로그아웃 확인'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('policy-sign-out-confirm')),
    );
    await tester.pumpAndSettle();
    expect(signOuts, 1);
  }, variant: _phones);

  testWidgets('a notice with one button must be answered', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppDialog<void>(
              context: context,
              dismissible: false,
              builder: (_) => const AccountDeletingDialog(),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await _open(tester);
    expect(find.byType(AppDialogBody), findsOneWidget);
    expect(find.text('계정을 삭제하고 있어요'), findsOneWidget);
    // It must be answered: a tap outside leaves it up.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialogBody), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('account-deleting-confirm')));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialogBody), findsNothing);
  }, variant: _phones);

  testWidgets('the terms popup links its documents under the sentence', (
    tester,
  ) async {
    final opened = <LegalDocument>[];
    final answers = <bool?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(
              await showAppDialog<bool>(
                context: context,
                dismissible: false,
                builder: (_) => PolicyUpdateDialog(
                  changes: null,
                  onAgree: () async {},
                  onOpenDocument: opened.add,
                ),
              ),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await _open(tester);
    expect(find.text('약관이 바뀌었어요'), findsOneWidget);
    expect(find.textContaining('서비스 이용약관과 개인정보 처리방침이 바뀌었어요.'), findsOneWidget);

    await tester.tap(find.text('서비스 이용약관 보기'));
    await tester.tap(find.text('개인정보 처리방침 보기'));
    await tester.pumpAndSettle();
    expect(opened, <LegalDocument>[LegalDocument.terms, LegalDocument.privacy]);

    await tester.tap(find.byKey(const ValueKey('policy-update-agree')));
    await tester.pumpAndSettle();
    expect(answers, <bool?>[true]);
  }, variant: _phones);
}
