import '../../core/catalog/drink_type.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/app_dialog.dart';
import '../../widgets/failure_words.dart';

import '../../features/auth/data/social_auth_service.dart';
import '../../features/catalog/data/suggested_drinks.dart';
import '../../features/catalog/presentation/widgets/drink_kind_tabs.dart';
import '../../features/profile/data/account_completion_draft.dart';
import '../../features/profile/data/account_completion_gateway.dart';
import '../../features/profile/data/ad_consent_notice.dart';
import '../../features/notifications/data/notification_access.dart';
import '../../features/records/data/card_count.dart';
import '../../features/profile/presentation/account_deleting_dialog.dart';
import '../../features/profile/presentation/legal_document_link.dart';
import '../../features/profile/presentation/policy_update_dialog.dart';
import '../../features/profile/data/nickname_check.dart'
    show isNicknameChangeTooSoon;
import '../../features/profile/data/profile_setup_draft.dart';
import '../../navigation/app_route.dart';
import 'app_gateways.dart';
import 'claim_coordinator.dart';
import 'flow_host.dart';
import 'onboarding_coordinator.dart';
import 'record_coordinator.dart';
import 'taste_card_coordinator.dart';
import '../../core/ids.dart';
import '../../core/kept_first.dart';
import '../../features/profile/data/profile_preferences_gateway.dart';
import '../../core/errors/error_report.dart';

/// Session and profile ownership: social login, the post-login
/// continuation, sign out, account deletion and My Page preferences.
class AccountCoordinator {
  AccountCoordinator(
    this._host,
    this._gateways,
    this._onboarding,
    this._record,
    this._tasteCard,
    this._claim,
    this._cardCount, {
    required this.onSignedOut,
    required this.beforeHome,
    required this.onLanded,
    required this.onFirstCardKept,
  });

  final FlowHost _host;
  final AppGateways _gateways;
  final OnboardingCoordinator _onboarding;
  final RecordCoordinator _record;
  final TasteCardCoordinator _tasteCard;
  final ClaimCoordinator _claim;
  final CardCountNotifier _cardCount;

  /// Forgets what the app holds of the account that signed out.
  final VoidCallback onSignedOut;

  /// The account is in and home is about to open: what home draws is warmed
  /// meanwhile, so home opens complete. It ends in a bounded time.
  final Future<void> Function() beforeHome;

  /// The signed-in account has just landed on home.
  final VoidCallback onLanded;

  /// A new member's first card, made before the sign-up, is in the account:
  /// home opens next, and shows them around.
  final VoidCallback onFirstCardKept;

  /// Empty until the profile is read, as after a sign-out.
  String nickname = '';

  /// When the nickname can next be changed; null when it can now.
  DateTime? nicknameChangeableAt;
  Set<DrinkType> interests = <DrinkType>{};

  /// The member's gender, which picks the 자주 찾는 술 list; `null` for a
  /// guest or before the profile is read.
  ProfileGender? gender;
  bool profileSetupSaving = false;

  /// Completes once the account's own questions at landing are answered: a
  /// changed policy to agree to, the phone's notification question after
  /// sign-up. Home puts its own questions only after them, so two never
  /// open over each other.
  Future<void> landingQuestions = Future<void>.value();

  /// What the last save of the profile setup failed with; null while none
  /// has. The setup page says it over its button.
  Object? profileSetupSaveError;

  StreamSubscription<SocialAuthSessionEvent>? _sessionSubscription;
  StreamSubscription<void>? _deletionElsewhereSubscription;
  Future<void> _sessionEventHandling = Future<void>.value();
  int _hydrationRequest = 0;
  int _mutationRevision = 0;
  String? _completionIdempotencyKey;

  /// The terms and privacy versions the server last said are in force,
  /// which sign-up agrees to.
  AccountPolicies _policies = AccountPolicies.app;

  /// The app itself asked for the sign-out that is about to be announced.
  bool _signOutAsked = false;

  /// A withdrawal is being asked for; the end of session that comes with it
  /// is the member's own doing.
  bool _withdrawing = false;

  /// The app has left the account and no session has started since.
  bool _accountLeft = false;

  // A new sign-in can finish before a previous account's card request returns.
  int _sessionRevision = 0;
  bool _canLand(int revision) =>
      _host.mounted && !_accountLeft && revision == _sessionRevision;

  /// The record whose save found the login ended, and the account that was
  /// making it: its answers stay while the member logs in again, and its
  /// questions open again once that account has landed.
  ({TasteCardViewContext context, String? account})? _recordWaiting;

  /// The account that last landed on home.
  String? _landedAccount;
  bool _continuationInProgress = false;
  bool _continuationCompleted = false;

  /// The entry that is running, for whoever asks for it meanwhile.
  Future<void>? _continuation;

