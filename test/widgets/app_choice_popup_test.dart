import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/widgets/app_choice_popup.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext context) action,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => action(context),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  testWidgets('a pill gives its value and closes the popup', (tester) async {
    String? got;
    await open(tester, (context) async {
      got = await showAppChoices<String>(
        context,
        title: '민수',
        choices: const <AppChoice<String>>[
          AppChoice<String>(label: '신고하기', value: 'report'),
          AppChoice<String>(label: '내보내기', value: 'remove', destructive: true),
        ],
      );
    });
    expect(find.text('민수'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('choice-신고하기')));
    await tester.pumpAndSettle();
    expect(got, 'report');
    expect(find.text('취소'), findsNothing);
  });

  testWidgets('the title is as large as the pills and the page is not '
      'blurred', (tester) async {
    await open(tester, (context) async {
      await showAppConfirm(
        context,
        title: '도윤님을 내보낼까요?',
        confirmLabel: '내보내기',
        destructive: true,
      );
    });
    expect(
      tester.widget<Text>(find.text('도윤님을 내보낼까요?')).style?.fontSize,
      tester.widget<Text>(find.text('내보내기')).style?.fontSize,
    );
    // Only the panel itself blurs what lies behind it.
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('취소 gives null', (tester) async {
    String? got = 'unset';
    await open(tester, (context) async {
      got = await showAppChoices<String>(
        context,
        choices: const <AppChoice<String>>[
          AppChoice<String>(label: '하나', value: 'one'),
        ],
      );
    });
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(got, isNull);
  });

  testWidgets('a destructive pill is in the danger colour', (tester) async {
    await open(tester, (context) async {
      await showAppChoices<String>(
        context,
        choices: const <AppChoice<String>>[
          AppChoice<String>(label: '내보내기', value: 'remove', destructive: true),
          AppChoice<String>(label: '보기', value: 'view'),
        ],
      );
    });
    expect(
      tester.widget<Text>(find.text('내보내기')).style?.color,
      AppColors.socialDanger,
    );
    expect(
      tester.widget<Text>(find.text('보기')).style?.color,
      AppColors.textPrimary,
    );
  });

  testWidgets('the chosen option carries a check', (tester) async {
    await open(tester, (context) async {
      await showAppChoices<int>(
        context,
        message: '한 줄',
        choices: const <AppChoice<int>>[
          AppChoice<int>(label: '둘', value: 2, selected: true),
          AppChoice<int>(label: '셋', value: 3),
        ],
      );
    });
    expect(find.text('한 줄'), findsOneWidget);
    Finder check(String label) => find.descendant(
      of: find.byKey(ValueKey<String>('choice-$label')),
      matching: find.byType(Positioned),
    );
    expect(check('둘'), findsOneWidget);
    expect(check('셋'), findsNothing);
  });

  testWidgets('a confirm gives true on the action and false on 취소', (
    tester,
  ) async {
    bool? got;
    await open(tester, (context) async {
      got = await showAppConfirm(
        context,
        title: '내보낼까요?',
        message: '되돌릴 수 없어요',
        confirmLabel: '내보내기',
        destructive: true,
      );
    });
    expect(find.text('되돌릴 수 없어요'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('confirm-action')));
    await tester.pumpAndSettle();
    expect(got, isTrue);

    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(got, isFalse);
  });
}
