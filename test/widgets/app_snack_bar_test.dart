import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/widgets/app_snack_bar.dart';

void main() {
  testWidgets('a notice with 실행 취소 goes down on its own', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppSnackBar(
                context,
                '내 술 저장고에서 뺐어요.',
                actionLabel: '실행 취소',
                onAction: () {},
              ),
              child: const Text('빼기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('빼기'));
    await tester.pumpAndSettle();
    expect(find.text('실행 취소'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('내 술 저장고에서 뺐어요.'), findsNothing);
  });
}