  /// A session has arrived and the app is being entered: the login screen
  /// shows it is busy and takes no other login.
  bool get enteringApp => _continuationInProgress;

  /// The entry ended at profile setup, which the account has not finished.
  bool _setupWaiting = false;

  /// A login of another account than the one whose setup was waiting is
  /// under way.
  bool _setupLeftByOther = false;
  Timer? _appEntryFallback;

  /// The app entry routes; the web never shows them.
  static const _appEntryRoutes = <AppRoute>{
    AppRoute.appLoading,
    AppRoute.appLogin,
  };

  /// Whether a session that arrives now enters the app: on the entry pages,
  /// and on those a visitor records on before logging in.
  bool get _entering {
    final route = _host.router.currentRoute;
    return _appEntryRoutes.contains(route) ||
        (!_gateways.isWeb &&
            !_continuationCompleted &&
            (route == AppRoute.onboardingWelcome ||
                route == AppRoute.onboardingResult));
  }

  void listenToSession() {
    _sessionSubscription = _gateways.socialAuth?.sessionEvents.listen(
      _handleSessionEvent,
      onError: _handleSessionError,
    );
    _deletionElsewhereSubscription = _gateways
        .accountDeletion
        ?.requestedElsewhere
        .listen((_) => _leaveDeletedElsewhere());
  }

  /// Leaves the loading screen once the saved session is known. Without an
  /// auth gateway, or when no answer arrives, login opens.
  void startAppEntry() {
    if (_gateways.socialAuth == null) {
      scheduleMicrotask(() => _leaveLoadingFor(AppRoute.appLogin));
      return;
    }
    _appEntryFallback = Timer(
      const Duration(seconds: 3),
      () => _leaveLoadingFor(AppRoute.appLogin),
    );
  }

  /// Nobody is signed in: the app opens on its welcome page, and over it on
  /// the login while a card waits to be kept.
  void _openForVisitor() {
    _leaveLoadingFor(AppRoute.onboardingWelcome);
    if (_claim.hasPending &&
        _host.router.currentRoute == AppRoute.onboardingWelcome) {
      _host.router.push(AppRoute.appLogin);
    }
  }

  void _leaveLoadingFor(AppRoute route) {
    _appEntryFallback?.cancel();
    if (!_host.mounted) return;
    if (_host.router.currentRoute != AppRoute.appLoading) return;
    _host.router.replaceRoot(route);
  }

  void dispose() {
    _appEntryFallback?.cancel();
    unawaited(_sessionSubscription?.cancel());
    unawaited(_deletionElsewhereSubscription?.cancel());
  }

  /// The auth client could not do something on its own: renew the sign-in
  /// while offline (ordinary, and tried again by the client), or finish a
  /// login that came back from the provider's page. The second is said, so
  /// the login screen is not left without a word.
  void _handleSessionError(Object error, StackTrace stack) {
    final returned = error is ReturnedLoginFailure;
    reportError(returned ? error.cause : error, stack, where: 'session');
    // A renewal that failed offline is not a login that failed: telling of
    // it would send a signed-in member to the login page on every start
    // without a connection. A login that came back and could not be
    // finished is always said, a dead connection as one.
    if (!_host.mounted || (!returned && !worthReporting(error))) return;
    if (!_entering) return;
    _host.showFeedback(failureLine(error, '로그인을 완료하지 못했어요. 다시 시도해 주세요.'));
    _leaveLoadingFor(AppRoute.appLogin);
  }

  void _handleSessionEvent(SocialAuthSessionEvent event) {
    if (!_host.mounted) return;
    // The end of a session waits for nothing that is still being asked. One
    // the app has already left (a withdrawal leaves before the client says
    // so) is not left twice.
    if (event == SocialAuthSessionEvent.signedOut) {
      if (!_accountLeft) _leaveAccount();
      return;
    }
    if (event != SocialAuthSessionEvent.noSession) _accountLeft = false;
    _sessionEventHandling = _sessionEventHandling.then(
      (_) => _processSessionEvent(event),
      onError: (_, _) => _processSessionEvent(event),
    );
  }

  Future<void> _processSessionEvent(SocialAuthSessionEvent event) async {
    if (!_host.mounted) return;
    if (_entering) {
      _appEntryFallback?.cancel();
      if (event == SocialAuthSessionEvent.noSession) {
        _openForVisitor();
      } else {
        await _enterSignedInApp();
      }
      return;
    }
    if (event == SocialAuthSessionEvent.noSession) return;
    if (await _resolvePendingDeletion() == _DeletionCheck.stopped) return;
    await hydrateProfilePreferences();
  }

