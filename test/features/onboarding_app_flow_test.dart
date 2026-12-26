import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/format/dates.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/onboarding_layout.dart';
import 'package:soolgyul/src/features/taste_card/presentation/web_found_drinks_screen.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/widgets/app_brand_logo.dart';
import 'package:soolgyul/src/widgets/app_top_bar.dart';

import '../support/app_test_harness.dart';
import '../support/design_taste_card.dart';
import '../support/test_catalog.dart';

/// Picks the fixture dry white wine from the local catalog list.
Future<void> enterFirstDrink(WidgetTester tester) async {
  await startOnboarding(tester);
  await tester.enterText(find.byType(TextFormField), '테스트 드라이');
  await pumpCatalogSearch(tester);
  await tester.tap(find.text('테스트 드라이 화이트 와인'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('네, 맞아요'));
  await tester.pumpAndSettle();
}

Future<void> answerRevisit(WidgetTester tester, String answerKey) async {
  await tapSensoryOption(tester, answerKey);
  // The header's 건너뛰기 (revisit:unsure) moves on by itself.
  if (answerKey != 'revisit:unsure') {
    await tapSensoryOption(tester, 'sensory-next');
  }
}

void main() {
  testWidgets('welcome remains usable with large system text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await pumpAppAtRoute(
      tester,
      AppRoute.onboardingWelcome,
      const Size(411, 891),
    );

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey<String>('onboarding-welcome-start')),
      findsOneWidget,
    );

    await startOnboarding(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('기준이 될 술을 골라 주세요'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
  });

  testWidgets('the native welcome shows no business details', (tester) async {
    await pumpAppAtRoute(tester, AppRoute.onboardingWelcome);

    expect(find.text('이미 계정이 있어요'), findsOneWidget);
    expect(find.textContaining('사업자등록번호'), findsNothing);
  });

  testWidgets('the web starts with the unified onboarding welcome screen', (
    tester,
  ) async {
    await tester.pumpWidget(const App(isWeb: true));

    expect(find.byType(AppBrandLogo), findsOneWidget);
    expect(
      tester.getCenter(find.byType(AppBrandLogo)).dx,
      tester.getCenter(find.byType(AppTopBar)).dx,
    );
    // The web has no account to log in to.
    expect(find.text('이미 계정이 있어요'), findsNothing);
    expect(find.text('기준이 될 술을 골라 주세요'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.textContaining('사업자등록번호'), findsNothing);

    await startOnboarding(tester);
    expect(find.text('기준이 될 술을 골라 주세요'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '스모키');
    await pumpCatalogSearch(tester);
    expect(find.textContaining('19세 이상'), findsNothing);
    expect(find.text('그 한 잔, 또 마시고 싶나요?'), findsNothing);
  });

  testWidgets('a signed-in session on home stays on home', (tester) async {
    final homeGateway = FakeSocialAuthGateway();
    addTearDown(homeGateway.close);
    await pumpAppAtRoute(
      tester,
      AppRoute.home,
      defaultAppTestViewport,
      homeGateway,
    );

    homeGateway.emit(SocialAuthSessionEvent.signedIn);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('home-find-copy')),
      findsOneWidget,
    );
    expect(find.text('술결에서 어떻게 불러드릴까요?'), findsNothing);
  });

  testWidgets('starts with the drink and asks the revisit judgment about it', (
    tester,
  ) async {
    await tester.pumpWidget(
      App(
        isWeb: true,
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        catalogSearchGateway: const TestCatalogGateway(),
        tasteCardGateway: _FakeTasteCardGateway(),
      ),
    );

    await startOnboarding(tester);
    expect(find.text('기준이 될 술을 골라 주세요'), findsOneWidget);
    expect(find.text('건너뛸게요'), findsNothing);

    await tester.enterText(find.byType(TextFormField), '스모키');
    await pumpCatalogSearch(tester);
    final firstDrinkResult = find.ancestor(
      of: find.text('테스트 스모키 위스키'),
      matching: find.byType(InkWell),
    );
    await tester.ensureVisible(firstDrinkResult);
    await tester.tapAt(
      tester.getTopLeft(firstDrinkResult) + const Offset(24, 12),
    );
    await tester.pumpAndSettle();

    expect(find.text('재음용 의사'), findsOneWidget);

    await answerRevisit(tester, 'revisit:wantAgain');
    await completeSensoryQuestionsWithOneAnswer(tester);
    // No photo or note page: what was found follows the last question.
    expect(find.byType(WebFoundDrinksScreen), findsOneWidget);
  });

  testWidgets('a whisky\'s aromas, its gauges and what the review marks as a '
      'burden reach the server card', (tester) async {
    final tasteGateway = _FakeTasteCardGateway();
    await tester.pumpWidget(
      App(
        isWeb: true,
        tasteCardGateway: tasteGateway,
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        catalogSearchGateway: const TestCatalogGateway(),
      ),
    );

    await startOnboarding(tester);
    await tester.enterText(find.byType(TextFormField), '스모키');
    await pumpCatalogSearch(tester);
    await tester.tap(find.text('테스트 스모키 위스키'));
    await tester.pumpAndSettle();

    await answerRevisit(tester, 'revisit:wantAgain');
    expect(find.text('어떤 향이 났나요?'), findsOneWidget);
    // The aroma question has no search: the menu stands under it.
    expect(find.byKey(const ValueKey('aroma-search:open')), findsNothing);
    expect(find.text('더 세부적인 향을 찾고 싶으신가요?'), findsNothing);
    await tapSensoryOption(tester, 'aroma:nose:smoke');
    expect(find.byKey(const ValueKey('aroma:nose:smoke:turn')), findsOneWidget);
    await tapSensoryOption(tester, 'sensory-next');
    // A whisky is asked its peat, not its acidity.
    expect(find.byKey(const ValueKey('gauge:acidity:1')), findsNothing);
    await tapSensoryOption(tester, 'gauge:peat:5');
    await tapSensoryOption(tester, 'sensory-next');
    // The finish has a page of its own.
    expect(find.text('여운은 어땠나요?'), findsOneWidget);
    await tapSensoryOption(tester, 'sensory-next');
    await tapSensoryOption(tester, 'review:level:peat');
    expect(tasteGateway.createRequests, isEmpty);
    await tapSensoryOption(tester, 'sensory-next');

    expect(tasteGateway.createRequests, hasLength(1));
    expect(
      tasteGateway.createRequests.single.answers.expand(
        (answer) => answer.selectedOptionKeys,
      ),
      [
        'revisit:wantAgain',
        'aroma:nose:smoke:liked',
        // Every gauge left untouched is sent at the middle step it starts on.
        'level:sweetness:3:liked',
        'level:body:3:liked',
        'level:spice:3:liked',
        'level:peat:5:disliked',
        'level:finish_length:3:liked',
        'level:finish_character:3:liked',
      ],
    );
    expect(find.byType(WebFoundDrinksScreen), findsOneWidget);
  });

  testWidgets('the web ends the first record with what it found and a '
      'button that says what the app keeps; nothing is saved', (tester) async {
    final tasteGateway = _FakeTasteCardGateway();
    await tester.pumpWidget(
      App(
        isWeb: true,
        tasteCardGateway: tasteGateway,
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        catalogSearchGateway: const TestCatalogGateway(),
      ),
    );

    await enterFirstDrink(tester);
    await answerRevisit(tester, 'revisit:unsure');
    await completeSensoryQuestionsWithOneAnswer(tester);

    expect(tasteGateway.createRequests, hasLength(1));
    expect(tasteGateway.createRequests.single.anonymousSessionId, isNotNull);
    expect(find.text('홈으로'), findsNothing);
    expect(find.text('Google로 계속하기'), findsNothing);
    // The web keeps its header: no X, no 수정 or 삭제.
    expect(
      find.byKey(const ValueKey<String>('app-top-bar-close')),
      findsNothing,
    );

    final keep = find.byKey(const ValueKey<String>('keep-record-button'));
    expect(
      tester.getBottomLeft(keep).dy,
      lessThanOrEqualTo(tester.view.physicalSize.height),
    );
    await tester.tap(keep);
    await tester.pumpAndSettle();
    expect(find.text('이제 술 고를 때마다\n결이에게 물어보세요!'), findsOneWidget);
    expect(find.text('술결 앱에서 계속하기'), findsOneWidget);
    await tester.tap(find.text('조금 더 볼게요'));
    await tester.pumpAndSettle();
    expect(keep, findsOneWidget);
    expect(tasteGateway.conversionRequests, isEmpty);
  });

  testWidgets('the texture a web visitor chooses on the first question goes '
      'with the card\'s request', (tester) async {
    final tasteGateway = _FakeTasteCardGateway();
    await tester.pumpWidget(
      App(
        isWeb: true,
        tasteCardGateway: tasteGateway,
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        catalogSearchGateway: const TestCatalogGateway(),
      ),
    );

    await enterFirstDrink(tester);
    final medium = find.byKey(
      const ValueKey<String>(
        'taste-card-note-option-appearance_texture-medium',
      ),
    );
    await tester.ensureVisible(medium);
    await tester.tap(medium);
    await tester.pump();
    await answerRevisit(tester, 'revisit:wantAgain');
    await completeSensoryQuestionsWithOneAnswer(tester);

    expect(tasteGateway.createRequests.single.look?.toJson(), {
      'appearance_texture': 'medium',
    });
  });

  testWidgets('a web visitor past the limit is told when a card may be made '
      'again and led to the app, with no 다시 시도', (tester) async {
    final retryAt = DateTime.now().add(const Duration(hours: 3));
    final tasteGateway = _FakeTasteCardGateway()
      ..createRefusal = 'anonymous_generation_limit_reached'
      ..createRetryAt = retryAt;
    await tester.pumpWidget(
      App(
        isWeb: true,
        tasteCardGateway: tasteGateway,
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        catalogSearchGateway: const TestCatalogGateway(),
      ),
    );

    await enterFirstDrink(tester);
    await answerRevisit(tester, 'revisit:unsure');
    await completeSensoryQuestionsWithOneAnswer(tester);

    expect(find.text('지금은 카드를 더 만들 수 없어요'), findsOneWidget);
    expect(
      find.text(
        '${formatKoreanMoment(retryAt, DateTime.now())}부터 다시 만들 수 있어요.',
      ),
      findsOneWidget,
    );
    expect(find.text('술결 앱에서는 계속 기록하고\n카드를 모아둘 수 있어요.'), findsOneWidget);
    expect(find.text('다시 시도'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('taste-card-limit-open-app')),
      findsOneWidget,
    );
    expect(find.text('앱에서 계속하기'), findsOneWidget);
    expect(tasteGateway.createRequests, hasLength(1));
  });

  group('onboarding step scaffold', () {
    testWidgets('a long page of options keeps 다음 on screen without scrolling', (
      tester,
    ) async {
      await pumpTestScreen(
        tester,
        OnboardingStepScaffold(
          title: '어떤 향이 났나요?',
          description: '한 번 터치 좋아요',
          childrenBuilder: (context, layout) => <Widget>[
            for (var i = 0; i < 30; i++)
              SizedBox(height: 56, child: Text('선택지 $i')),
          ],
          primaryAction: OnboardingStepAction(label: '다음', onPressed: () {}),
        ),
        viewport: const Size(390, 844),
      );

      final next = tester.getRect(find.text('다음'));
      expect(next.bottom, lessThanOrEqualTo(844));
      expect(find.text('선택지 29').hitTestable(), findsNothing);
    });
  });
}

