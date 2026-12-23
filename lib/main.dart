import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:app_links/app_links.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app/app.dart';
import 'src/app/app_start.dart';
import 'src/app/asset_warmup.dart';
import 'src/config/app_config.dart';
import 'src/core/ad_campaign.dart';
import 'src/core/contract/api.g.dart';
import 'src/core/contract/supabase_api_call.dart';
import 'src/core/errors/error_report.dart';
import 'src/core/google_analytics.dart';
import 'src/core/meta_web_pixel.dart';
import 'src/features/ad_measurement/data/ad_measurement.dart';
import 'src/features/ad_measurement/data/apple_ads_attribution.dart';
import 'src/core/saved_views.dart';
import 'src/core/address_bar.dart';
import 'src/core/browser_keep.dart';
import 'src/app/state/visitor_keep.dart';
import 'src/features/taste_card/data/claim_link.dart';
import 'src/core/secure_session_storage.dart';
import 'src/core/supabase/refused_session_watch.dart';
import 'src/core/supabase/time_limited_client.dart';
import 'src/widgets/app_input_popup.dart';
import 'src/widgets/app_network_image.dart';
import 'src/features/app_gate/data/app_gate.dart';
import 'src/features/app_gate/presentation/app_gate_view.dart';
import 'src/features/auth/data/social_auth_service.dart';
import 'src/features/catalog/data/discovery_events.dart';
import 'src/features/catalog/data/remembered_catalog_search.dart';
import 'src/features/catalog/data/contract_catalog_search_gateway.dart';
import 'src/features/editorial/data/contract_editorial_article_gateway.dart';
import 'src/features/preferences/data/contract_preference_history_gateway.dart';
import 'src/features/profile/data/contract_profile_preferences_gateway.dart';
import 'src/features/glossary/data/contract_saved_terms_gateway.dart';
import 'src/features/taste_fit/data/contract_saved_drinks_gateway.dart';
import 'src/features/profile/data/contract_support_inquiry_gateway.dart';
import 'src/features/notifications/data/firebase_phone_notifications.dart';
import 'src/features/onboarding/data/sensory_questionnaire_data.dart';
import 'src/features/notifications/data/notification_access.dart';
import 'src/features/notifications/data/phone_notification_access.dart';
import 'src/features/notifications/data/notification_prompt_memory.dart';
import 'src/features/store_review/data/store_review.dart';
import 'src/features/taste_fit/data/first_verdict_note_memory.dart';
import 'src/features/profile/data/marketing_consent_gateway.dart';
import 'src/features/profile/data/contract_account_completion_gateway.dart';
import 'src/features/profile/data/account_deletion_gateway.dart';
import 'src/features/records/data/contract_tasting_note_gateway.dart';
import 'src/features/taste_card/data/supabase_taste_card_gateway.dart';
import 'src/features/taste_fit/data/contract_taste_fit_gateway.dart';
import 'src/features/friends/data/contract_friends_gateway.dart';
import 'src/features/friends/data/contract_share_gateway.dart';
import 'src/features/friends/data/friends_words.dart' show ShareWords;
import 'src/features/friends/presentation/share_card/share_card_sender.dart';
import 'src/features/friends/data/install_clipboard.dart';
import 'src/widgets/browser_safe_area.dart';

export 'src/app/app.dart';
export 'src/app/app_flow.dart';

bool get _onPhone =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

Future<void> main() => runWithErrorReporting(
  // A debug build shows its errors on screen and in the console; only
  // release and profile builds send them, so a driven simulator does not
  // spend the collector's monthly allowance meant for members' phones.
  dsn: kDebugMode ? '' : AppConfig.sentryDsn,
  environment: AppConfig.environment,
  // The bindings start where the app runs: on the web the collector runs
  // this in a zone of its own, and Flutter refuses bindings from another.
  start: () {
    WidgetsFlutterBinding.ensureInitialized();
    enableBrowserSafeArea();
    // A web card opened from the computer's code: its ticket is read here
    // and taken out of the address before anything counts the page.
    _visitorCardLink = kIsWeb ? TasteCardVisitorLink.parse(Uri.base) : null;
    if (_visitorCardLink != null) clearAddress();
    if (kReleaseMode) ErrorWidget.builder = brokenView;
    runApp(const AppStart(start: _startApp, splash: true));
  },
);