  /// Social login from the app's login screen; the signed-in user goes on
  /// to profile setup, the first record or home.
  Future<void> signIn(SocialAuthProvider provider) async {
    final authGateway = _gateways.socialAuth;
    if (authGateway == null) {
      throw SocialAuthException(provider, cause: 'login is not configured');
    }
    // Back from profile setup the account is still signed in: its own
    // button goes on with the setup, as it was left, without asking the
    // provider again. Another button is another login.
    if (_setupWaiting && authGateway.signedInProvider == provider) {
      _host.router.push(AppRoute.profileSetup);
      return;
    }
    _continuationCompleted = false;
    // The setup waits for an account of another provider: what was typed
    // there is not this login's, once it goes through.
    _setupLeftByOther = _setupWaiting && authGateway.signedInProvider != null;
    try {
      final result = await authGateway.signIn(provider);
      if (_host.mounted && result == SocialAuthResult.authenticated) {
        _accountLeft = false;
        _gateways.analytics.event('login', <String, Object>{
          'method': provider.name,
        });
        await _enterSignedInApp();
      }
    } finally {
      _setupLeftByOther = false;
    }
  }

  /// A record could not be saved because the login has ended: the member
  /// is told and sent to log in, the record's answers kept for [context]
  /// to open again after. A sign-in the client still holds, which the
  /// server refused, is let go first, without the sign-out's own notice.
  Future<void> recordSessionEnded(TasteCardViewContext context) async {
    _recordWaiting = (context: context, account: _landedAccount);
    _host.showFeedback('로그인이 풀렸어요. 다시 로그인해 주세요.');
    final authGateway = _gateways.socialAuth;
    if (authGateway != null && authGateway.signedInProvider != null) {
      _signOutAsked = true;
      try {
        await authGateway.signOut();
      } catch (_) {
        // The login screen opens all the same; a new login replaces it.
      } finally {
        _signOutAsked = false;
      }
    }
    if (!_host.mounted) return;
    _continuationCompleted = false;
    _host.router.replaceRoot(AppRoute.appLogin);
  }

  /// Opens the account on home, and over it the questions of a record
  /// that was waiting for this login, as they were left.
  void _openHome() {
    final waiting = _takeWaitingRecord();
    _host.router.replaceStack(switch (waiting) {
      TasteCardViewContext.repeatRecord => const <AppRoute>[
        AppRoute.home,
        AppRoute.recordSearch,
        AppRoute.recordQuestions,
      ],
      TasteCardViewContext.firstOnboarding => const <AppRoute>[
        AppRoute.home,
        AppRoute.onboardingSearch,
        AppRoute.onboardingQuestions,
      ],
      null => const <AppRoute>[AppRoute.home],
    });
  }

  /// The record left waiting for this login, when the account that has
  /// landed is the one that was making it. The sign-out forgot what the
  /// phone kept of it, so it is kept again for the account. Another
  /// account's login drops its answers: they were not this account's.
  TasteCardViewContext? _takeWaitingRecord() {
    final waiting = _recordWaiting;
    _recordWaiting = null;
    final account = _gateways.socialAuth?.signedInAccountId;
    _landedAccount = account;
    if (waiting == null) return null;
    if (account != null && account == waiting.account) {
      switch (waiting.context) {
        case TasteCardViewContext.repeatRecord:
          _record.keep();
        case TasteCardViewContext.firstOnboarding:
          _onboarding.keep();
      }
      return waiting.context;
    }
    _onboarding.resetAfterSignOut();
    _record.resetAfterSignOut();
    return null;
  }

  /// Asks for the sign-out. What follows it happens in [_leaveAccount], when
  /// the session's end is announced.
  Future<void> signOut() async {
    final authGateway = _gateways.socialAuth;
    if (authGateway == null) {
      throw StateError('no auth gateway to sign out with');
    }
    _signOutAsked = true;
    try {
      // While the session can still ask the server to.
      if (!_gateways.isWeb) await _gateways.notifications?.forgetThisPhone();
      await authGateway.signOut();
    } finally {
      _signOutAsked = false;
    }
  }

  /// What a member is told whose sign-in ended because the account's
  /// deletion was asked for on another phone.
  static const _deletedElsewhereLine =
      '계정 삭제가 접수돼 로그아웃됐어요. 7일 이내에 다시 로그인하면 복구돼요.';

  /// The server refused this phone's sign-in: the account's deletion was
  /// asked for on another phone after it began. The account is left at
  /// once, as a sign-out would leave it, rather than read as empty; this
  /// phone's copy of the session goes after it. A withdrawal of this
  /// phone's own, or an account already left, is not left again.
  void _leaveDeletedElsewhere() {
    if (!_host.mounted || _accountLeft || _withdrawing) return;
    _leaveAccount(deletedElsewhere: true);
    unawaited(
      _gateways.socialAuth?.signOut().catchError((Object _) {}) ??
          Future<void>.value(),
    );
  }

