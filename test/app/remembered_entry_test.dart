import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/kept_first.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/home/presentation/home_screen.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/features/profile/data/account_deletion_gateway.dart';
import 'package:soolgyul/src/features/profile/data/profile_preferences_gateway.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';
import 'package:soolgyul/src/widgets/app_filter_chip.dart';

import '../support/app_test_harness.dart';
import '../support/fake_account_deletion.dart';
import '../support/memory_saved_views.dart';

// A member the phone remembers opens on home at once, from what the phone
// kept; the account is asked about behind home.

ProfilePreferences _profile(String name) => ProfilePreferences(
  displayName: name,
  interests: const <DrinkType>{DrinkType.wine},
  gender: ProfileGender.female,
);

/// Answers the profile when [server] is completed; [onPhone] is the copy
/// kept from last time.
class _Profile
    implements ProfilePreferencesGateway, KeepsLast<ProfilePreferences> {
  ProfilePreferences? onPhone;
  final Completer<ProfilePreferences> server = Completer<ProfilePreferences>();
  int fetches = 0;

  @override
  Future<ProfilePreferences?> kept() async => onPhone;

  @override
  Future<ProfilePreferences> fetchProfilePreferences() {
    fetches += 1;
    return server.future;
  }

  @override
  Future<DisplayNameChange> updateDisplayName(String displayName) async =>
      (displayName: displayName, changeableAt: null);

  @override
  Future<Set<DrinkType>> replaceDrinkInterests(
    Set<DrinkType> interests,
  ) async => interests;
}

/// Answers the sign-up state when [server] is completed.
class _Completion implements AccountCompletionGateway {
  final Completer<AccountCompletionStatus> server =
      Completer<AccountCompletionStatus>();
  int fetches = 0;

  @override
  Future<AccountCompletionStatus> fetchStatus() {
    fetches += 1;
    return server.future;
  }

  @override
  Future<AccountCompletionStatus> complete(CompleteAccountRequest request) =>
      throw UnimplementedError();

  @override
  Future<bool> nicknameAvailable(String nickname) async => true;

  final List<AccountPolicies> accepted = <AccountPolicies>[];

  @override
  Future<AccountCompletionStatus> acceptPolicyUpdate(
    AccountPolicies policies,
  ) async {
    accepted.add(policies);
    return AccountCompletionStatus(
      profileComplete: true,
      displayName: '민지',
      adultAgeConfirmed: true,
      termsVersion: policies.termsVersion,
      privacyVersion: policies.privacyVersion,
      marketingOptIn: false,
      deletionState: 'active',
      policies: policies,
    );
  }
}

