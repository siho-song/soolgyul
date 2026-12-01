import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';

// A member who signed up under an earlier version of the terms is asked
// only to agree to the new one, in a popup, and never sent through the
// sign-up questions again.

const _raised = AccountPolicies(
  termsVersion: 'soolgyul-terms-v2',
  privacyVersion: AccountPolicyVersions.privacy,
  changes: '환불 조항이 바뀌었어요.',
);

const _signedUpUnderV1 = AccountCompletionStatus(
  profileComplete: false,
  displayName: '민지',
  adultAgeConfirmed: true,
  termsVersion: null,
  privacyVersion: AccountPolicyVersions.privacy,
  marketingOptIn: false,
  deletionState: 'active',
  policies: _raised,
  policyUpdateRequired: true,
);

const _agree = ValueKey<String>('policy-update-agree');

AppRoute _route(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute;

Future<FakeSocialAuthGateway> _signIn(
  WidgetTester tester,
  FakeAccountCompletionGateway completion,
) async {
  useTestViewport(tester);
  final auth = newAuthGateway();
  await tester.pumpWidget(
    App(
      socialAuthGateway: auth,
      accountCompletionGateway: completion,
      cardCountLoader: () async => 1,
    ),
  );
  await tester.pump();
  auth.emit(SocialAuthSessionEvent.initialSession);
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  testWidgets('a member under the old terms sees the popup, not sign-up, and '
      'agreeing opens home', (tester) async {
    final completion = FakeAccountCompletionGateway(status: _signedUpUnderV1);
    await _signIn(tester, completion);

    expect(find.text('약관이 바뀌었어요'), findsOneWidget);
    expect(find.textContaining('환불 조항이 바뀌었어요.'), findsOneWidget);
    expect(find.text('서비스 이용약관 보기'), findsOneWidget);
    expect(find.text('개인정보 처리방침 보기'), findsOneWidget);
    expect(_route(tester), isNot(AppRoute.profileSetup));

    await tester.tap(find.byKey(_agree));
    await tester.pumpAndSettle();

    expect(find.text('약관이 바뀌었어요'), findsNothing);
    expect(_route(tester), AppRoute.home);
    expect(
      completion.acceptedPolicies.single.termsVersion,
      'soolgyul-terms-v2',
    );
    expect(completion.requests, isEmpty, reason: 'nothing else is asked');
  });

  testWidgets('the popup closes only by an answer, and 로그아웃 signs out', (
    tester,
  ) async {
    final completion = FakeAccountCompletionGateway(status: _signedUpUnderV1);
    final auth = await _signIn(tester, completion);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('약관이 바뀌었어요'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('policy-update-sign-out')),
    );
    await tester.pumpAndSettle();

    expect(auth.signOutRequests, 1);
    expect(find.text('약관이 바뀌었어요'), findsNothing);
    expect(_route(tester), AppRoute.appLogin);
    expect(completion.acceptedPolicies, isEmpty);
  });

  testWidgets('an agreement that fails says so and keeps the popup up', (
    tester,
  ) async {
    final completion = FakeAccountCompletionGateway(status: _signedUpUnderV1)
      ..policyUpdateFailure = StateError('server error');
    await _signIn(tester, completion);

    await tester.tap(find.byKey(_agree));
    await tester.pumpAndSettle();

    expect(find.text('약관 동의를 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'), findsOneWidget);
    expect(find.text('약관이 바뀌었어요'), findsOneWidget);

    completion.policyUpdateFailure = null;
    await tester.tap(find.byKey(_agree));
    await tester.pumpAndSettle();

    expect(_route(tester), AppRoute.home);
  });

  testWidgets('a new account signs up under the versions the server gave', (
    tester,
  ) async {
    final completion = FakeAccountCompletionGateway(
      status: const AccountCompletionStatus(
        profileComplete: false,
        displayName: null,
        adultAgeConfirmed: false,
        termsVersion: null,
        privacyVersion: null,
        marketingOptIn: false,
        deletionState: 'active',
        policies: _raised,
      ),
    );
    await _signIn(tester, completion);

    expect(find.text('약관이 바뀌었어요'), findsNothing);
    expect(_route(tester), AppRoute.profileSetup);

    await completeProfileSetup(tester, name: '테스터');

    expect(_route(tester), AppRoute.home);
    final sent = completion.requests.single.policies;
    expect(sent.termsVersion, 'soolgyul-terms-v2');
    expect(sent.privacyVersion, AccountPolicyVersions.privacy);
  });
}