  /// A sign-out the member did not ask for: the server is asked whether the
  /// account was set to be deleted meanwhile, and the member told so, or
  /// told only that they were signed out. Nothing is said once another
  /// sign-in has started.
  Future<void> _tellWhySignedOut() async {
    final deletedElsewhere =
        await _gateways.accountDeletion?.scheduledAfterSignOut() ?? false;
    if (!_host.mounted || !_accountLeft) return;
    _host.showFeedback(
      deletedElsewhere ? _deletedElsewhereLine : '로그아웃됐어요. 다시 로그인해 주세요.',
    );
  }

  /// The session ended: nothing of the account stays in the app or on the
  /// phone, and the entry screen opens. A member who did not ask for it (the
  /// server refused to renew the sign-in, or another tab signed out) is told
  /// why. [deletedElsewhere] is the server refusing the sign-in because the
  /// account's deletion was asked for on another phone.
  void _leaveAccount({bool deletedElsewhere = false}) {
    final withdrew = _withdrawing;
    final asked = _signOutAsked || withdrew;
    _signOutAsked = false;
    _withdrawing = false;
    _accountLeft = true;
    _sessionRevision++;
    _hydrationRequest++;
    _mutationRevision++;
    nickname = '';
    nicknameChangeableAt = null;
    interests = <DrinkType>{};
    gender = null;
    _completionIdempotencyKey = null;
    _policies = AccountPolicies.app;
    _tasteCard.reset();
    if (_recordWaiting == null) {
      _onboarding.resetAfterSignOut();
      _record.resetAfterSignOut();
    }
    _claim.resetAfterSignOut();
    onSignedOut();
    _continuationCompleted = false;
    _continuationInProgress = false;
    _setupWaiting = false;
    _appEntryFallback?.cancel();
    if (withdrew) {
      _host.showFeedback('계정 삭제가 접수됐어요. 7일 이내에 다시 로그인하면 복구돼요.', success: true);
    } else if (deletedElsewhere) {
      _host.showFeedback(_deletedElsewhereLine);
    } else if (!asked) {
      unawaited(_tellWhySignedOut());
    }
    _host.router.replaceRoot(
      _gateways.isWeb ? AppRoute.onboardingWelcome : AppRoute.appLogin,
    );
  }

  /// App entry with a session: a finished account lands on home, an
  /// unfinished one continues with profile setup. Runs once per sign-in:
  /// the session's announcement and the login button both ask for it, and
  /// the one that asks second ends when the running entry does, so the
  /// button stays busy until the app has opened.
  Future<void> _enterSignedInApp() {
    if (_continuationCompleted) return Future<void>.value();
    if (_continuationInProgress) return _continuation ?? Future<void>.value();
    return _continuation = _continueSignedIn();
  }

  Future<void> _continueSignedIn() async {
    final revision = _sessionRevision;
    if (_setupLeftByOther) {
      _setupLeftByOther = false;
      _completionIdempotencyKey = null;
      _onboarding.state.clearSetupAnswers();
    }
    _setupWaiting = false;
    _host.refresh(() => _continuationInProgress = true);
    try {
      if (await _enterFromPhone() || !_canLand(revision)) return;
      // The sign-up state is asked while the deletion state is checked.
      final accountGateway = _gateways.accountCompletion;
      var statusRequest = accountGateway?.fetchStatus();
      statusRequest?.ignore();
      final deletion = await _resolvePendingDeletion();
      if (!_canLand(revision)) return;
      if (deletion == _DeletionCheck.stopped) {
        _leaveLoadingFor(AppRoute.appLogin);
        return;
      }
      // What was asked before a restore still describes the waiting account.
      if (deletion == _DeletionCheck.restored) {
        statusRequest = accountGateway?.fetchStatus();
      }
      AccountCompletionStatus? accountStatus;
      if (statusRequest != null) {
        try {
          accountStatus = await statusRequest;
          if (!_canLand(revision)) return;
          _policies = accountStatus.policies;
        } catch (error) {
          if (!_canLand(revision)) return;
          _host.showFeedback(
            failureLine(error, '가입 상태를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.'),
          );
          _leaveLoadingFor(AppRoute.appLogin);
          return;
        }
      }
      if (!_canLand(revision)) return;
      if (accountStatus?.deletionState == 'scheduled') {
        _continuationCompleted = true;
        _host.showFeedback('계정 상태를 확인하지 못했어요. 다시 로그인해 주세요.');
        _leaveLoadingFor(AppRoute.appLogin);
        return;
      }
      if (accountStatus != null && accountStatus.policyUpdateRequired) {
        final agreed = await _askPolicyUpdate(accountStatus);
        if (!_canLand(revision)) return;
        if (agreed == null) {
          _leaveLoadingFor(AppRoute.appLogin);
          return;
        }
        accountStatus = agreed;
      }
      if (accountStatus == null || accountStatus.isReady) {
        _continuationCompleted = true;
        _rememberEntered();
        // The profile loads while the landing is worked out. A failed
        // profile fetch already told the user; the app still opens.
        await _landSignedIn(alongside: hydrateProfilePreferences());
        return;
      }
      await hydrateProfilePreferences(prefillProfileSetup: true);
      if (!_canLand(revision)) return;
      _continuationCompleted = true;
      _openProfileSetup();
    } finally {
      if (_host.mounted && revision == _sessionRevision) {
        _host.refresh(() => _continuationInProgress = false);
      }
    }
  }

