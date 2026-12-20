import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics.dart';
import '../core/errors/error_report.dart';
import '../design/app_theme.dart';
import '../features/friends/data/notice_tap.dart';
import '../features/auth/data/social_auth_service.dart';
import '../features/catalog/data/catalog_search_gateway.dart';
import '../features/catalog/data/discovery_events.dart';
import '../features/friends/data/friends_gateway.dart';
import '../features/friends/data/share_gateway.dart';
import '../features/friends/presentation/share_card/share_card_sender.dart';
import '../features/editorial/data/editorial_article_gateway.dart';
import '../features/glossary/data/saved_terms.dart';
import '../features/glossary/data/saved_terms_provider.dart';
import '../features/preferences/data/preference_history_content.dart';
import '../features/preferences/data/preference_history_providers.dart';
import '../features/onboarding/data/sensory_questionnaire_data.dart';
import '../features/profile/data/profile_preferences_gateway.dart';
import '../features/records/data/card_count.dart';
import '../features/taste_fit/data/saved_drinks_gateway.dart';
import '../features/records/data/tasting_note_gateway.dart';
import '../features/profile/data/support_inquiry_gateway.dart';
import '../features/notifications/data/notification_access.dart';
import '../features/notifications/data/notification_prompt_memory.dart';
import '../features/store_review/data/store_review.dart';
import '../features/taste_fit/data/first_verdict_note_memory.dart';
import '../features/profile/data/marketing_consent_gateway.dart';
import '../features/profile/data/account_completion_gateway.dart';
import '../features/profile/data/account_deletion_gateway.dart';
import '../features/taste_card/data/taste_card_answers_gateway.dart';
import '../features/taste_card/data/taste_card_gateway.dart';
import '../features/taste_fit/data/label_photo_picker.dart';
import '../features/taste_fit/data/taste_fit_gateway.dart';
import '../navigation/app_route.dart';
import '../navigation/app_router.dart';
import 'app_flow.dart';
import 'state/visitor_keep.dart';
import '../core/browser_keep.dart';
import '../core/saved_views.dart';
import '../features/ad_measurement/data/ad_measurement.dart';

const _designQa = bool.fromEnvironment('SOOL_DESIGN_QA');

class App extends StatefulWidget {
  const App({
    this.socialAuthGateway,
    this.profilePreferencesGateway,
    this.cardCountLoader,
    this.savedDrinksGateway,
    this.savedTermsGateway,
    this.tastingNoteGateway,
    this.supportInquiryGateway,
    this.marketingConsentGateway,
    this.notificationAccess,
    this.notificationPromptMemory,
    this.storeReview,
    this.firstVerdictNoteMemory,
    this.adMeasurement,
    this.keepAppleAdsAttribution,
    this.accountCompletionGateway,
    this.accountDeletionGateway,
    this.editorialArticleGateway,
    this.catalogSearchGateway,
    this.discoveryEvents,
    this.tasteCardGateway,
    this.tasteCardAnswersGateway,
    this.tasteFitGateway,
    this.friendsGateway,
    this.shareGateway,
    this.shareCardSender,
    this.labelPhotoPicker,
    this.savedViews,
    this.analytics = const NoAnalytics(),
    this.preferenceHistoryGateway,
    this.sensoryQuestionnaireLoader = noSensoryQuestionnaire,
    this.isWeb = kIsWeb && !_designQa,
    this.incomingLinks,
    this.installReferrer,
    this.installClipboard,
    this.noticeTaps,
    this.browserKeep,
    super.key,
  });

  /// The web serves onboarding only and hands off to the mobile app. A
  /// design QA run (SOOL_DESIGN_QA) serves every screen so they can be
  /// reviewed in a browser.
  final bool isWeb;

  /// Links opened in the app and the Play install referrer; both carry a
  /// web card's claim ticket. The web has neither.
  final Stream<Uri>? incomingLinks;
  final Future<String?> Function()? installReferrer;
  final Future<String?> Function()? installClipboard;
  final Stream<NoticeTap>? noticeTaps;

  /// The web visitor's own browser, which keeps their answers and card so
  /// a page loaded anew goes on from where they were. The app has none.
  final BrowserKeep? browserKeep;

  final SocialAuthGateway? socialAuthGateway;
  final ProfilePreferencesGateway? profilePreferencesGateway;
  final CardCountLoader? cardCountLoader;
  final SavedDrinksGateway? savedDrinksGateway;

  /// Keeps 나의 용어 사전; `null` leaves the help balloons without a save.
  final SavedTermsGateway? savedTermsGateway;
  final TastingNoteGateway? tastingNoteGateway;
  final SupportInquiryGateway? supportInquiryGateway;
  final MarketingConsentGateway? marketingConsentGateway;
  final NotificationAccess? notificationAccess;
  final NotificationPromptMemory? notificationPromptMemory;
  final StoreReview? storeReview;
  final FirstVerdictNoteMemory? firstVerdictNoteMemory;
  final AdMeasurement? adMeasurement;

