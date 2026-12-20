import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/widgets/app_glass.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';
import 'package:soolgyul/src/widgets/app_icon_button.dart';
import 'package:soolgyul/src/widgets/app_top_bar.dart';

void main() {
  testWidgets('only a header\'s buttons are glass; a button elsewhere, such as '
      'the one a term\'s popup holds, is drawn plain', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              AppTopBar.back(onPressed: () {}, title: '설정'),
              AppIconButton(
                key: const ValueKey<String>('plain'),
                onPressed: () {},
                tooltip: '저장',
                icon: AppIconAsset.close,
              ),
            ],
          ),
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(AppTopBar),
        matching: find.byType(AppGlass),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('plain')),
        matching: find.byType(AppGlass),
      ),
      findsNothing,
    );
  });
}