final class _FakeTasteCardGateway implements TasteCardGateway {
  @override
  Future<void> deleteOwnedResult(String resultId) => throw UnimplementedError();

  bool authenticated = false;
  final List<CreateTasteCardResultRequest> createRequests =
      <CreateTasteCardResultRequest>[];
  final List<AnonymousTasteCardConversionRequest> conversionRequests =
      <AnonymousTasteCardConversionRequest>[];
  final List<String> detailRequests = <String>[];

  late final TasteCardResult anonymousResult = TasteCardResult(
    resultId: '20000000-0000-4000-8000-000000000001',
    snapshotRef: designTasteCard.snapshotRef,
    ownership: TasteCardOwnership.anonymous,
    viewData: designTasteCard,
    pendingConversion: TasteCardPendingConversion(
      anonymousSessionId: 'anonymous-session-one',
      resultId: '20000000-0000-4000-8000-000000000001',
      snapshotRef: designTasteCard.snapshotRef,
      conversionToken: 'opaque-token',
    ),
  );

  @override
  bool get isAuthenticated => authenticated;

  @override
  Future<TasteCardCreateOutcome> create(
    CreateTasteCardResultRequest request,
  ) async {
    createRequests.add(request);
    if (createRefusal case final code?) {
      throw TasteCardGatewayException(
        TasteCardGatewayOperation.create,
        code: code,
        retryAt: createRetryAt,
      );
    }
    return TasteCardFinalOutcome(anonymousResult);
  }

  /// The error code every create is refused with; null makes the card.
  String? createRefusal;

  /// When the refusal says a card may be made again.
  DateTime? createRetryAt;

  @override
  Future<TasteCardResult> convert(
    AnonymousTasteCardConversionRequest request,
  ) async {
    conversionRequests.add(request);
    return TasteCardResult(
      resultId: anonymousResult.resultId,
      snapshotRef: anonymousResult.snapshotRef,
      ownership: TasteCardOwnership.saved,
      viewData: anonymousResult.viewData,
    );
  }

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) async {
    detailRequests.add(resultId);
    return TasteCardResult(
      resultId: resultId,
      snapshotRef: anonymousResult.snapshotRef,
      ownership: TasteCardOwnership.saved,
      viewData: anonymousResult.viewData,
    );
  }
}