  /// Apple Ads: hands this iPhone install's token to the server for the
  /// signed-in account; `null` off a counted iPhone build.
  final Future<void> Function()? keepAppleAdsAttribution;
  final AccountCompletionGateway? accountCompletionGateway;
  final AccountDeletionGateway? accountDeletionGateway;
  final EditorialArticleGateway? editorialArticleGateway;
  final CatalogSearchGateway? catalogSearchGateway;
  final DiscoveryEventGateway? discoveryEvents;
  final TasteCardGateway? tasteCardGateway;
  final TasteCardAnswersGateway? tasteCardAnswersGateway;
  final TasteFitGateway? tasteFitGateway;
  final FriendsGateway? friendsGateway;
  final ShareGateway? shareGateway;
  final ShareCardSender? shareCardSender;
  final LabelPhotoPicker? labelPhotoPicker;
  final SavedViews? savedViews;

  /// Counts the screens opened and the steps reached.
  final Analytics analytics;
  final PreferenceHistoryGateway? preferenceHistoryGateway;
  final SensoryQuestionnaireLoader sensoryQuestionnaireLoader;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final AppRoute _initialRoute;
  late final AppRouter _router;
  AppRoute? _countedRoute;

  @override
  void initState() {
    super.initState();
    const nativeRequested = String.fromEnvironment('SOOL_SCREEN');
    final requestedRoute = nativeRequested.isEmpty
        ? AppRoute.fromUri(Uri.base)
        : AppRoute.fromLegacyName(nativeRequested);
    final entryRoute = nativeRequested.isNotEmpty && !kDebugMode
        ? requestedRoute.safeDirectEntryRoute
        : requestedRoute;
    // The app always starts with loading, then login or home; only a
    // requested debug screen opens elsewhere.
    _initialRoute = widget.isWeb
        ? entryRoute.webRoute
        : nativeRequested.isEmpty
        ? AppRoute.appLoading
        : entryRoute;
    final keep = widget.browserKeep;
    final visitor = widget.isWeb && keep != null ? VisitorKeep(keep) : null;
    final resume = visitor?.resume();
    _router = AppRouter(
      initialRoute: _initialRoute,
      redirect: widget.isWeb ? (route) => route.webRoute : null,
      child: AppFlow(
        initialRoute: _initialRoute,
        isWeb: widget.isWeb,
        visitorKeep: visitor,
        visitorResume: resume,
        incomingLinks: widget.incomingLinks,
        installReferrer: widget.installReferrer,
        installClipboard: widget.installClipboard,
        noticeTaps: widget.noticeTaps,
        socialAuthGateway: widget.socialAuthGateway,
        profilePreferencesGateway: widget.profilePreferencesGateway,
        savedDrinksGateway: widget.savedDrinksGateway,
        tastingNoteGateway: widget.tastingNoteGateway,
        supportInquiryGateway: widget.supportInquiryGateway,
        marketingConsentGateway: widget.marketingConsentGateway,
        notificationAccess: widget.notificationAccess,
        notificationPromptMemory: widget.notificationPromptMemory,
        storeReview: widget.storeReview,
        firstVerdictNoteMemory: widget.firstVerdictNoteMemory,
        adMeasurement: widget.adMeasurement,
        keepAppleAdsAttribution: widget.keepAppleAdsAttribution,
        accountCompletionGateway: widget.accountCompletionGateway,
        accountDeletionGateway: widget.accountDeletionGateway,
        editorialArticleGateway: widget.editorialArticleGateway,
        catalogSearchGateway: widget.catalogSearchGateway,
        discoveryEvents: widget.discoveryEvents,
        tasteCardGateway: widget.tasteCardGateway,
        tasteCardAnswersGateway: widget.tasteCardAnswersGateway,
        tasteFitGateway: widget.tasteFitGateway,
        friendsGateway: widget.friendsGateway,
        shareGateway: widget.shareGateway,
        shareCardSender: widget.shareCardSender,
        labelPhotoPicker: widget.labelPhotoPicker,
        savedViews: widget.savedViews,
        analytics: widget.analytics,
        sensoryQuestionnaireLoader: widget.sensoryQuestionnaireLoader,
      ),
    );
    if (resume != null) _router.resumeAt(resume.stack);
    _router.addListener(_countScreen);
    _countScreen();
  }

  /// Each screen is counted once as it comes to the front.
  void _countScreen() {
    final route = _router.currentRoute;
    if (route == _countedRoute) return;
    _countedRoute = route;
    widget.analytics.screen(route.name);
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The app's shared state; what it reads from the server comes in through
    // this widget, so tests and design review run on their own gateways.
    return ProviderScope(
      // A failed read shows its message and a retry; nothing retries alone.
      retry: (_, _) => null,
      observers: const [ErrorReportingObserver()],
      overrides: [
        cardCountLoaderProvider.overrideWithValue(widget.cardCountLoader),
        savedTermsGatewayProvider.overrideWithValue(widget.savedTermsGateway),
        preferenceHistoryGatewayProvider.overrideWithValue(
          widget.preferenceHistoryGateway,
        ),
      ],
      child: MaterialApp.router(
        title: '술결',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: const Locale('ko'),
        supportedLocales: const <Locale>[Locale('ko'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        scrollBehavior: const AppScrollBehavior(),
        builder: fixedTextScale,
        routerDelegate: _router,
        routeInformationParser: AppRouteInformationParser(
          fallback: _initialRoute,
        ),
      ),
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };
}