  /// Back from profile setup returns to the login screen, where the
  /// account's own button leads to the setup again.
  void _openProfileSetup() {
    _setupWaiting = true;
    _host.router
      ..replaceRoot(AppRoute.appLogin)
      ..push(AppRoute.profileSetup);
  }

  /// The mark the phone keeps once an account has entered as ready.
  static const _enteredName = 'entered';

  /// The next launch may open home before the account is asked about.
  void _rememberEntered() {
    unawaited(
      _gateways.savedViews?.write(_enteredName, <String, Object?>{
        'ready': true,
      }),
    );
  }

  /// Opens home at once for a member the phone remembers: the profile and
  /// the screens come from what it kept, and the account is checked behind
  /// home instead of in front of it. False when the phone keeps nothing of
  /// this account (a first sign-in, a new phone, after a sign-out) or a web
  /// card is waiting to be claimed; the entry then asks first, as before.
  Future<bool> _enterFromPhone() async {
    final revision = _sessionRevision;
    final saved = _gateways.savedViews;
    final keeper = switch (_gateways.profilePreferences) {
      final KeepsLast<ProfilePreferences> keeper => keeper,
      _ => null,
    };
    if (saved == null || keeper == null || _claim.hasPending) return false;
    final entered = await saved.read(_enteredName);
    final kept = await keeper.kept();
    final name = kept?.displayName?.trim() ?? '';
    if (!_canLand(revision)) return true;
    if (entered is! Map || entered['ready'] != true) return false;
    if (kept == null || name.isEmpty) return false;
    _host.refresh(() {
      nickname = name;
      interests = Set<DrinkType>.of(kept.interests);
      gender = kept.gender;
    });
    _continuationCompleted = true;
    _cardCount.refresh();
    await beforeHome();
    if (!_canLand(revision)) return true;
    if (_claim.hasPending) {
      _continuationCompleted = false;
      return false;
    }
    _openHome();
    onLanded();
    final confirming = _confirmAccountBehindHome();
    landingQuestions = confirming;
    unawaited(confirming);
    return true;
  }

  /// What [_enterFromPhone] skipped: since the phone's copy was kept, the
  /// account may have been set to be deleted, or may need its profile again.
  /// A server that cannot be reached or fails changes nothing; the member
  /// keeps reading what the phone kept. A sign-in that is no longer valid is
  /// not found here: its end is announced, and [_leaveAccount] hears it.
  Future<void> _confirmAccountBehindHome() async {
    final accountGateway = _gateways.accountCompletion;
    var statusRequest = accountGateway?.fetchStatus();
    statusRequest?.ignore();
    final deletion = await _resolvePendingDeletion(tellFailure: false);
    if (deletion == _DeletionCheck.stopped ||
        deletion == _DeletionCheck.unreachable) {
      return;
    }
    if (deletion == _DeletionCheck.restored) {
      statusRequest = accountGateway?.fetchStatus();
    }
    AccountCompletionStatus? accountStatus;
    try {
      accountStatus = await statusRequest;
    } catch (_) {
      return;
    }
    if (accountStatus != null) _policies = accountStatus.policies;
    // The member may have left while the account was being asked about.
    if (!_host.mounted || !_continuationCompleted) return;
    if (accountStatus?.deletionState == 'scheduled') {
      unawaited(_gateways.savedViews?.remove(_enteredName));
      _host.showFeedback('계정 상태를 확인하지 못했어요. 다시 로그인해 주세요.');
      _host.router.replaceRoot(AppRoute.appLogin);
      return;
    }
    if (accountStatus != null && accountStatus.policyUpdateRequired) {
      // Over home, which waits behind the popup until the member answers.
      final agreed = await _askPolicyUpdate(accountStatus);
      if (agreed == null || !_host.mounted) return;
      accountStatus = agreed;
    }
    if (accountStatus != null && !accountStatus.isReady) {
      unawaited(_gateways.savedViews?.remove(_enteredName));
      await hydrateProfilePreferences(
        prefillProfileSetup: true,
        tellFailure: false,
      );
      if (!_host.mounted) return;
      _openProfileSetup();
      return;
    }
    await hydrateProfilePreferences(tellFailure: false);
  }