const _keyboardHeightKey = 'keyboard_height';

/// The web card's ticket the page was opened with ([TasteCardVisitorLink]);
/// null for any other page.
({String sessionId, String resultId, String token})? _visitorCardLink;

/// The app's connection to its server, which also hears a session refused
/// because the account's deletion was asked for on another phone. One for
/// the run: a start tried again keeps it.
final _serverConnection = RefusedSessionWatch(TimeLimitedClient());

/// Everything the app needs before its first screen. A step that fails
/// leaves the member on [AppStart]'s retry, which runs this again.
Future<Widget> _startApp() async {
  AppConfig.validateSupabase();
  // Web logs in through Supabase OAuth redirects; the native client IDs are
  // only needed by the phone SDKs.
  if (!kIsWeb) AppConfig.validateSocialAuth();

  // Photos load from the server's address; a phone keeps them on the device,
  // a browser does already.
  networkImageProvider = fromServer(
    Uri.parse(AppConfig.supabaseUrl),
    kIsWeb ? NetworkImage.new : (url) => CachedNetworkImageProvider(url),
  );

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
    httpClient: _serverConnection,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      // On a phone the app finishes its own login links (SocialAuthService);
      // the package would also take the return from KakaoTalk for one.
      detectSessionInUri: !_onPhone,
      // A phone keeps the session in its secure storage; a browser has none,
      // so web stays on the package default.
      localStorage: _onPhone
          ? SecureSessionStorage.forProject(AppConfig.supabaseUrl)
          : null,
      pkceAsyncStorage: _onPhone ? const SecurePkceStorage() : null,
    ),
  );

  if (_onPhone) {
    await KakaoSdk.init(
      nativeAppKey: AppConfig.kakaoNativeAppKey,
      customScheme: AppConfig.kakaoNativeAppScheme,
    );
  }

  // A popup that rests over the keyboard opens where the keyboard's top
  // was the last time it was up on this phone.
  final preferences = await SharedPreferences.getInstance();
  restoreKeyboardHeight(
    preferences.getDouble(_keyboardHeightKey) ?? 0,
    keep: (height) =>
        unawaited(preferences.setDouble(_keyboardHeightKey, height)),
  );

  final supabaseClient = Supabase.instance.client;
  await _signInTestUser(supabaseClient);
  // What the signed-in member last saw stays on the phone for the next
  // launch, a folder per account.
  final savedViews = SavedViewFiles(
    accountId: () => supabaseClient.auth.currentUser?.id,
  );
  // Subscribe before social sign-in starts consuming the shared broadcast.
  // A cold launch can deliver the card before AppFlow has mounted.
  final incomingLinks = _incomingLinks();
  final socialAuth = SocialAuthService(
    supabaseClient,
    returnLinks: _onPhone ? AppLinks().uriLinkStream : null,
  );
  // The server's operations as the contract (contracts/openapi.yaml) names
  // them.
  final api = SoolgyulApi(
    supabaseApiCall(supabaseClient),
    server: Uri.parse(AppConfig.supabaseUrl),
  );
  final platform = kIsWeb
      ? AppPlatform.web
      : defaultTargetPlatform == TargetPlatform.iOS
      ? AppPlatform.ios
      : AppPlatform.android;
  final installed = kIsWeb ? null : await _installedApp();
  final browserKeep = kIsWeb ? LocalBrowserKeep(preferences) : null;
  if (browserKeep != null) await _keepVisitorCard(api, browserKeep);
  return AppGateView(
    load: appGateFrom(
      api,
      platform: platform,
      installedVersion: installed?.version,
    ),
    storeAddress: switch (platform) {
      AppPlatform.ios => AppConfig.appStoreUrl,
      AppPlatform.android when AppConfig.playStoreUrl.isNotEmpty =>
        AppConfig.playStoreUrl,
      AppPlatform.android when installed != null =>
        'https://play.google.com/store/apps/details?id=${installed.packageName}',
      _ => null,
    },
    child: _app(
      supabaseClient,
      api,
      savedViews,
      socialAuth,
      incomingLinks: incomingLinks,
      // A web visitor's answers and card stay in their browser for a page
      // loaded anew.
      browserKeep: browserKeep,
      adCampaign: browserKeep == null
          ? null
          : visitAdCampaign(Uri.base, browserKeep),
    ),
  );
}

