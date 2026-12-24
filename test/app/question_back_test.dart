import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/test_catalog.dart';

AppRouter _router(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow)));

final _revisitPage = find.byKey(const ValueKey('sensory-step:revisit'));
final _nosePage = find.byKey(const ValueKey('sensory-step:nose'));

/// Picks the fixture dry white wine on the drink search and goes on to its
/// questions.
Future<void> _pickDrink(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField), '테스트 드라이');
  await pumpCatalogSearch(tester);
  await tester.tap(find.text('테스트 드라이 화이트 와인'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('네, 맞아요'));
  await tester.pumpAndSettle();
}

/// The web visitor's first record, on its second question.
Future<void> _webOnSecondQuestion(WidgetTester tester) async {
  await tester.pumpWidget(
    App(
      isWeb: true,
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      catalogSearchGateway: const TestCatalogGateway(),
    ),
  );
  await startOnboarding(tester);
  await _pickDrink(tester);
  await tapSensoryOption(tester, 'revisit:wantAgain');
  await tapSensoryOption(tester, 'sensory-next');
  expect(_nosePage, findsOneWidget);
}

/// The browser's back to the page under the one on top.
Future<void> _browserBack(WidgetTester tester) async {
  final router = _router(tester);
  final stack = router.stack;
  await router.setNewRoutePath(AppRoutePath(stack[stack.length - 2]));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the browser back on a question goes back one question, and '
      'from the first to the drink search', (tester) async {
    await _webOnSecondQuestion(tester);

    await _browserBack(tester);
    expect(_router(tester).currentRoute, AppRoute.onboardingQuestions);
    expect(_revisitPage, findsOneWidget);

    await _browserBack(tester);
    expect(_router(tester).currentRoute, AppRoute.onboardingSearch);

    // The wine asked about lies over the search, which comes next.
    final confirm = find.text('찾으시는 와인이 맞나요?');
    expect(confirm, findsOneWidget);
    await _browserBack(tester);
    expect(_router(tester).currentRoute, AppRoute.onboardingSearch);
    expect(confirm, findsNothing);
    expect(find.text('테스트 드라이 화이트 와인'), findsOneWidget);
    await _browserBack(tester);
    expect(_router(tester).currentRoute, AppRoute.onboardingWelcome);
  });

  testWidgets('a first record started again begins with an empty search', (
    tester,
  ) async {
    await _webOnSecondQuestion(tester);
    final back = find.byTooltip('이전 화면으로 이동');
    for (var page = 0; page < 4; page++) {
      await tester.tap(back.first);
      await tester.pumpAndSettle();
    }
    expect(_router(tester).currentRoute, AppRoute.onboardingWelcome);

    await startOnboarding(tester);

    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.controller.text, isEmpty);
    expect(find.text('테스트 드라이 화이트 와인'), findsNothing);
  });

  testWidgets('on the iPhone a swipe from the edge goes back one question', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pumpAppAtRecordEntry(tester);
    await _pickDrink(tester);
    await tapSensoryOption(tester, 'revisit:wantAgain');
    await tapSensoryOption(tester, 'sensory-next');
    expect(_nosePage, findsOneWidget);

    await tester.dragFrom(
      tester.getTopLeft(find.byKey(const ValueKey('edge-swipe-back'))) +
          const Offset(5, 300),
      const Offset(200, 0),
    );
    await tester.pumpAndSettle();

    expect(_router(tester).currentRoute, AppRoute.recordQuestions);
    expect(_revisitPage, findsOneWidget);
    // The first question has no question before it: the page's own swipe
    // leads to the drink search.
    expect(find.byKey(const ValueKey('edge-swipe-back')), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
