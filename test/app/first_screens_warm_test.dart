import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/home/presentation/home_lineups.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';

const _readyAccount = AccountCompletionStatus(
  profileComplete: true,
  displayName: '민지',
  adultAgeConfirmed: true,
  termsVersion: AccountPolicyVersions.terms,
  privacyVersion: AccountPolicyVersions.privacy,
  marketingOptIn: false,
  deletionState: 'active',
);

const _whisky = LineupCard(
  key: 'mart-whisky',
  kind: DrinkType.whisky,
  note: '마트 5~10만 원대',
  count: 12,
  photos: <String>[],
);

/// Home's 인기 라인업, answered when the test says and remembered as the
/// app's own gateway remembers them.
class _SlowLineups extends FakeTasteFit implements RemembersLineups {
  _SlowLineups() : super(fitAnswer(const []));

  final answer = Completer<List<LineupCard>>();
  int asked = 0;

  @override
  List<LineupCard>? rememberedLineups;

  @override
  Future<List<LineupCard>> lineups() {
    asked++;
    return answer.future.then((read) => rememberedLineups = read);
  }

  @override
  Future<List<LineupCard>?> keptLineups() async => null;

  @override
  FitRowsView? get rememberedSuggested => null;

  @override
  void forget() => rememberedLineups = null;
}

AppRoute _route(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute;

Future<_SlowLineups> _signIn(WidgetTester tester) async {
  tester.view.physicalSize = defaultAppTestViewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final social = FakeSocialAuthGateway();
  addTearDown(social.close);
  final fit = _SlowLineups();
  await tester.pumpWidget(
    App(
      socialAuthGateway: social,
      accountCompletionGateway: FakeAccountCompletionGateway(
        status: _readyAccount,
      ),
      tasteFitGateway: fit,
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
    ),
  );
  social.emit(SocialAuthSessionEvent.initialSession);
  await tester.pump();
  return fit;
}

void main() {
  testWidgets('home opens once its 인기 라인업 are in, drawn at once, asked '
      'while the loading screen still shows', (tester) async {
    final fit = await _signIn(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(fit.asked, greaterThan(0));
    expect(_route(tester), AppRoute.appLoading);

    fit.answer.complete(const <LineupCard>[_whisky]);
    for (
      var frame = 0;
      frame < 10 && _route(tester) != AppRoute.home;
      frame++
    ) {
      await tester.pump();
    }
    expect(_route(tester), AppRoute.home);
    await tester.pump();
    // Home's first frame already holds them: no empty frame before them.
    expect(find.text(HomeLineups.title, skipOffstage: false), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('home does not wait more than a moment for a slow answer', (
    tester,
  ) async {
    final fit = await _signIn(tester);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump();
    expect(_route(tester), AppRoute.home);
    expect(find.text(HomeLineups.title), findsNothing);

    fit.answer.complete(const <LineupCard>[_whisky]);
    await tester.pumpAndSettle();
    expect(find.text(HomeLineups.title), findsOneWidget);
  });
}
