import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/analytics.dart';
import 'package:soolgyul/src/features/ad_measurement/data/ad_measurement.dart';
import 'package:soolgyul/src/features/ad_measurement/presentation/widgets/ad_consent_dialog.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/profile/presentation/policy_screen.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/design_taste_card.dart';
import '../support/test_catalog.dart';

// Meta measures ads only from a phone whose member agreed: Android in the
// app's own sheet, an iPhone in the system's question, asked once on home
// on the phone a member signed up on. A saved record is the conversion.

class _Measurement implements AdMeasurement {
  _Measurement({
    required this.asksInApp,
    this.answered = AdConsent.unasked,
    this.signedUpHere = false,
  });

  @override
  final bool asksInApp;
  AdConsent answered;
  bool signedUpHere;
  int systemAsks = 0;
  int resumes = 0;
  int saved = 0;

  @override
  Future<AdConsent> consent() async => answered;

  @override
  Future<void> signedUp() async => signedUpHere = true;

  @override
  Future<bool> asksOnHome() async => signedUpHere;

  @override
  Future<AdConsent> askSystem() async {
    systemAsks++;
    return answered = AdConsent.agreed;
  }

  @override
  Future<void> answer({required bool agreed}) async =>
      answered = agreed ? AdConsent.agreed : AdConsent.refused;

  @override
  Future<void> resume() async => resumes++;

  @override
  void recordSaved() => saved++;
}

class _Counted implements Analytics {
  final List<String> events = <String>[];

  @override
  void screen(String name) {}

  @override
  void event(String name, [Map<String, Object> details = const {}]) =>
      events.add(name);
}

class _SavingCards implements TasteCardGateway {
  @override
  bool get isAuthenticated => true;

  @override
  Future<TasteCardCreateOutcome> create(
    CreateTasteCardResultRequest request,
  ) async => TasteCardFinalOutcome(
    TasteCardResult(
      resultId: '20000000-0000-4000-8000-000000000001',
      recordId: '30000000-0000-4000-8000-000000000001',
      snapshotRef: designTasteCard.snapshotRef,
      ownership: TasteCardOwnership.saved,
      viewData: designTasteCard,
    ),
  );

  @override
  Future<TasteCardResult> convert(
    AnonymousTasteCardConversionRequest request,
  ) => throw UnimplementedError();

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) =>
      throw UnimplementedError();

  @override
  Future<void> deleteOwnedResult(String resultId) async {}
}

/// Signs up with Kakao: a new account, through profile setup, to home.
Future<void> _signUp(WidgetTester tester, AdMeasurement measurement) async {
  useTestViewport(tester);
  final social = newAuthGateway();
  await tester.pumpWidget(
    App(
      socialAuthGateway: social,
      accountCompletionGateway: FakeAccountCompletionGateway(),
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      adMeasurement: measurement,
    ),
  );
  await tester.pump();
  social.emit(SocialAuthSessionEvent.noSession);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>('kakao-login-button')));
  await tester.pumpAndSettle();
  await completeProfileSetup(tester, name: '테스터');
  expect(
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute,
    AppRoute.home,
  );
}

/// Signs in with Kakao as a member who joined before, which lands the
/// account on home.
Future<void> _signIn(
  WidgetTester tester,
  AdMeasurement? measurement, {
  Future<void> Function()? keepAppleAdsAttribution,
}) async {
  useTestViewport(tester);
  final social = newAuthGateway();
  await tester.pumpWidget(
    App(
      socialAuthGateway: social,
      accountCompletionGateway: FakeAccountCompletionGateway(
        status: readyAccountStatus,
      ),
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      adMeasurement: measurement,
      keepAppleAdsAttribution: keepAppleAdsAttribution,
    ),
  );
  await tester.pump();
  social.emit(SocialAuthSessionEvent.noSession);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>('kakao-login-button')));
  await tester.pumpAndSettle();
  expect(
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute,
    AppRoute.home,
  );
}