  /// Asks a member who signed up under an earlier version of the terms or
  /// the privacy policy to agree to the versions in [status], and nothing
  /// else. The status after agreeing, or null when the member chose
  /// 로그아웃, and is signed out, or no popup could open.
  Future<AccountCompletionStatus?> _askPolicyUpdate(
    AccountCompletionStatus status,
  ) async {
    final gateway = _gateways.accountCompletion;
    // The host's own context sits above the Navigator; a popup needs one
    // from inside it.
    final context = _host.router.navigatorKey.currentContext;
    if (gateway == null || context == null || !context.mounted) return null;
    AccountCompletionStatus? agreed;
    final stayed = await showAppDialog<bool>(
      context: context,
      dismissible: false,
      builder: (dialogContext) => PolicyUpdateDialog(
        changes: status.policies.changes,
        onOpenDocument: (document) =>
            unawaited(openLegalDocument(dialogContext, document)),
        onAgree: () async {
          try {
            agreed = await gateway.acceptPolicyUpdate(status.policies);
          } catch (error) {
            _host.showFeedback(
              failureLine(error, '약관 동의를 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'),
            );
            rethrow;
          }
        },
      ),
    );
    if (!_host.mounted) return null;
    if (stayed == true && agreed != null) return agreed;
    // 로그아웃, unless the account has been left meanwhile.
    if (!_accountLeft) {
      try {
        await signOut();
      } catch (error, stack) {
        reportError(error, stack, where: 'policy update sign-out');
      }
    }
    return null;
  }

  /// Schedules the withdrawal and leaves the account. Once the server has
  /// scheduled it, the account is left whatever becomes of this phone's
  /// sign-out, which the deletion gateway does itself.
  Future<void> requestAccountDeletion() async {
    final notifications = _gateways.isWeb ? null : _gateways.notifications;
    _withdrawing = true;
    try {
      // While the session can still ask the server to; a failure here
      // never holds the withdrawal back.
      try {
        await notifications?.forgetThisPhone();
      } catch (_) {}
      try {
        await _gateways.accountDeletion!.requestDeletion();
      } catch (_) {
        // Nothing was scheduled: the member stays, and so does this phone.
        unawaited(notifications?.resume());
        rethrow;
      }
      // The end of session may not be announced yet, or at all: leave now.
      if (_withdrawing && _host.mounted) _leaveAccount();
    } finally {
      _withdrawing = false;
    }
  }

  /// Lands on home after profile setup.
  Future<void> _finishSignedInEntry() async {
    if (!_host.mounted) return;
    await _landSignedIn(signedUp: true);
  }

  /// Shows a waiting web card over home after sign-in and [alongside].
  /// A new member's own first card is kept without being shown again: they
  /// have just read it, and home shows them around.
  Future<void> _landSignedIn({
    Future<void>? alongside,
    bool signedUp = false,
  }) async {
    final revision = _sessionRevision;
    final ownCard = signedUp && _claim.hasOwn;
    final claimed = await _claim.claimPending();
    if (!claimed && _canLand(revision)) {
      _cardCount.refresh();
      await Future.wait(<Future<void>>[?alongside, beforeHome()]);
    } else {
      await alongside;
    }
    if (!_canLand(revision)) return;
    // A paste or another link may arrive while the first save or home loads.
    if (_claim.hasPending) return _landSignedIn();
    if (ownCard && _tasteCard.state.result?.isSaved == true) {
      await beforeHome();
      if (!_canLand(revision)) return;
      _takeWaitingRecord();
      _host.router.replaceRoot(AppRoute.home);
      onFirstCardKept();
    } else if (claimed) {
      _takeWaitingRecord();
      _host.router
        ..replaceRoot(AppRoute.home)
        ..push(AppRoute.onboardingResult);
    } else {
      _openHome();
    }
    onLanded();
  }

  /// [tellFailure] false is the check behind home: a failed check answers
  /// [_DeletionCheck.unreachable] and nobody is told.
  Future<_DeletionCheck> _resolvePendingDeletion({
    bool tellFailure = true,
  }) async {
    final gateway = _gateways.accountDeletion;
    if (gateway == null) return _DeletionCheck.active;
    try {
      final status = await gateway.fetchStatus();
      if (!_host.mounted) return _DeletionCheck.stopped;
      if (status.state == 'active') return _DeletionCheck.active;
      // Signing in again within the 7 days is the restore: the account
      // goes on like any signed-in one, and is only told so.
      if (status.canRestore) {
        await gateway.restore();
        if (!_host.mounted) return _DeletionCheck.stopped;
        _host.showFeedback('삭제가 취소되고 계정이 복구됐어요.', success: true);
        return _DeletionCheck.restored;
      }
      // The host's own context sits above the Navigator; a popup needs
      // one from inside it.
      final context = _host.router.navigatorKey.currentContext;
      if (context == null || !context.mounted) return _DeletionCheck.stopped;
      await showAppDialog<void>(
        context: context,
        dismissible: false,
        builder: (_) => const AccountDeletingDialog(),
      );
      await signOut();
      return _DeletionCheck.stopped;
    } catch (error) {
      if (!tellFailure) return _DeletionCheck.unreachable;
      // Refused because the deletion was asked for on another phone: the
      // account has been left, and the member told why.
      if (_host.mounted && !_accountLeft) {
        _host.showFeedback(
          failureLine(error, '계정 상태를 확인하지 못했어요. 다시 로그인해 주세요.'),
        );
      }
      return _DeletionCheck.stopped;
    }
  }

