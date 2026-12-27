import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/admin/presentation/admin_ad_comparison.dart';

void main() {
  testWidgets(
    'reported costs stay separate by channel, with missing and zero denominators unknown',
    (tester) async {
      final entries = <String, String>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AdminAdComparison(entries: entries),
            ),
          ),
        ),
      );
      Future<void> enter(String field, String input) async {
        await tester.enterText(find.byKey(ValueKey(field)), input);
        await tester.pump();
      }

      expect(find.text('가입당 —'), findsNWidgets(3));
      await enter('메타 웹 광고-지출액(원)', '11,690');
      await enter('메타 웹 광고-가입', '5');
      await enter('메타 웹 광고-설치', '0');
      expect(find.text('가입당 2,338원'), findsOneWidget);
      expect(find.text('설치당 —'), findsNWidgets(3));
      await enter('메타 앱 광고-가입', '3');
      expect(find.text('가입당 —'), findsNWidgets(2));
      await enter('메타 앱 광고-지출액(원)', '-100');
      expect(find.text('정수로 입력'), findsOneWidget);
      await enter('메타 앱 광고-지출액(원)', '0');
      expect(find.text('가입당 0원'), findsOneWidget);
      expect(find.text('가입당 2,338원'), findsOneWidget);
    },
  );
}