void main() {
  testWidgets('Android asks in the app\'s sheet once, on home, after a '
      'sign-up', (tester) async {
    final measurement = _Measurement(asksInApp: true);
    await _signUp(tester, measurement);

    expect(measurement.signedUpHere, isTrue);
    expect(find.text(adConsentTitle), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('ad-consent-agree')));
    await tester.pumpAndSettle();
    expect(find.text(adConsentTitle), findsNothing);
    expect(measurement.answered, AdConsent.agreed);
    expect(measurement.systemAsks, 0);
  });

  testWidgets('동의 안 함 is kept as a no', (tester) async {
    final measurement = _Measurement(asksInApp: true);
    await _signUp(tester, measurement);

    await tester.tap(find.byKey(const ValueKey<String>('ad-consent-refuse')));
    await tester.pumpAndSettle();
    expect(measurement.answered, AdConsent.refused);
  });

  testWidgets('an iPhone puts the system\'s question instead of the sheet', (
    tester,
  ) async {
    final measurement = _Measurement(asksInApp: false);
    await _signUp(tester, measurement);

    expect(find.text(adConsentTitle), findsNothing);
    expect(measurement.systemAsks, 1);
    expect(measurement.answered, AdConsent.agreed);
  });

  for (final asksInApp in <bool>[true, false]) {
    testWidgets('a member who joined before is not asked '
        '(${asksInApp ? 'Android' : 'iPhone'})', (tester) async {
      final measurement = _Measurement(asksInApp: asksInApp);
      await _signIn(tester, measurement);

      expect(find.text(adConsentTitle), findsNothing);
      expect(measurement.systemAsks, 0);
      expect(measurement.answered, AdConsent.unasked);
      expect(measurement.resumes, 1);
    });
  }

  testWidgets('Apple Ads gets the install\'s token once the account lands, '
      'whatever the Meta answer', (tester) async {
    var handed = 0;
    await _signIn(
      tester,
      null,
      keepAppleAdsAttribution: () async {
        handed++;
      },
    );

    expect(handed, 1);
    expect(find.text(adConsentTitle), findsNothing);
  });

  testWidgets('a phone that has answered is not asked again', (tester) async {
    final measurement = _Measurement(
      asksInApp: true,
      answered: AdConsent.refused,
      signedUpHere: true,
    );
    await _signIn(tester, measurement);

    expect(find.text(adConsentTitle), findsNothing);
    expect(measurement.systemAsks, 0);
    expect(measurement.resumes, 1);
  });

  testWidgets('a saved record is counted for usage and for ads', (
    tester,
  ) async {
    useTestViewport(tester);
    openAppAtDebugRoute(AppRoute.home);
    final counted = _Counted();
    final measurement = _Measurement(
      asksInApp: true,
      answered: AdConsent.agreed,
    );
    await tester.pumpWidget(
      App(
        analytics: counted,
        catalogSearchGateway: const TestCatalogGateway(),
        tasteCardGateway: _SavingCards(),
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        adMeasurement: measurement,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('home-record-chip')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '테스트 드라이');
    await pumpCatalogSearch(tester);
    await tester.tap(find.text('테스트 드라이 화이트 와인'));
    await tester.pump();
    await tester.ensureVisible(find.text('다음'));
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    await tapSensoryOption(tester, 'revisit:wantAgain');
    await tapSensoryOption(tester, 'sensory-next');
    await completeSensoryQuestionsWithOneAnswer(tester);
    expect(find.byType(TasteCardScreen), findsOneWidget);

    expect(counted.events, contains(recordSavedEvent));
    expect(measurement.saved, 1);
  });

  testWidgets('약관 및 정책 shows the answer, and Android asks again', (
    tester,
  ) async {
    useTestViewport(tester);
    final measurement = _Measurement(
      asksInApp: true,
      answered: AdConsent.agreed,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PolicyScreen(
            onSignOut: () async {},
            adMeasurement: measurement,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('광고 성과 측정 (Meta)'), findsOneWidget);
    expect(find.text('동의함'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('policy-ad-measurement')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('ad-consent-refuse')));
    await tester.pumpAndSettle();
    expect(measurement.answered, AdConsent.refused);
    expect(find.text('동의 안 함'), findsOneWidget);
  });

  testWidgets('약관 및 정책 on an iPhone never asked puts the system\'s '
      'question', (tester) async {
    useTestViewport(tester);
    final measurement = _Measurement(asksInApp: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PolicyScreen(
            onSignOut: () async {},
            adMeasurement: measurement,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('묻기 전'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('policy-ad-measurement')),
    );
    await tester.pumpAndSettle();
    expect(measurement.systemAsks, 1);
    expect(find.text('동의함'), findsOneWidget);
  });

  testWidgets('a build that measures no ads shows no row for it', (
    tester,
  ) async {
    useTestViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PolicyScreen(onSignOut: () async {})),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('광고 성과 측정 (Meta)'), findsNothing);
  });
}