  Future<bool> hydrateProfilePreferences({
    bool prefillProfileSetup = false,
    bool tellFailure = true,
  }) async {
    final profileGateway = _gateways.profilePreferences;
    if (profileGateway == null) return true;

    final hydrationRequest = ++_hydrationRequest;
    final mutationRevision = _mutationRevision;
    try {
      final preferences = await profileGateway.fetchProfilePreferences();
      if (!_host.mounted ||
          hydrationRequest != _hydrationRequest ||
          mutationRevision != _mutationRevision) {
        return false;
      }
      _host.refresh(() {
        final displayName = preferences.displayName?.trim();
        if (displayName != null && displayName.isNotEmpty) {
          nickname = displayName;
        }
        nicknameChangeableAt = preferences.displayNameChangeableAt;
        interests = Set<DrinkType>.of(preferences.interests);
        gender = preferences.gender;
        if (prefillProfileSetup) {
          // What the member typed on an earlier visit to the setup page
          // stays; the account's own values fill only what is empty.
          final typed = _onboarding.state.profileSetupDraft;
          _onboarding.state.updateProfile(
            ProfileSetupDraft(
              displayName: typed.displayName.isEmpty
                  ? displayName ?? ''
                  : typed.displayName,
              interestedDrinkTypes: typed.interestedDrinkTypes.isEmpty
                  ? preferences.interests
                  : typed.interestedDrinkTypes,
            ),
          );
        }
      });
      // The member's 자주 찾는 술 are looked up now, so a search page shows
      // them the moment it opens.
      final catalogSearch = _gateways.catalogSearch;
      if (catalogSearch != null) {
        unawaited(
          SuggestedDrinks.load(
            catalogSearch,
            SuggestedDrinksFor.member(gender),
            kind: drinkKindsInterestsFirst(interests).first,
          ),
        );
      }
      return true;
    } catch (error) {
      if (tellFailure &&
          _host.mounted &&
          hydrationRequest == _hydrationRequest) {
        _host.showFeedback(
          failureLine(error, '프로필 정보를 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'),
        );
      }
      return false;
    }
  }

  void updateProfileSetup(ProfileSetupDraft updatedDraft) {
    _host.refresh(() {
      _completionIdempotencyKey = null;
      _onboarding.state.updateProfile(updatedDraft);
    });
  }

  void updateAccountCompletion(AccountCompletionDraft updatedDraft) {
    _host.refresh(() {
      _completionIdempotencyKey = null;
      _onboarding.state.updateAccountCompletion(updatedDraft);
    });
  }

  /// Saves the name, the birthday and the agreements together. The 관심 주종
  /// an account already had are kept with them.
  Future<void> completeProfileSetup() async {
    final profileDraft = _onboarding.state.profileSetupDraft;
    final accountDraft = _onboarding.state.accountCompletionDraft;
    final profileGateway = _gateways.profilePreferences;
    if (profileSetupSaving ||
        !profileDraft.hasValidDisplayName ||
        !accountDraft.canComplete) {
      return;
    }
    _host.refresh(() {
      profileSetupSaving = true;
      profileSetupSaveError = null;
    });
    try {
      var savedDisplayName = profileDraft.displayName;
      var agreedToAds = false;
      final accountGateway = _gateways.accountCompletion;
      final savedInterests =
          profileGateway == null || !profileDraft.hasValidDrinkInterests
          ? profileDraft.interestedDrinkTypes
          : await profileGateway.replaceDrinkInterests(
              profileDraft.interestedDrinkTypes,
            );
      if (accountGateway != null) {
        _completionIdempotencyKey ??= createUuidV4();
        final status = await accountGateway.complete(
          CompleteAccountRequest.fromDraft(
            idempotencyKey: _completionIdempotencyKey!,
            displayName: profileDraft.displayName,
            draft: accountDraft,
            policies: _policies,
          ),
        );
        savedDisplayName = status.displayName ?? profileDraft.displayName;
        agreedToAds = status.marketingOptIn;
        _gateways.analytics.event('sign_up');
        await _markSignedUpForAdMeasurement();
      } else if (profileGateway != null) {
        savedDisplayName = (await profileGateway.updateDisplayName(
          profileDraft.displayName,
        )).displayName;
      }
      if (!_host.mounted) return;
      _host.refresh(() {
        _completionIdempotencyKey = null;
        _mutationRevision += 1;
        _setupWaiting = false;
        nickname = savedDisplayName;
        interests = Set<DrinkType>.of(savedInterests);
      });
      // The phone keeps the finished profile too, read again behind home:
      // the one it kept before setup had no name yet.
      _rememberEntered();
      unawaited(hydrateProfilePreferences(tellFailure: false));
      final asked = Completer<void>();
      landingQuestions = asked.future;
      try {
        await _finishSignedInEntry();
        if (agreedToAds) await _startAgreedNotifications(on: DateTime.now());
      } finally {
        asked.complete();
      }
    } catch (error) {
      // The setup page says it, over its agreements sheet.
      profileSetupSaveError = error;
    } finally {
      if (_host.mounted) {
        _host.refresh(() => profileSetupSaving = false);
      } else {
        profileSetupSaving = false;
      }
    }
  }