/// Keeps the web card the page was opened for in this browser, so the page
/// opens on it as on a card just made here. A card that cannot be had (taken
/// by a member, past its week) leaves the page at its intro.
Future<void> _keepVisitorCard(SoolgyulApi api, BrowserKeep keep) async {
  final link = _visitorCardLink;
  if (link == null) return;
  _visitorCardLink = null;
  try {
    final card = await api.openVisitorTasteCard(
      resultId: link.resultId,
      anonymousSessionId: link.sessionId,
      conversionToken: link.token,
    );
    VisitorKeep(keep).keepCard(card.toJson());
  } catch (error) {
    debugPrint('The web card could not be opened: $error');
  }
}

/// The installed version; null when the phone will not say, which only
/// means no version of it is ever called too old.
Future<PackageInfo?> _installedApp() async {
  try {
    return await PackageInfo.fromPlatform();
  } catch (_) {
    return null;
  }
}

Widget _app(
  SupabaseClient supabaseClient,
  SoolgyulApi api,
  SavedViewFiles savedViews,
  SocialAuthService socialAuth, {
  required Stream<Uri>? incomingLinks,
  BrowserKeep? browserKeep,
  String? adCampaign,
}) {
  // One gateway makes and opens the cards and corrects their answers.
  final tasteCard = SupabaseTasteCardGateway(
    supabaseClient,
    api,
    saved: savedViews,
    adCampaign: adCampaign,
  );
  final app = App(
    incomingLinks: incomingLinks,
    installReferrer: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? _readInstallReferrerOnce
        : null,
    installClipboard: InstallClipboard.available
        ? const InstallClipboard().readOnce
        : null,
    noticeTaps: kIsWeb ? null : firebaseNoticeTaps(),
    socialAuthGateway: socialAuth,
    accountDeletionGateway: ContractAccountDeletionGateway(
      api,
      loadProviderProof: socialAuth.prepareDeletionProof,
      signOutHere: () => supabaseClient.auth.signOut(scope: SignOutScope.local),
      refusedSessions: _serverConnection.refused,
      sessionTokens: supabaseClient.auth.onAuthStateChange.map(
        (state) => state.session?.accessToken,
      ),
    ),
    cardCountLoader: () async => (await api.getMyRecordSummary()).cardCount,
    savedDrinksGateway: ContractSavedDrinksGateway(api),
    savedTermsGateway: ContractSavedTermsGateway(
      api,
      account: () => supabaseClient.auth.currentUser?.id,
    ),
    tastingNoteGateway: ContractTastingNoteGateway(api),
    sensoryQuestionnaireLoader: sensoryQuestionnaireFrom(api),
    supportInquiryGateway: ContractSupportInquiryGateway(
      api,
      supabaseApiUpload(supabaseClient),
      account: () => supabaseClient.auth.currentUser?.id,
    ),
    marketingConsentGateway: ContractMarketingConsentGateway(api),
    notificationAccess: _notifications(supabaseClient, api),
    notificationPromptMemory: DeviceNotificationPromptMemory(
      accountId: () => supabaseClient.auth.currentUser?.id,
    ),
    storeReview: const DeviceStoreReview(),
    firstVerdictNoteMemory: DeviceFirstVerdictNoteMemory(
      accountId: () => supabaseClient.auth.currentUser?.id,
    ),
    adMeasurement: MetaAdMeasurement.start(
      counted: AppConfig.countsUsage,
      appId: AppConfig.metaAppId,
    ),
    keepAppleAdsAttribution: AppleAdsAttribution.start(
      api,
      counted: AppConfig.countsUsage,
      account: () => supabaseClient.auth.currentUser?.id,
    )?.keepOnce,
    profilePreferencesGateway: ContractProfilePreferencesGateway(
      api,
      saved: savedViews,
    ),
    accountCompletionGateway: ContractAccountCompletionGateway(api),
    editorialArticleGateway: ContractEditorialArticleGateway(
      api,
      saved: savedViews,
    ),
    catalogSearchGateway: RememberedCatalogSearch(
      ContractCatalogSearchGateway(api),
    ),
    discoveryEvents: ContractDiscoveryEventGateway(api),
    analytics: MetaWebPixel.wrap(
      GoogleAnalytics.start(counted: AppConfig.countsUsage),
      counted: AppConfig.countsUsage,
    ),
    tasteCardGateway: tasteCard,
    tasteCardAnswersGateway: tasteCard,
    tasteFitGateway: ContractTasteFitGateway(api, views: savedViews),
    // Friends are the phone app's; the web serves the first record only.
    friendsGateway: kIsWeb
        ? null
        : ContractFriendsGateway(
            api,
            supabaseApiUpload(supabaseClient),
            saved: savedViews,
          ),
    shareGateway: kIsWeb
        ? null
        : ContractShareGateway(api, linkBaseUrl: AppConfig.claimLinkBaseUrl),
    shareCardSender: kIsWeb
        ? null
        : const KakaoShareCardSender(buttonTitle: ShareWords.messageButton),
    preferenceHistoryGateway: ContractPreferenceHistoryGateway(
      api,
      saved: savedViews,
    ),
    savedViews: savedViews,
    browserKeep: browserKeep,
  );
  // Warming on the web downloads every bundled picture (some 10 MB) to
  // show the few its onboarding draws; those load as they are shown.
  return kIsWeb ? app : AssetWarmup(child: app);
}

