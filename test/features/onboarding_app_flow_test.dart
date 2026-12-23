import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/format/dates.dart';
import 'package:soolgyul/src/features/onboarding/presentation/onboarding_entry_screens.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/onboarding_actions.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/onboarding_layout.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/widgets/app_brand_logo.dart';
import 'package:soolgyul/src/widgets/app_top_bar.dart';
import 'package:soolgyul/src/widgets/business_info_footer.dart';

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
  await tester.ensureVisible(find.text('다음'));
  await tester.tap(find.text('다음'));
  await tester.pumpAndSettle();
}

Future<void> answerRevisit(WidgetTester tester, String answerKey) async {
  await tapSensoryOption(tester, answerKey);
  // The header's SKIP (revisit:unsure) moves on by itself.
  if (answerKey != 'revisit:unsure') {
    await tapSensoryOption(tester, 'sensory-next');
  }
}

ValueKey<String> _welcomeImage(String asset) =>
    ValueKey<String>('onboarding-welcome-image:$asset');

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
    expect(find.text('기준이 될 술 1병만 골라 주세요.'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
  });

  testWidgets('the welcome slides move on every 4 s and come round again', (
    tester,
  ) async {
    expect(OnboardingWelcomeScreen.slideInterval, const Duration(seconds: 4));
    await tester.pumpWidget(const App(isWeb: true));
    expect(find.bySemanticsLabel('1 / 6'), findsOneWidget);

    const short = Duration(milliseconds: 100);
    for (final shown in <String>[
      '2 / 6',
      '3 / 6',
      '4 / 6',
      '5 / 6',
      '6 / 6',
      '1 / 6',
    ]) {
      await tester.pump(OnboardingWelcomeScreen.slideInterval - short);
      expect(find.bySemanticsLabel(shown), findsNothing);
      await tester.pump(short);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(shown), findsOneWidget);
    }
  });

  testWidgets('the welcome has six slides with their lines and pictures', (
    tester,
  ) async {
    const slides = OnboardingWelcomeScreen.slides;
    expect(
      <(String, String)>[for (final slide in slides) (slide.lead, slide.title)],
      <(String, String)>[
        ('사기 전에 검색 한 번', '이 술, 나한테 맞을까?'),
        ('뭘 마실지 고민될 때', '앱 장바구니, 캡처 사진을 올리면\n내 입에 잘 맞는 순서대로'),
        ('이 술, 나랑 맞을까?', '메뉴판이나 라벨을 찍으면\n내 입에 잘 맞는 순서대로'),
        ('마신 술을 기록하면', '좋았던 점, 아쉬웠던 점의 이유까지'),
        ('어려운 술 용어, 검색할 필요 없이', '모르는 단어만 톡 눌러서 확인'),
        ('결과 카드와 함께 완성되는 테이스팅 노트', '그날의 디테일만 더해 한 잔의 기억으로'),
      ],
    );
    expect(slides.first.note, '기준이 될 술 1병만 알려주면\n살 술이 맞을지 바로 확인해 드릴게요');
    expect(slides.skip(1).map((slide) => slide.note), everyElement(isNull));
    expect(
      <String>[for (final slide in slides) slide.asset],
      <String>[
        'assets/images/onboarding/onboarding_preview_search.webp',
        'assets/images/onboarding/onboarding_preview_cart.webp',
        'assets/images/onboarding/onboarding_preview_menu.webp',
        'assets/images/onboarding/onboarding_preview_card.webp',
        'assets/images/onboarding/onboarding_preview_term.webp',
        'assets/images/onboarding/onboarding_preview_note.webp',
      ],
    );

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const App(isWeb: true));
    for (final (index, slide) in slides.indexed) {
      expect(find.bySemanticsLabel('${index + 1} / 6'), findsOneWidget);
      expect(find.text(slide.lead), findsOneWidget);
      expect(find.text(slide.title), findsOneWidget);
      if (slide.note case final note?) {
        expect(find.text(note), findsOneWidget);
      }
      expect(find.byKey(_welcomeImage(slide.asset)), findsOneWidget);
      await tester.fling(
        find.byKey(const ValueKey<String>('onboarding-welcome-slides')),
        const Offset(-300, 0),
        1000,
      );
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a touch on the welcome slides starts the wait again', (
    tester,
  ) async {
    await tester.pumpWidget(const App(isWeb: true));
    const almost = Duration(seconds: 3);

    await tester.pump(almost);
    final touch = await tester.startGesture(
      tester.getCenter(
        find.byKey(const ValueKey<String>('onboarding-welcome-slides')),
      ),
    );
    await touch.up();
    await tester.pump(almost);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1 / 6'), findsOneWidget);

    await tester.pump(OnboardingWelcomeScreen.slideInterval - almost);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2 / 6'), findsOneWidget);
  });

  testWidgets('with reduced motion the welcome slides stay until swiped, as '
      'the home\'s first-record invite does', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const App(isWeb: true));

    await tester.pump(OnboardingWelcomeScreen.slideInterval * 3);
    await tester.pump();
    expect(find.bySemanticsLabel('1 / 6'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.fling(
      find.byKey(const ValueKey<String>('onboarding-welcome-slides')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2 / 6'), findsOneWidget);
    await tester.pump(OnboardingWelcomeScreen.slideInterval * 2);
    await tester.pump();
    expect(find.bySemanticsLabel('2 / 6'), findsOneWidget);
  });

  testWidgets('the native welcome keeps the business footer', (tester) async {
    await pumpAppAtRoute(tester, AppRoute.onboardingWelcome);

    expect(find.text(BusinessInfoFooter.businessLine), findsOneWidget);
    expect(find.text(BusinessInfoFooter.emailLine), findsOneWidget);
  });

  testWidgets('the web starts with the unified onboarding welcome screen', (
    tester,
  ) async {
    await tester.pumpWidget(const App(isWeb: true));

    expect(find.byType(AppBrandLogo), findsOneWidget);
    const heroTitle = '이 술, 나한테 맞을까?';
    const nextTitle = '앱 장바구니, 캡처 사진을 올리면\n내 입에 잘 맞는 순서대로';
    expect(find.text('사기 전에 검색 한 번'), findsOneWidget);
    expect(find.text(heroTitle), findsOneWidget);
    expect(
      tester.getCenter(find.byType(AppBrandLogo)).dx,
      tester.getCenter(find.byType(AppTopBar)).dx,
    );
    expect(
      find.byKey(
        const ValueKey<String>(
          'onboarding-welcome-image:'
          'assets/images/onboarding/onboarding_preview_search.webp',
        ),
      ),
      findsOneWidget,
    );

    // A swipe shows the next slide; the start button stays.
    await tester.fling(
      find.byKey(const ValueKey<String>('onboarding-welcome-slides')),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text(nextTitle), findsOneWidget);
    expect(find.text(heroTitle), findsNothing);
    expect(find.bySemanticsLabel('2 / 6'), findsOneWidget);
    expect(find.text('기준이 될 술 1병만 골라 주세요.'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('onboarding-welcome-start')),
      findsOneWidget,
    );
    expect(find.byType(BusinessInfoFooter), findsNothing);
    expect(find.text(BusinessInfoFooter.businessLine), findsNothing);
    expect(find.text(BusinessInfoFooter.emailLine), findsNothing);
    expect(find.text('내 취향 찾기'), findsNothing);
    expect(find.text('재음용 의사'), findsNothing);

    await startOnboarding(tester);
    expect(find.text(nextTitle), findsNothing);
    expect(find.text('기준이 될 술 1병만 골라 주세요.'), findsOneWidget);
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
    expect(find.text('기준이 될 술 1병만 골라 주세요.'), findsOneWidget);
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
    await tester.ensureVisible(find.text('다음'));
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    expect(find.text('재음용 의사'), findsOneWidget);

    await answerRevisit(tester, 'revisit:wantAgain');
    await completeSensoryQuestionsWithOneAnswer(tester);
    // No photo or note page: the card follows the last question.
    expect(find.byType(TasteCardScreen), findsOneWidget);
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
    await tester.ensureVisible(find.text('다음'));
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();

    await answerRevisit(tester, 'revisit:wantAgain');
    expect(find.text('향(Aroma)'), findsOneWidget);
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
    expect(find.text('여운(Finish)'), findsOneWidget);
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
    expect(
      tester
          .widget<TasteCardScreen>(find.byType(TasteCardScreen))
          .viewData
          .snapshotRef,
      tasteGateway.anonymousResult.snapshotRef,
    );

    // The card has nothing to unfold: its reasons are on it from the start.
    expect(
      find.byKey(const ValueKey<String>('taste-card-toggle')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpAppAtRoute(tester, AppRoute.profileSetup);
    // The tiles come third, after the nickname and the two pickers.
    await tester.enterText(find.byType(TextFormField), '테스터');
    await tester.pump();
    await showNextSetupStep(tester);
    await typeEligibleBirthDate(tester);
    await pickGender(tester);
    final drinkInterestTiles = tester.widgetList<OnboardingDrinkTile>(
      find.byType(OnboardingDrinkTile),
    );
    expect(drinkInterestTiles, isNotEmpty);
    expect(drinkInterestTiles.every((tile) => !tile.selected), isTrue);
  });

  testWidgets('the web ends the first record with a bar fixed under the card '
      'that opens the app; nothing is saved', (tester) async {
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
    final screen = tester.widget<TasteCardScreen>(find.byType(TasteCardScreen));
    expect(
      screen.viewData.snapshotRef,
      tasteGateway.anonymousResult.snapshotRef,
    );
    expect(find.text('홈으로'), findsNothing);
    expect(find.text('Google로 계속하기'), findsNothing);
    // A visitor's card is kept by no account: its note is only read, with
    // no form offered.
    expect(screen.noteEntries, isNull);
    expect(screen.noteOpener, isNull);
    expect(screen.offerNoteForm, isFalse);

    // The bar is on screen before any scrolling and stays after it.
    final openApp = find.byKey(const ValueKey<String>('open-app-button'));
    expect(openApp, findsOneWidget);
    expect(find.text('이 입맛으로 1등 술 보러 가기'), findsOneWidget);
    // The web keeps its header: no X, no 수정 or 삭제.
    expect(
      find.byKey(const ValueKey<String>('app-top-bar-close')),
      findsNothing,
    );
    final viewportHeight = tester.view.physicalSize.height;
    expect(tester.getBottomLeft(openApp).dy, lessThanOrEqualTo(viewportHeight));
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(openApp, findsOneWidget);
    expect(tester.getBottomLeft(openApp).dy, lessThanOrEqualTo(viewportHeight));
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
          title: '향(Aroma)',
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