  /// Home asks about ad measurement only on the phone a member signed up
  /// on; before home opens, so the question finds the mark.
  Future<void> _markSignedUpForAdMeasurement() async {
    try {
      await _gateways.adMeasurement?.signedUp();
    } catch (error, stack) {
      reportError(error, stack, where: 'ad measurement');
    }
  }

  /// Agreeing at sign-up asks the phone right away, as 「알림 받기」 in 설정
  /// does. The agreement stays as chosen whatever the phone answers, and
  /// the sheet after a record never asks this member again.
  Future<void> _startAgreedNotifications({required DateTime on}) async {
    if (!_host.mounted || _accountLeft) return;
    final access = _gateways.isWeb ? null : _gateways.notifications;
    var phoneOn = false;
    if (access != null) {
      try {
        phoneOn = await access.turnOn() == NotificationStatus.on;
      } catch (error, stack) {
        reportError(error, stack, where: 'sign-up notifications');
      }
      try {
        await _gateways.notificationPromptMemory?.stopAsking();
      } catch (error, stack) {
        reportError(error, stack, where: 'sign-up notifications');
      }
    }
    _tellAdConsent(on: on, phoneOn: phoneOn);
  }

  /// Said on the page the member lands on: the setup page is gone by now.
  void _tellAdConsent({required DateTime on, required bool phoneOn}) {
    if (!_host.mounted || _accountLeft) return;
    final notice = adConsentNotice(accepted: true, on: on);
    _host.showFeedback(phoneOn ? '알림을 켰어요. $notice' : notice, success: true);
  }

  /// Saves the nickname from the My Page sheet; the sheet closes on true
  /// and shows the failure itself, which is thrown on to it.
  Future<bool> saveNickname(String updated) async {
    final profileGateway = _gateways.profilePreferences;
    if (profileGateway == null) {
      _host.refresh(() {
        _mutationRevision += 1;
        nickname = updated;
      });
      return true;
    }
    final DisplayNameChange change;
    try {
      change = await profileGateway.updateDisplayName(updated);
    } catch (error) {
      // Too soon: the server knows the day this one did not, so read it.
      if (isNicknameChangeTooSoon(error)) {
        await hydrateProfilePreferences(tellFailure: false);
      }
      rethrow;
    }
    if (!_host.mounted) return false;
    _host.refresh(() {
      _mutationRevision += 1;
      nickname = change.displayName;
      nicknameChangeableAt = change.changeableAt;
    });
    return true;
  }

  /// Whether a nickname is free, for the fields that ask while it is typed;
  /// without the server's answer it is taken as free, and saving says.
  Future<bool> nicknameAvailable(String nickname) async =>
      await _gateways.accountCompletion?.nicknameAvailable(nickname) ?? true;

  /// Stores the drink interests from the My Page sheet; the sheet stays
  /// open and says so when this fails, with what it failed with.
  Future<bool> saveProfileInterests(Set<DrinkType> updated) async {
    final profileGateway = _gateways.profilePreferences;
    if (profileGateway == null) {
      _host.refresh(() {
        _mutationRevision += 1;
        interests = Set<DrinkType>.of(updated);
      });
      return true;
    }
    final savedInterests = await profileGateway.replaceDrinkInterests(updated);
    if (!_host.mounted) return false;
    _host.refresh(() {
      _mutationRevision += 1;
      interests = Set<DrinkType>.of(savedInterests);
    });
    return true;
  }
}

/// What the check for a pending account deletion found.
enum _DeletionCheck {
  /// No deletion is waiting.
  active,

  /// One was waiting and the member took the account back.
  restored,

  /// The entry ends here: the member left, or the state is unknown.
  stopped,

  /// The check failed behind home, and nobody was told.
  unreachable,
}