AppRoute _route(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute;

void main() {
  late MemorySavedViews phone;
  late _Profile profile;
  late _Completion completion;
  late FakeAccountDeletionGateway deletion;
  late FakeSocialAuthGateway auth;

  Future<void> open(WidgetTester tester) async {
    useTestViewport(tester);
    auth = newAuthGateway();
    await tester.pumpWidget(
      App(
        socialAuthGateway: auth,
        profilePreferencesGateway: profile,
        accountCompletionGateway: completion,
        accountDeletionGateway: deletion,
        cardCountLoader: () async => 1,
        savedViews: phone,
      ),
    );
    await tester.pump();
    auth.emit(SocialAuthSessionEvent.initialSession);
    await tester.pump();
    await tester.pump();
  }

  /// Made inside the test: an answer completed there must be heard there.
  void prepare() {
    phone = MemorySavedViews();
    profile = _Profile();
    completion = _Completion();
    deletion = FakeAccountDeletionGateway();
  }

  Future<void> remember() async {
    await phone.write('entered', <String, Object?>{'ready': true});
    profile.onPhone = _profile('민지');
  }

  testWidgets('a remembered member is on home before the account is asked', (
    tester,
  ) async {
    prepare();
    await remember();
    await open(tester);

    // Neither the deletion state nor the sign-up state has answered.
    expect(_route(tester), AppRoute.home);
    // Home is put on stage in the frame after the route changes.
    await tester.pump();
    expect(find.byType(HomeScreen), findsOneWidget);

    deletion.server.complete(const AccountDeletionStatus(state: 'active'));
    completion.server.complete(readyAccountStatus);
    profile.server.complete(_profile('민지'));
    await tester.pumpAndSettle();

    expect(_route(tester), AppRoute.home);
    expect(completion.fetches, 1);
    expect(
      profile.fetches,
      1,
      reason: 'the profile is still asked, behind home',
    );
  });

  testWidgets('a member the phone does not remember waits for the account', (
    tester,
  ) async {
    prepare();
    await open(tester);
    expect(_route(tester), AppRoute.appLoading);

    deletion.server.complete(const AccountDeletionStatus(state: 'active'));
    completion.server.complete(readyAccountStatus);
    profile.server.complete(_profile('민지'));
    await tester.pumpAndSettle();

    expect(_route(tester), AppRoute.home);
    expect(await phone.read('entered'), <String, Object?>{
      'ready': true,
    }, reason: 'the next launch may open home at once');
  });

  testWidgets('behind home, an account set to be deleted leaves home', (
    tester,
  ) async {
    prepare();
    await remember();
    await open(tester);
    expect(_route(tester), AppRoute.home);

    deletion.server.complete(const AccountDeletionStatus(state: 'active'));
    completion.server.complete(
      const AccountCompletionStatus(
        profileComplete: true,
        displayName: '민지',
        adultAgeConfirmed: true,
        termsVersion: AccountPolicyVersions.terms,
        privacyVersion: AccountPolicyVersions.privacy,
        marketingOptIn: false,
        deletionState: 'scheduled',
      ),
    );
    await tester.pumpAndSettle();

    expect(_route(tester), AppRoute.appLogin);
    expect(find.text('계정 상태를 확인하지 못했어요. 다시 로그인해 주세요.'), findsOneWidget);
    expect(await phone.read('entered'), isNull);
  });

  testWidgets('behind home, an unfinished profile goes back to profile setup', (
    tester,
  ) async {
    prepare();
    await remember();
    await open(tester);

    deletion.server.complete(const AccountDeletionStatus(state: 'active'));
    completion.server.complete(
      const AccountCompletionStatus(
        profileComplete: false,
        displayName: '민지',
        adultAgeConfirmed: false,
        termsVersion: null,
        privacyVersion: null,
        marketingOptIn: false,
        deletionState: 'active',
      ),
    );
    profile.server.complete(_profile('민지'));
    await tester.pumpAndSettle();

    expect(_route(tester), AppRoute.profileSetup);
  });

  testWidgets('behind home, terms raised since sign-up ask only for the '
      'agreement, over home', (tester) async {
    prepare();
    await remember();
    await open(tester);

    deletion.server.complete(const AccountDeletionStatus(state: 'active'));
    completion.server.complete(
      const AccountCompletionStatus(
        profileComplete: false,
        displayName: '민지',
        adultAgeConfirmed: true,
        termsVersion: null,
        privacyVersion: AccountPolicyVersions.privacy,
        marketingOptIn: false,
        deletionState: 'active',
        policies: AccountPolicies(
          termsVersion: 'soolgyul-terms-v2',
          privacyVersion: AccountPolicyVersions.privacy,
          changes: '환불 조항이 바뀌었어요.',
        ),
        policyUpdateRequired: true,
      ),
    );
    profile.server.complete(_profile('민지'));
    await tester.pumpAndSettle();

    expect(_route(tester), AppRoute.home);
    expect(find.text('약관이 바뀌었어요'), findsOneWidget);
    expect(find.textContaining('환불 조항이 바뀌었어요.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('policy-update-agree')));
    await tester.pumpAndSettle();

    expect(find.text('약관이 바뀌었어요'), findsNothing);
    expect(_route(tester), AppRoute.home);
    expect(completion.accepted.single.termsVersion, 'soolgyul-terms-v2');
    expect(await phone.read('entered'), isNotNull);
  });

  testWidgets('behind home, a server that cannot be reached changes nothing', (
    tester,
  ) async {
    prepare();
    await remember();
    await open(tester);

    deletion.server.completeError(StateError('offline'));
    completion.server.completeError(StateError('offline'));
    await tester.pumpAndSettle();

    expect(_route(tester), AppRoute.home);
    expect(find.textContaining('확인하지 못했어요'), findsNothing);
    expect(find.textContaining('불러오지 못했어요'), findsNothing);
    expect(await phone.read('entered'), isNotNull);
  });

  testWidgets('behind home, an account check that fails changes nothing', (
    tester,
  ) async {
    prepare();
    await remember();
    await open(tester);

    // The server answered with an error; that is not the end of a sign-in.
    deletion.server.completeError(
      const AccountDeletionException('계정 상태를 확인하지 못했어요.'),
    );
    completion.server.completeError(StateError('server error'));
    await tester.pumpAndSettle();

    expect(auth.signOutRequests, 0);
    expect(_route(tester), AppRoute.home);
    expect(await phone.read('entered'), isNotNull);
  });

  testWidgets('a sign-in that ends without being asked to ends the visit', (
    tester,
  ) async {
    prepare();
    await remember();
    await phone.write('letters', <String, Object?>{'record_count': 3});
    await open(tester);
    expect(_route(tester), AppRoute.home);

    // The server refused to renew the sign-in: the account is gone, or its
    // session was ended. The app did not ask for this.
    auth.emit(SocialAuthSessionEvent.signedOut);
    await tester.pumpAndSettle();

    expect(auth.signOutRequests, 0);
    expect(_route(tester), AppRoute.appLogin);
    // The server was asked why; the account is not set to be deleted.
    expect(deletion.signedOutAsks, 1);
    expect(find.textContaining('로그아웃됐어요. 다시 로그인해 주세요.'), findsOneWidget);
    expect(phone.copies, isEmpty, reason: 'nothing kept stays on the phone');

    // An answer that arrives after the member left moves nothing.
    deletion.server.complete(const AccountDeletionStatus(state: 'active'));
    completion.server.complete(
      const AccountCompletionStatus(
        profileComplete: false,
        displayName: '민지',
        adultAgeConfirmed: false,
        termsVersion: null,
        privacyVersion: null,
        marketingOptIn: false,
        deletionState: 'active',
      ),
    );
    await tester.pumpAndSettle();
    expect(_route(tester), AppRoute.appLogin);
  });

  testWidgets('a sign-in ended by a deletion asked for on another phone '
      'says so, once the server is asked', (tester) async {
    prepare();
    await remember();
    await open(tester);
    deletion.scheduledWhenSignedOut = true;

    auth.emit(SocialAuthSessionEvent.signedOut);
    await tester.pumpAndSettle();

    expect(deletion.signedOutAsks, 1);
    expect(_route(tester), AppRoute.appLogin);
    expect(find.textContaining('계정 삭제가 접수돼 로그아웃됐어요.'), findsOneWidget);
    expect(find.textContaining('로그아웃됐어요. 다시 로그인해 주세요.'), findsNothing);
    // Nothing is taken back: signing in again is the restore.
    expect(deletion.restores, 0);
  });

  testWidgets('a read the server refuses because the deletion was asked for '
      'on another phone signs out at once, and says why', (tester) async {
    prepare();
    await remember();
    await phone.write('letters', <String, Object?>{'record_count': 3});
    await open(tester);
    expect(_route(tester), AppRoute.home);

    deletion.refusals.add(null);
    await tester.pumpAndSettle();

    expect(_route(tester), AppRoute.appLogin);
    expect(auth.signOutRequests, 1, reason: "the phone's session goes too");
    expect(phone.copies, isEmpty, reason: 'nothing kept stays on the phone');
    expect(find.textContaining('계정 삭제가 접수돼 로그아웃됐어요.'), findsOneWidget);
    // Its own sign-out is not asked about, nor told twice.
    expect(deletion.signedOutAsks, 0);
    expect(find.textContaining('로그아웃됐어요. 다시 로그인해 주세요.'), findsNothing);

    // More refused calls in flight leave nothing again.
    deletion.refusals.add(null);
    await tester.pumpAndSettle();
    expect(auth.signOutRequests, 1);
    expect(deletion.restores, 0);
  });

  testWidgets('a kept profile without the entered mark is not enough', (
    tester,
  ) async {
    prepare();
    profile.onPhone = _profile('민지');
    await open(tester);

    expect(_route(tester), AppRoute.appLoading);
  });

  testWidgets('signing out forgets what the phone kept', (tester) async {
    prepare();
    await remember();
    await phone.write('letters', <String, Object?>{'record_count': 3});
    await open(tester);
    deletion.server.complete(const AccountDeletionStatus(state: 'active'));
    completion.server.complete(readyAccountStatus);
    profile.server.complete(_profile('민지'));
    await tester.pumpAndSettle();

    AppRouterScope.of(
      tester.element(find.byType(AppFlow)),
    ).replaceRoot(AppRoute.policy);
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('policy-sign-out')),
    );
    await tester.tap(find.byKey(const ValueKey<String>('policy-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('policy-sign-out-confirm')),
    );
    await tester.pumpAndSettle();

    expect(auth.signOutRequests, 1);
    expect(_route(tester), AppRoute.appLogin);
    expect(phone.copies, isEmpty);
    expect(
      find.textContaining('다시 로그인해 주세요'),
      findsNothing,
      reason: 'a member who signed out is not told so',
    );
  });

  /// The feed tab opened once the account has answered with [interests].
  Future<void> openFeed(WidgetTester tester, Set<DrinkType> interests) async {
    prepare();
    final member = ProfilePreferences(
      displayName: '민지',
      interests: interests,
      gender: ProfileGender.female,
    );
    await phone.write('entered', <String, Object?>{'ready': true});
    profile.onPhone = member;
    await open(tester);
    deletion.server.complete(const AccountDeletionStatus(state: 'active'));
    completion.server.complete(readyAccountStatus);
    profile.server.complete(member);
    await tester.pumpAndSettle();
    await tester.tap(find.text('피드'));
    await tester.pumpAndSettle();
    expect(_route(tester), AppRoute.explore);
  }

  /// The labels of the feed chips drawn as chosen.
  List<String> chosenFeedChips(WidgetTester tester) => <String>[
    for (final chip in tester.widgetList<AppFilterChip>(
      find.byType(AppFilterChip),
    ))
      if (chip.selected) chip.label,
  ];

  testWidgets('the feed first opens on the one 관심 주종 a member chose', (
    tester,
  ) async {
    await openFeed(tester, const <DrinkType>{DrinkType.sake});
    expect(chosenFeedChips(tester), <String>['사케']);

    // The member's own choice stays when the tab is opened again.
    await tester.tap(find.byKey(const ValueKey<String>('explore-tag-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('피드').first);
    await tester.pumpAndSettle();
    expect(chosenFeedChips(tester), <String>['전체']);
  });

  testWidgets('the feed first opens on 전체 for several 관심 주종 or none', (
    tester,
  ) async {
    await openFeed(tester, const <DrinkType>{DrinkType.wine, DrinkType.sake});
    expect(chosenFeedChips(tester), <String>['전체']);
  });
}