/// A debug run started with SOOL_TEST_AUTO_LOGIN=true signs in as the test
/// account from the same defines, so the simulator never needs a social
/// login. Release builds ignore the defines.
Future<void> _signInTestUser(SupabaseClient client) async {
  const enabled = String.fromEnvironment('SOOL_TEST_AUTO_LOGIN') == 'true';
  if (!kDebugMode || !enabled || client.auth.currentSession != null) return;
  try {
    await client.auth
        .signInWithPassword(
          email: const String.fromEnvironment('SOOL_TEST_EMAIL'),
          password: const String.fromEnvironment('SOOL_TEST_PASSWORD'),
        )
        .timeout(const Duration(seconds: 10));
  } catch (error) {
    debugPrint('Test auto-login failed: $error');
  }
}

/// The Play install referrer carries a web card's claim ticket into a fresh
/// install. It is handed over once; the app keeps the ticket in memory for
/// the retry on the result page.
Future<String?> _readInstallReferrerOnce() async {
  const key = 'install_referrer_consumed';
  final preferences = await SharedPreferences.getInstance();
  if (preferences.getBool(key) ?? false) return null;
  final details = await PlayInstallReferrer.installReferrer;
  await preferences.setBool(key, true);
  return details.installReferrer;
}

/// Links the phone opens in the app. A debug run started with
/// `SOOL_CLAIM_LINK=<url>` receives that link instead, as if the phone had
/// opened it, so the claim can be tried without a store install.
Stream<Uri>? _incomingLinks() {
  if (kIsWeb) return null;
  const debugLink = String.fromEnvironment('SOOL_CLAIM_LINK');
  if (kDebugMode && debugLink.isNotEmpty) {
    return Stream<Uri>.value(Uri.parse(debugLink));
  }
  final inbox = StreamController<Uri>();
  final subscription = AppLinks().uriLinkStream.listen(
    inbox.add,
    onError: inbox.addError,
    onDone: inbox.close,
  );
  inbox.onCancel = subscription.cancel;
  return inbox.stream.asBroadcastStream(
    onListen: (listener) => listener.resume(),
    onCancel: (listener) => listener.pause(),
  );
}

/// Notifications reach a phone through Firebase; a browser has none. A debug
/// build started with `SOOL_NOTIFICATIONS=pretend` (or `blocked`) pretends
/// them instead, to look at the question and the settings row without
/// asking the phone.
NotificationAccess? _notifications(SupabaseClient client, SoolgyulApi api) {
  if (kIsWeb) return null;
  const mode = String.fromEnvironment('SOOL_NOTIFICATIONS');
  if (kDebugMode && mode.isNotEmpty) {
    return PretendNotificationAccess(
      status: mode == 'blocked'
          ? NotificationStatus.blocked
          : NotificationStatus.off,
    );
  }
  return PhoneNotificationAccess(
    phone: FirebasePhoneNotifications(),
    registry: ContractPushDeviceRegistry(api),
    accountId: () => client.auth.currentUser?.id,
  );
}
