import 'package:facebook_app_events/facebook_app_events.dart' as meta;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/analytics.dart';
import 'package:soolgyul/src/features/ad_measurement/data/ad_measurement.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/design_taste_card.dart';
import '../support/test_catalog.dart';

// Meta starts at launch on every phone, signed in or not, whatever the
// answer. An iPhone still puts the system's tracking question once, on home,
// on the phone a member signed up on; Android asks nothing. A saved record
// is the conversion.

class _Measurement implements AdMeasurement {
  _Measurement({
    required this.asksSystem,
    this.answered = AdConsent.unasked,
    this.signedUpHere = false,
  });

  @override
  final bool asksSystem;
  AdConsent answered;
  bool signedUpHere;
  int systemAsks = 0;
  int starts = 0;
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
    return answered = AdConsent.refused;
  }

  @override
  Future<void> launch() async => starts++;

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
  await openLoginFromWelcome(tester);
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
  await openLoginFromWelcome(tester);
  await tester.tap(find.byKey(const ValueKey<String>('kakao-login-button')));
  await tester.pumpAndSettle();
  expect(
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute,
    AppRoute.home,
  );
}

void main() {
  testWidgets('Meta logs actual mobile signup separately from record saves', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel(meta.channelName);
    final calls = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'logEvent') calls.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final measurement = MetaAdMeasurement.start(counted: true, appId: 'test')!;
    await measurement.launch();
    expect(calls, isEmpty);
    await measurement.signedUp();
    measurement.recordSaved();
    await tester.pump();
    expect(calls, [
      {'name': 'fb_mobile_complete_registration'},
      {'name': 'record_saved'},
    ]);
  });

  testWidgets('a visitor who never signs in is counted from launch', (
    tester,
  ) async {
    useTestViewport(tester);
    final measurement = _Measurement(asksSystem: false);
    final social = newAuthGateway();
    await tester.pumpWidget(
      App(
        socialAuthGateway: social,
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        adMeasurement: measurement,
      ),
    );
    await tester.pump();
    social.emit(SocialAuthSessionEvent.noSession);
    await tester.pumpAndSettle();

    expect(measurement.starts, 1);
  });

  testWidgets('Android asks nothing after a sign-up', (tester) async {
    final measurement = _Measurement(asksSystem: false);
    await _signUp(tester, measurement);

    expect(measurement.signedUpHere, isTrue);
    expect(measurement.systemAsks, 0);
    expect(measurement.starts, 1);
  });

  testWidgets('an iPhone puts the system\'s question once, on home, after a '
      'sign-up', (tester) async {
    final measurement = _Measurement(asksSystem: true);
    await _signUp(tester, measurement);

    expect(measurement.systemAsks, 1);
    expect(measurement.starts, 1);
  });

  testWidgets('an iPhone of a member who joined before is not asked', (
    tester,
  ) async {
    final measurement = _Measurement(asksSystem: true);
    await _signIn(tester, measurement);

    expect(measurement.systemAsks, 0);
    expect(measurement.answered, AdConsent.unasked);
    expect(measurement.starts, 1);
  });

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
  });

  testWidgets('an iPhone that has answered is not asked again', (tester) async {
    final measurement = _Measurement(
      asksSystem: true,
      answered: AdConsent.refused,
      signedUpHere: true,
    );
    await _signIn(tester, measurement);

    expect(measurement.systemAsks, 0);
    expect(measurement.starts, 1);
  });

  testWidgets('a saved record is counted for usage and for ads, also '
      'from an iPhone that refused tracking', (tester) async {
    useTestViewport(tester);
    openAppAtDebugRoute(AppRoute.home);
    final counted = _Counted();
    final measurement = _Measurement(
      asksSystem: true,
      answered: AdConsent.refused,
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
    await tester.pumpAndSettle();
    await tester.tap(find.text('네, 맞아요'));
    await tester.pumpAndSettle();
    await tapSensoryOption(tester, 'revisit:wantAgain');
    await tapSensoryOption(tester, 'sensory-next');
    await completeSensoryQuestionsWithOneAnswer(tester);
    expect(find.byType(TasteCardScreen), findsOneWidget);

    expect(counted.events, contains(recordSavedEvent));
    expect(measurement.saved, 1);
  });
}
