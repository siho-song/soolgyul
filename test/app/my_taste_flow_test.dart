import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/my_taste/data/my_taste_words.dart';
import 'package:soolgyul/src/navigation/app_route.dart';

import '../support/app_test_harness.dart';
import '../support/my_tastes.dart';

// 홈 → 결이의 관찰 일지 → 기록하기, and back.

final _banner = find.byKey(const ValueKey<String>('home-gyeol-banner'));

void main() {
  testWidgets('the banner opens the taste under its title, the way back leads '
      'home, and 기록하기 starts a record', (tester) async {
    useTestViewport(tester);
    openAppAtDebugRoute(AppRoute.home);
    final gateway = FakeMyTasteGateway(myTaste());
    await tester.pumpWidget(
      App(
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        myTasteGateway: gateway,
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.loads, 0, reason: 'only the page asks for the taste');

    await tester.tap(_banner);
    await tester.pumpAndSettle();
    expect(find.text('셰리파'), findsOneWidget);
    expect(find.text(MyTasteWords.pageTitle), findsOneWidget);
    // A page over home: no tab bar under it.
    expect(find.text('내 정보'), findsNothing);

    await tester.tap(find.byTooltip('이전 화면으로 이동'));
    await tester.pumpAndSettle();
    expect(_banner, findsOneWidget);

    await tester.tap(_banner);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        ValueKey<String>('taste-kind:${DrinkType.koreanTraditional.key}'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('my-taste-record')));
    await tester.pumpAndSettle();
    expect(find.text(MyTasteWords.pageTitle), findsNothing);
    expect(find.byType(EditableText), findsOneWidget);
  });
}
