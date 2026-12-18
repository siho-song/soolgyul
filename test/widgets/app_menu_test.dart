import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/widgets/app_button.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';
import 'package:soolgyul/src/widgets/app_menu.dart';
import 'package:soolgyul/src/widgets/app_top_bar.dart';

void main() {
  const moreKey = ValueKey<String>('more');

  Future<List<String?>> pumpMenu(WidgetTester tester) async {
    final chosen = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Builder(
                builder: (context) => AppTopBarIconAction(
                  key: moreKey,
                  icon: AppIconAsset.more,
                  tooltip: '더 보기',
                  onPressed: () async => chosen.add(
                    await showAppMenu<String>(
                      context,
                      anchor: anchorRectOf(context),
                      items: const <AppMenuItem<String>>[
                        AppMenuItem(label: '수정', value: 'edit'),
                        AppMenuItem(
                          label: '삭제',
                          value: 'delete',
                          destructive: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return chosen;
  }

  testWidgets('the menu drops under its button, right edges aligned', (
    tester,
  ) async {
    await pumpMenu(tester);
    final button = tester.getRect(find.byKey(moreKey));
    await tester.tap(find.byKey(moreKey));
    await tester.pumpAndSettle();
    final row = tester.getRect(find.byKey(const ValueKey('choice-수정')));
    expect(row.top, greaterThan(button.bottom));
    expect(row.right, closeTo(button.right, 1));
    final order = tester.getCenter(find.byKey(const ValueKey('choice-삭제')));
    expect(order.dy, greaterThan(row.center.dy));
  });

  testWidgets('a destructive row is red, and a tap gives its value', (
    tester,
  ) async {
    final chosen = await pumpMenu(tester);
    await tester.tap(find.byKey(moreKey));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.text('삭제')).style?.color,
      AppColors.socialDanger,
    );
    expect(
      tester.widget<Text>(find.text('수정')).style?.color,
      AppColors.textPrimary,
    );
    await tester.tap(find.byKey(const ValueKey('choice-삭제')));
    await tester.pumpAndSettle();
    expect(chosen, <String?>['delete']);
    expect(find.text('삭제'), findsNothing);
  });

  testWidgets('a tap outside closes it with no value', (tester) async {
    final chosen = await pumpMenu(tester);
    await tester.tap(find.byKey(moreKey));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 400));
    await tester.pumpAndSettle();
    expect(chosen, <String?>[null]);
    expect(find.text('수정'), findsNothing);
  });

  testWidgets('a button is flat: it taps, not when disabled, and is no glass', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              AppButton(label: '저장', onPressed: () => taps++),
              const AppButton(label: '막힘', onPressed: null),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('저장'));
    await tester.tap(find.text('막힘'));
    expect(taps, 1);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
