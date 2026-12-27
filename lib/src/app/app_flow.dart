import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../core/errors/error_report.dart';
import '../core/secure_session_storage.dart';
import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import '../features/friends/data/notice_tap.dart';
import '../features/auth/data/social_auth_service.dart';
import '../features/catalog/data/catalog_search_gateway.dart';
import '../features/catalog/data/discovery_events.dart';
import '../features/catalog/data/catalog_drink.dart';
import '../features/editorial/data/editorial_article_gateway.dart';
import '../features/friends/data/friends_gateway.dart';
import '../features/friends/data/friends_words.dart' show ShareWords;
import '../features/friends/data/share_gateway.dart';
import '../features/friends/presentation/share_card/share_card_sender.dart';
import '../features/editorial/data/editorial_article.dart';
import '../features/explore/presentation/explore_screens.dart';
import '../features/friends/presentation/friends_tab.dart';
import '../features/home/presentation/home_screens.dart';
import '../features/my_taste/data/my_taste_gateway.dart';
import '../features/my_taste/presentation/my_taste_screen.dart';
import '../features/home_tour/presentation/widgets/first_record_sheet.dart';
import '../features/home_tour/presentation/widgets/home_tour.dart';
import '../core/sensory/sensory_question_flow.dart';
import '../core/catalog/drink_type.dart';
import '../features/catalog/data/suggested_drinks.dart';
import '../features/catalog/presentation/widgets/drink_kind_tabs.dart';
import '../features/onboarding/data/questions_ahead.dart';
import '../features/onboarding/data/sensory_questionnaire_data.dart';
import '../features/onboarding/data/onboarding_entry_draft.dart';
import '../features/onboarding/presentation/auth/app_loading_screen.dart';
import '../features/onboarding/presentation/auth/login_screen.dart';
import '../features/onboarding/presentation/auth/member_login_sheet.dart';
import '../features/onboarding/presentation/auth/profile_setup_screen.dart';
import '../features/onboarding/presentation/auth/save_card_login_sheet.dart';
import '../features/onboarding/presentation/onboarding_entry_screens.dart';
import '../features/taste_card/data/visitor_ranking.dart';
import '../features/taste_card/presentation/found_drinks_screen.dart';
import '../features/taste_card/presentation/taste_card_screen.dart';
import '../features/taste_card/presentation/web_found_drinks_screen.dart';
import '../features/taste_card/presentation/widgets/record_delete_dialog.dart';
import '../features/onboarding/presentation/sensory_questionnaire_screen.dart';
import '../features/preferences/presentation/history/history_search_screen.dart';
import '../features/preferences/presentation/history/preference_history_screen.dart';
import '../features/profile/data/account_completion_gateway.dart';
import '../features/profile/data/account_deletion_gateway.dart';
import '../features/glossary/data/saved_terms_provider.dart';
import '../features/glossary/presentation/saved_terms_screen.dart';
import '../features/profile/presentation/saved_drinks_screen.dart';
import '../features/taste_fit/data/fit_judgments.dart';
import '../features/taste_fit/presentation/fit_judgments_screens.dart';
import '../features/taste_fit/presentation/fit_lineup_screen.dart';
import '../features/taste_fit/presentation/widgets/fit_judgments_section.dart';
import '../features/taste_fit/data/saved_drinks_gateway.dart';
import '../features/taste_fit/presentation/widgets/taste_fit_save_button.dart';
import '../features/notifications/data/notification_access.dart';
import '../features/notifications/data/notification_prompt_memory.dart';
import '../features/store_review/data/store_review.dart';
import '../features/profile/data/marketing_consent_gateway.dart';
import '../features/profile/data/profile_preferences_gateway.dart';
import '../features/preferences/data/preference_history_providers.dart';
import '../features/records/data/card_count.dart';
import '../features/profile/data/support_inquiry_gateway.dart';
import '../features/profile/presentation/legal_document_link.dart';
import '../features/profile/presentation/profile_screens.dart';
import '../features/records/data/tasting_note_gateway.dart';
import '../features/records/presentation/widgets/record_memo_editor.dart';
import '../features/records/presentation/widgets/record_price_editor.dart';
import '../features/records/presentation/widgets/tasting_note_editor.dart';
import '../features/recording/presentation/drink_search_screen.dart';
import '../features/recording/presentation/widgets/record_in_progress_dialogs.dart';
import '../features/ad_measurement/data/ad_measurement.dart';
import '../features/taste_card/data/taste_card_answers_gateway.dart';
import '../features/taste_card/data/taste_card_gateway.dart';
import '../features/taste_card/data/taste_card_result.dart';
import '../features/taste_card/data/taste_card_snapshot_view_data.dart';
import '../features/taste_card/data/claim_link.dart';
import '../features/taste_card/presentation/widgets/taste_card_answers_editor.dart';
import '../features/taste_card/presentation/widgets/taste_card_header_actions.dart';
import '../features/taste_card/presentation/widgets/taste_card_note_opener.dart';
import '../features/taste_card/presentation/widgets/visitor_qr_dialog.dart';
import '../features/taste_fit/data/label_text_recognizer.dart';
import '../features/taste_fit/data/label_photo_picker.dart';
import '../features/taste_fit/data/taste_fit_gateway.dart';
import '../features/recording/presentation/widgets/drink_result_photo.dart';
import '../features/friends/presentation/widgets/social_ui.dart';
import '../features/taste_fit/presentation/photo_drinks_flow.dart';
import '../features/taste_fit/presentation/taste_fit_detail_screen.dart';
import '../features/taste_fit/presentation/taste_fit_search_screen.dart';
import '../navigation/app_route.dart';
import '../navigation/app_router.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/app_screen.dart';
import '../widgets/app_dialog.dart';
import '../widgets/edge_swipe_back.dart';
import '../widgets/gyeol_looking.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_top_bar.dart';
import 'app_header_policy.dart';
import 'flows/account_coordinator.dart';
import 'flows/claim_coordinator.dart';
import 'flows/share_coordinator.dart';
import 'flows/social_coordinator.dart';
import 'flows/app_gateways.dart';
import 'flows/flow_host.dart';
import 'flows/notification_prompt_coordinator.dart';
import 'flows/store_review_coordinator.dart';
import 'flows/onboarding_coordinator.dart';
import 'flows/record_coordinator.dart';
import 'flows/record_keeper.dart';
import 'flows/taste_card_coordinator.dart';
import 'state/sensory_session.dart';
import 'state/taste_card_flow_state.dart';
import 'state/visitor_keep.dart';
import '../widgets/app_state_view.dart';
import '../widgets/app_snack_bar.dart';
import '../core/analytics.dart';
import '../core/saved_views.dart';
import '../core/kept_draft.dart';
import '../core/open_link.dart';

part 'app_flow_debug.dart';
part 'app_flow_pages.dart';

/// The Navigator shell. Flow logic lives in the coordinators under `flows/`;
/// this widget hosts them, maps routes to screens and handles back.
class AppFlow extends ConsumerStatefulWidget {
  const AppFlow({
    required this.initialRoute,
    this.isWeb = false,
    this.visitorKeep,
    this.visitorResume,
    this.incomingLinks,
    this.installReferrer,
    this.installClipboard,
    this.noticeTaps,
    this.socialAuthGateway,
    this.profilePreferencesGateway,
    this.savedDrinksGateway,
    this.tastingNoteGateway,
    this.supportInquiryGateway,
    this.marketingConsentGateway,
    this.notificationAccess,
    this.notificationPromptMemory,
    this.storeReview,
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
    this.myTasteGateway,
    this.friendsGateway,
    this.shareGateway,
    this.shareCardSender,
    this.labelPhotoPicker,
    this.savedViews,
    this.analytics = const NoAnalytics(),
    this.sensoryQuestionnaireLoader = noSensoryQuestionnaire,
    super.key,
  });

  final AppRoute initialRoute;

  /// The web shows the first-record onboarding only; its result sends the
  /// visitor to the mobile app.
  final bool isWeb;

  /// A web visitor's answers and card, kept in their browser; `null` in the
  /// app. [visitorResume] is what this page load goes on from.
  final VisitorKeep? visitorKeep;
  final VisitorResume? visitorResume;
  final Stream<Uri>? incomingLinks;
  final Future<String?> Function()? installReferrer;
  final Future<String?> Function()? installClipboard;
  final Stream<NoticeTap>? noticeTaps;
  final SocialAuthGateway? socialAuthGateway;
  final ProfilePreferencesGateway? profilePreferencesGateway;
  final SavedDrinksGateway? savedDrinksGateway;
  final TastingNoteGateway? tastingNoteGateway;
  final SupportInquiryGateway? supportInquiryGateway;
  final MarketingConsentGateway? marketingConsentGateway;
  final NotificationAccess? notificationAccess;
  final NotificationPromptMemory? notificationPromptMemory;
  final StoreReview? storeReview;
  final AdMeasurement? adMeasurement;
  final Future<void> Function()? keepAppleAdsAttribution;
  final AccountCompletionGateway? accountCompletionGateway;
  final AccountDeletionGateway? accountDeletionGateway;
  final EditorialArticleGateway? editorialArticleGateway;
  final CatalogSearchGateway? catalogSearchGateway;
  final DiscoveryEventGateway? discoveryEvents;
  final TasteCardGateway? tasteCardGateway;
  final TasteCardAnswersGateway? tasteCardAnswersGateway;
  final TasteFitGateway? tasteFitGateway;
  final MyTasteGateway? myTasteGateway;
  final FriendsGateway? friendsGateway;
  final ShareGateway? shareGateway;
  final ShareCardSender? shareCardSender;
  final LabelPhotoPicker? labelPhotoPicker;
  final SavedViews? savedViews;
  final Analytics analytics;
  final SensoryQuestionnaireLoader sensoryQuestionnaireLoader;

  AppGateways get gateways => AppGateways(
    sensoryQuestionnaireLoader: sensoryQuestionnaireLoader,
    isWeb: isWeb,
    incomingLinks: incomingLinks,
    installReferrer: installReferrer,
    installClipboard: installClipboard,
    noticeTaps: noticeTaps,
    socialAuth: socialAuthGateway,
    profilePreferences: profilePreferencesGateway,
    savedDrinks: savedDrinksGateway,
    tastingNote: tastingNoteGateway,
    supportInquiry: supportInquiryGateway,
    marketingConsent: marketingConsentGateway,
    notifications: notificationAccess,
    notificationPromptMemory: notificationPromptMemory,
    storeReview: storeReview,
    adMeasurement: adMeasurement,
    keepAppleAdsAttribution: keepAppleAdsAttribution,
    accountCompletion: accountCompletionGateway,
    accountDeletion: accountDeletionGateway,
    editorialArticle: editorialArticleGateway,
    catalogSearch: catalogSearchGateway,
    discoveryEvents: discoveryEvents,
    tasteCard: tasteCardGateway,
    tasteCardAnswers: tasteCardAnswersGateway,
    tasteFit: tasteFitGateway,
    myTaste: myTasteGateway,
    friends: friendsGateway,
    share: shareGateway,
    shareCardSender: shareCardSender,
    labelPhotoPicker: labelPhotoPicker,
    savedViews: savedViews,
    analytics: analytics,
  );

  @override
  ConsumerState<AppFlow> createState() => _AppFlowState();
}

class _AppFlowState extends ConsumerState<AppFlow> implements FlowHost {
  late final AppGateways _gateways = widget.gateways;

  /// How many cards the account has; read again when a card is saved,
  /// claimed or deleted.
  late final CardCountNotifier _cardCounter = ref.read(
    cardCountProvider.notifier,
  );
  late final TasteCardCoordinator _tasteCard = TasteCardCoordinator(
    this,
    _gateways,
    onRecordSaved: _cardSaved,
    onRecordGone: _recordsChanged,
    onSessionEnded: (record) => unawaited(_account.recordSessionEnded(record)),
    isVisitor: () => _visitorInApp,
    onVisitorCard: (card) {
      if (!widget.isWeb) _claim.keepOwn(card);
    },
  );
  final _leavingPages = LeavingPagesObserver();
  late final NotificationPromptCoordinator _notificationPrompt =
      NotificationPromptCoordinator(
        this,
        _gateways,
        pagesSettled: _leavingPages.settled,
      );
  late final StoreReviewCoordinator _storeReview = StoreReviewCoordinator(
    this,
    _gateways,
    pagesSettled: _leavingPages.settled,
  );

  /// The record being answered, kept on the phone.
  late final RecordKeeper _recordKeeper = RecordKeeper(_gateways.savedViews);
  late final OnboardingCoordinator _onboarding = OnboardingCoordinator(
    this,
    _tasteCard,
    _recordKeeper,
    visitor: widget.visitorKeep,
  );
  late final _questionsAhead = QuestionsAhead(
    _gateways.sensoryQuestionnaireLoader,
  );
  late final RecordCoordinator _record = RecordCoordinator(
    this,
    _tasteCard,
    _recordKeeper,
  );
  late final ClaimCoordinator _claim = ClaimCoordinator(
    this,
    _gateways,
    _tasteCard,
    visitor: widget.visitorKeep,
    storage: !widget.isWeb && AppConfig.supabaseUrl.isNotEmpty
        ? PendingCardStorage(
            SecureSessionStorage.forProject(AppConfig.supabaseUrl),
          )
        : null,
    mayOpen: _mayOpenClaimedCard,
    onOtherLink: (link) => _social.receiveLink(link),
    onOtherReferrer: (referrer) => _social.receiveReferrer(referrer),
    onOtherText: (text) => _social.receiveText(text),
  );
  late final SocialCoordinator _social = SocialCoordinator(
    this,
    _gateways,
    overPages: () => _overPages,
    openShare: (recordId) => _share.openShare(recordId),
    openDrink: (drink) => _openTasteFitDetail((
      drink: drink,
      verdict: null,
      noCardsNote: null,
      judged: false,
    )),
    openRecord: (cardId) => unawaited(_tasteCard.open(cardId)),
    openHome: () => _handleBottomTab(AppTab.home),
  );
  late final ShareCoordinator _share = ShareCoordinator(
    this,
    _gateways,
    overPages: () => _overPages,
    openRecord: _openFavoriteRecord,
    openRecords: () => _handleBottomTab(AppTab.preference),
  );
  late final AccountCoordinator _account = AccountCoordinator(
    this,
    _gateways,
    _onboarding,
    _record,
    _tasteCard,
    _claim,
    _cardCounter,
    onSignedOut: _forgetAccount,
    beforeHome: _warmFirstScreens,
    onLanded: _warmOtherTabs,
    onFirstCardKept: _planTour,
  );
  final _AppFlowDebugState _debug = _AppFlowDebugState();

  /// The question screen's SKIP, shown at the header's right end.
  final _sensorySkip = SensorySkipNotifier();

  /// Whether nobody has logged in yet: a visitor's pages stand on the
  /// welcome page, a member's on home.
  bool get _visitorInApp =>
      !widget.isWeb && router.stack.first == AppRoute.onboardingWelcome;

  /// The page of the sign-up shown, shared with its header.
  final _setupStep = ValueNotifier(ProfileSetupStep.name);

  /// Whether the visitor in the app has gone on from what was found to the
  /// card itself.
  bool _firstCardOpen = false;

  /// The bottles that fit the visitor's one record, and the card they are of.
  VisitorRanking? _visitorRanking;
  String? _rankedResultId;

  final _tour = HomeTour();

  /// The first card, which the tour ends on, from the sign-up on.
  TasteCardResult? _tourCard;

  /// The questionnaire whose pages are being counted, and the pages of it
  /// counted so far: each page once per questionnaire, so the counts show
  /// how far members get before they leave.
  SensoryQuestionFlow? _countedFlow;
  final Set<SensoryPage> _countedPages = <SensoryPage>{};
  EditorialArticle? _selectedEditorialArticle;

  /// The bottle the taste-fit search opened; `null` on a direct link.
  TasteFitSelection? _tasteFit;

  /// The router whose route changes are watched, and the route it was on.
  AppRouter? _watchedRouter;
  AppRoute? _lastRoute;

  /// A card that is not the member's first was just saved and is on screen.
  bool _newRepeatCard = false;

  /// A record just saved whose 공개 범위 waits for its card to be on screen.
  String? _visibilityPending;

  void _planTour() {
    _tourCard = _tasteCard.state.result;
    // The card is not on screen: who may see it is asked when it opens again.
    _visibilityPending = null;
  }

  /// Shows a new member around home, once its own questions are answered.
  void _startTour() {
    final card = _tourCard?.viewData;
    if (card == null || !mounted) return;
    if (_route != AppRoute.home || router.canPop) {
      _tourCard = null;
      return;
    }
    final reasons = <TasteCardParagraphViewData>[
      ...card.positive,
      ...card.burden,
      ...card.balanced,
    ];
    _tour.begin((
      note: card.note != null,
      liked: card.positive.isNotEmpty || card.balanced.isNotEmpty,
      burden: card.burden.isNotEmpty,
      // Only a word the text marks is drawn as an explained one.
      term: reasons.any(
        (reason) => reason.terms.any(
          (term) => reason.text.contains('**${term.word}**'),
        ),
      ),
    ), nickname: _account.nickname);
  }

  /// What the tour lights was touched: it does what it always does, but for
  /// 기록하기, which opens the first card.
  void _tourSpotTouched(HomeTourStep step, VoidCallback? tap) {
    switch (step) {
      case HomeTourStep.search || HomeTourStep.result:
        _tour.goOn();
        tap?.call();
      case HomeTourStep.record:
        _tour.goOn();
        if (_tourCard case final card?) {
          unawaited(_tasteCard.open(card.resultId));
        }
      case HomeTourStep.card:
        // The word's balloon opens with its step.
        _tour.goOn();
      case HomeTourStep.verdict || HomeTourStep.note || HomeTourStep.term:
        break;
    }
  }

  /// The button of a step that is only read.
  void _tourNext() {
    final from = _tour.step;
    if (!_tour.goOn()) {
      unawaited(_finishTour());
    } else if (from == HomeTourStep.verdict) {
      router.replaceRoot(AppRoute.home);
    }
  }

  /// The tour went to its end: the first record is celebrated over the 기록
  /// tab, where it now is.
  Future<void> _finishTour() async {
    final card = _tourCard;
    _tourCard = null;
    // The word's balloon goes with its step.
    if (_tour.step == HomeTourStep.term) await router.popOverlay();
    _tour.end();
    if (!mounted || card == null) return;
    router.replaceRoot(AppRoute.preference);
    await WidgetsBinding.instance.endOfFrame;
    await _leavingPages.settled().timeout(
      const Duration(seconds: 3),
      onTimeout: () {},
    );
    if (!mounted || _route != AppRoute.preference || router.canPop) return;
    final over = _overPages;
    if (!over.mounted) return;
    await showFirstRecordSheet(
      over,
      kind:
          DrinkType.fromKey(card.viewData.product.categoryKey) ??
          DrinkType.wine,
      nickname: _account.nickname,
    );
  }

  void _cardSaved() {
    _recordsChanged();
    _gateways.analytics.event(recordSavedEvent);
    _gateways.adMeasurement?.recordSaved();
    if (_tasteCard.viewContext == TasteCardViewContext.repeatRecord) {
      _newRepeatCard = true;
    }
    // A record kept in the app asks who may see it, once its card shows.
    final recordId = _tasteCard.state.result?.recordId;
    if (!widget.isWeb && recordId != null) {
      _visibilityPending = recordId;
      _askPendingVisibility();
    }
  }

  /// Opens the pending 공개 범위 over the saved card: a sheet opened before
  /// the card's page arrives would be covered by it.
  void _askPendingVisibility() {
    final pending = _visibilityPending;
    if (pending == null || router.currentRoute != AppRoute.onboardingResult) {
      return;
    }
    _visibilityPending = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          router.currentRoute != AppRoute.onboardingResult ||
          _tasteCard.state.result?.recordId != pending) {
        return;
      }
      unawaited(_social.askVisibility(pending));
    });
  }

  /// Asks about notifications when the member has just left a bottle's fit
  /// or a newly saved card, and for a store review after a fit.
  void _routeChanged() {
    final previous = _lastRoute;
    final current = router.currentRoute;
    _lastRoute = current;
    _askPendingVisibility();
    if (_tour.step case final step? when step.route != current) _tour.end();
    if (previous == AppRoute.profileSetup && current != previous) {
      _setupStep.value = ProfileSetupStep.name;
    }
    if (current != AppRoute.onboardingResult && current != AppRoute.appLogin) {
      _firstCardOpen = false;
    }
    final ask = isNotificationPromptMoment(
      previous: previous,
      current: current,
      newRepeatCard: _newRepeatCard,
    );
    if (previous == AppRoute.onboardingResult && previous != current) {
      _newRepeatCard = false;
    }
    // Back out of a record's drink search to home gives the record up.
    if ((previous == AppRoute.recordSearch ||
            previous == AppRoute.onboardingSearch) &&
        current == AppRoute.home &&
        !router.stack.contains(previous)) {
      _recordKeeper.forget();
    }
    if (current == AppRoute.home) unawaited(_offerKeptRecord());
    // Leaving 최근 스캔한 술 ends the picking.
    if (current != AppRoute.fitJudgments) _judgmentsEditing.stop();
    _onboarding.keepVisitorProgress(current);
    final fit = _tasteFit;
    if (previous == AppRoute.tasteFitDetail &&
        !router.stack.contains(previous) &&
        fit != null &&
        fit.verdict != null &&
        fit.noCardsNote == null) {
      unawaited(_fitLeft(askNotifications: ask));
    } else if (ask) {
      unawaited(_notificationPrompt.offer());
    }
  }

  /// Back from a fit that showed its verdict: one question at most, the
  /// notifications first.
  Future<void> _fitLeft({required bool askNotifications}) async {
    final asked = askNotifications && await _notificationPrompt.offer();
    await _storeReview.fitLeft(mayAsk: !asked);
  }

  /// A card was saved, claimed or deleted: what is drawn from the reader's
  /// cards loads again, and the old stays on screen until it arrives.
  void _recordsChanged() {
    // Read when the pages rebuild on the way back to them.
    _recordsRevision++;
    ref.invalidate(historyLatestProvider);
    ref.invalidate(historyMonthProvider);
    ref.invalidate(historyAllProvider);
    _cardCounter.refresh();
  }

  /// Home or the 기록 tab was pulled down: what [_recordsChanged] reloads
  /// is asked again, for a card saved on the web or another device, and
  /// 최근 스캔한 술 too. Ends when the newest record's date, which home
  /// reads, has arrived; a failure shows where it always does.
  Future<void> _reloadRecords() async {
    _recordsChanged();
    _fitJudgments?.reread();
    if (ref.read(preferenceHistoryGatewayProvider) == null) return;
    try {
      await ref.read(historyLatestProvider.future);
    } catch (_) {
      // Home stays as it is.
    }
  }

  /// A 내 노트함 row was tapped: the 기록 tab's own card of that record. The
  /// 기록 tab lists cards, a 내 노트함 row names a record; the one drink made at
  /// that very moment is the same.
  /// A 내 노트함 row opens its record through the card the server names.
  Future<void> _openFavoriteRecord(FavoriteDrink favorite) async {
    final cardId = favorite.cardId;
    if (cardId == null) {
      showFeedback(ShareWords.favoriteFailed);
      return;
    }
    try {
      await _tasteCard.open(cardId);
    } catch (_) {
      if (mounted) showFeedback(ShareWords.favoriteFailed);
    }
  }

  /// Whether an account has landed on home and not signed out since.
  bool _accountLanded = false;

  /// Brought back to the screen: what the account keeps on the server is
  /// read again, for a card, a term or a scan saved meanwhile on another
  /// phone or the web. What is on screen stays until it arrives.
  late final AppLifecycleListener _lifecycle;

  void _rereadAccount() {
    _claim.retryClick();
    if (!_accountLanded) return;
    ref.invalidate(historyLatestProvider);
    ref.invalidate(historyMonthProvider);
    ref.invalidate(historyAllProvider);
    ref.invalidate(savedTermsProvider);
    _cardCounter.refresh();
    _fitJudgments?.reread();
  }

  /// Home has just opened for a signed-in account. What the 기록 and 피드
  /// tabs show first is asked for now, behind home, so each tab is there the
  /// moment it is first opened: the month of the newest record, and the
  /// published posts. A failure here is left for the tab to show and retry.
  void _warmOtherTabs() {
    _accountLanded = true;
    // An invitation that came before the account was in opens now.
    unawaited(_social.openWaiting());
    _keptRecordOffered = false;
    unawaited(_homeQuestions());
    if (!_gateways.isWeb) {
      unawaited(_gateways.notifications?.resume());
      unawaited(_gateways.keepAppleAdsAttribution?.call());
    }
    // Whatever was read of 나의 용어 사전 before this account landed (as a
    // visitor, or while the last one signed out) is not this account's.
    ref.invalidate(savedTermsProvider, asReload: true);
    if (ref.read(preferenceHistoryGatewayProvider) != null) {
      ref.read(historyLatestProvider.future).then((newest) {
        final month = newest ?? DateTime.now();
        return ref.read(
          historyMonthProvider(DateTime(month.year, month.month)).future,
        );
      }).ignore();
    }
    _gateways.editorialArticle?.fetchPublishedArticles().ignore();
  }

  /// How long home waits behind the loading screen for its own sections.
  static const _homeWarmFor = Duration(milliseconds: 1500);

  /// The account is in and the loading screen still shows: what the first
  /// screens draw is asked for now, so nothing on them pops in a beat late.
  /// Home waits for its own sections (고르기 어려울 땐 인기 술부터 and 최근 스캔한
  /// 술) with their photos, at most [_homeWarmFor]; what the copy kept on
  /// the phone already holds is drawn from it. The rest (내 정보's photo,
  /// the 피드 tab, the bell's count, the fit search's 자주 찾는 술) goes on
  /// behind home. A failure here is left for each screen to show and retry.
  Future<void> _warmFirstScreens() async {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    Future<void> photos(Iterable<ImageProvider> images) =>
        Future.wait(<Future<void>>[
          for (final image in images)
            precacheImage(image, context, onError: (_, _) {}),
        ]);

    unawaited(_warmMyPhoto(pixelRatio, photos));
    final friends = _gateways.friends;
    if (friends != null) {
      friends.friends().ignore();
      friends.feed().ignore();
    }
    unawaited(_social.refreshUnread());

    final home = <Future<void>>[];
    final fit = _gateways.tasteFit;
    if (fit != null) {
      fit.suggested().ignore();
      home.add(() async {
        final kept = switch (fit) {
          final RemembersLineups remembers => await remembers.keptLineups(),
          _ => null,
        };
        final fresh = fit.lineups();
        if (kept == null) {
          await fresh;
        } else {
          fresh.ignore();
        }
      }());
    }
    if (_fitJudgments case final log?) {
      home.add(() async {
        final latest = await log.readLatest(FitJudgmentsSection.shown);
        await photos(<ImageProvider>[
          for (final judgment in latest)
            if (judgment.drinks.firstOrNull?.photoUrl case final url?)
              DrinkResultPhoto.imageFor(url, pixelRatio: pixelRatio),
        ]);
      }());
    }
    await Future.wait(<Future<void>>[
      for (final part in home) part.catchError((Object _) {}),
    ]).timeout(_homeWarmFor, onTimeout: () => const <void>[]);
  }

  /// 내 정보's photo: as the phone kept it at once, then as the server says,
  /// decoded at the size the row draws it.
  Future<void> _warmMyPhoto(
    double pixelRatio,
    Future<void> Function(Iterable<ImageProvider>) photos,
  ) async {
    if (_gateways.friends case final RemembersFriends remembers) {
      final kept = await remembers.keptMyPhoto();
      if (mounted && kept != null && _myPhotoUrl == null) {
        refresh(() => _myPhotoUrl = kept);
      }
    }
    await _loadMyPhoto();
    if (_myPhotoUrl case final url? when mounted) {
      await photos(<ImageProvider>[
        SocialAvatar.imageFor(
          url,
          size: AppSizes.profileRowAvatar,
          pixelRatio: pixelRatio,
        ),
      ]);
    }
  }

  /// Whether home has asked about the record kept on the phone since the
  /// account landed: once a launch, and once more after a web card opened
  /// over a record being answered.
  bool _keptRecordOffered = true;

  /// Home's questions once the account has landed, one at most: the record
  /// kept on the phone, else an iPhone's tracking question.
  /// Both wait for the account's own questions.
  Future<void> _homeQuestions() async {
    if (await _offerKeptRecord()) return;
    try {
      await _account.landingQuestions;
    } catch (_) {
      // Told where it happened; home's question still waits its turn.
    }
    await _askAdMeasurement();
    _startTour();
  }

  /// Once a phone, on an iPhone's home: the system's tracking question,
  /// asked only on a phone a member signed up on. Meta runs either way;
  /// the answer decides whether the phone's advertising ID goes with it.
  Future<void> _askAdMeasurement() async {
    final measurement = _gateways.adMeasurement;
    if (measurement == null || _gateways.isWeb || !measurement.asksSystem) {
      return;
    }
    try {
      if (await measurement.consent() != AdConsent.unasked) return;
      if (!await measurement.asksOnHome()) return;
      if (!mounted || _route != AppRoute.home || router.canPop) return;
      await measurement.askSystem();
    } catch (error, stack) {
      reportError(error, stack, where: 'ad measurement');
    }
  }

  /// On home, a record the phone kept for the account (the app was closed
  /// while it was answered) is offered to go on with: 이어서 하기 opens it
  /// where it was left, 지우기 gives it up. Closed with neither, it waits
  /// for the next launch. True when the question was put.
  Future<bool> _offerKeptRecord() async {
    if (_keptRecordOffered || !_accountLanded || _gateways.isWeb) {
      return false;
    }
    final kept = await _recordKeeper.read();
    // One frame for the navigator to take home in, then the wait for the
    // page left: a popup over a page on its way out would go with it.
    await WidgetsBinding.instance.endOfFrame;
    await _leavingPages.settled().timeout(
      const Duration(seconds: 3),
      onTimeout: () {},
    );
    if (!mounted ||
        _keptRecordOffered ||
        _route != AppRoute.home ||
        router.canPop) {
      return false;
    }
    _keptRecordOffered = true;
    if (kept == null) return false;
    final over = _overPages;
    if (!over.mounted) return false;
    final goOn = await askToContinueKeptRecord(over);
    if (!mounted || goOn == null) return true;
    if (!goOn) {
      _recordKeeper.forget();
      return true;
    }
    // Home may have been left while the question was up.
    if (_route != AppRoute.home || router.canPop) return true;
    unawaited(kept.first ? _onboarding.resume(kept) : _record.resume(kept));
    return true;
  }

  /// A web card's link arrived. Over a record being answered, or a note
  /// whose changes are not kept yet, it asks first: 계속 작성 leaves the
  /// link (it can be opened again), 카드 보기 opens the card, and what was
  /// being written waits on the phone. A record's pages give way to the
  /// card over home, which offers the record again when it is back.
  Future<bool> _mayOpenClaimedCard() async {
    final stack = router.stack;
    final recording =
        stack.contains(AppRoute.recordQuestions) ||
        stack.contains(AppRoute.onboardingQuestions);
    final noting = _noteOpener?.dirty ?? false;
    if (!recording && !noting) return true;
    final over = _overPages;
    final see = await askToSeeCardOverRecord(over);
    if (!mounted || see != true) return false;
    if (recording) {
      _keptRecordOffered = false;
      router.replaceStack(const <AppRoute>[AppRoute.home]);
    }
    return true;
  }

  /// The account signed out: nothing of it may show to the next one.
  void _forgetAccount() {
    _visibilityPending = null;
    _tourCard = null;
    _tour.forget();
    _accountLanded = false;
    _myPhotoUrl = null;
    _fitJudgments?.latest = null;
    if (_gateways.tasteFit case final RemembersLineups remembers) {
      remembers.forget();
    }
    if (_gateways.friends case final RemembersFriends remembers) {
      remembers.forget();
    }
    _social.resetAfterSignOut();
    unawaited(_gateways.savedViews?.clear());
    _cardCounter.clear();
    ref.invalidate(historyLatestProvider, asReload: true);
    ref.invalidate(historyMonthProvider, asReload: true);
    ref.invalidate(savedTermsProvider, asReload: true);
  }

  /// How many cards the account has, or `null` when the count cannot be
  /// read now.
  Future<int?> _cardCount() async {
    final known = ref.read(cardCountProvider);
    if (known != null) return known;
    try {
      return await _cardCounter.load();
    } catch (_) {
      return null;
    }
  }

  /// Whether the account has no card yet. An unknown count reads as "has
  /// cards", so a failed load never blocks the ordinary record.
  Future<bool> _isFirstRecord() async => await _cardCount() == 0;

  /// 기록하기: a member without a card walks the first-record onboarding,
  /// over the page where it was pressed, from its drink search: the intro is
  /// for a visitor who has not decided to record yet. Every record after it
  /// is the ordinary one.
  Future<void> _startRecord() async {
    // A second tap while the count is asked for starts nothing more.
    if (_startingRecord) return;
    final from = _route;
    final asking = ref.read(cardCountProvider) == null;
    // The chip turns while the server is asked how many cards there are.
    if (asking) setState(() => _startingRecord = true);
    final first = await _isFirstRecord();
    if (!mounted) return;
    if (asking) {
      setState(() => _startingRecord = false);
      // Left the page meanwhile: the record does not open over where they
      // went.
      if (_route != from) return;
    }
    if (first) {
      _onboarding.startFlow();
    } else {
      _record.startFlow();
    }
  }

  /// 기록하기 was pressed and the account's card count is being asked for.
  bool _startingRecord = false;

  /// Bumped when a bottle is saved or taken out on its fit page, so 저장한
  /// 술, which stays mounted under it, reloads.
  int _savedDrinksRevision = 0;

  /// The member's own photo as 내 정보 and the profile page show it.
  String? _myPhotoUrl;

  /// 최근 스캔한 술, kept on the account through the saved drinks gateway;
  /// `null` when it keeps none (previews and tests without one).
  late final FitJudgmentLog? _fitJudgments = switch (_gateways.savedDrinks) {
    final FitJudgments judgments => FitJudgmentLog(judgments),
    _ => null,
  };

  /// Whether 최근 스캔한 술 is picking rows to delete; its header chip and
  /// list share it.
  final FitJudgmentsEditing _judgmentsEditing = FitJudgmentsEditing();

  /// Bumped when the reader's cards change, so the fit search and a
  /// bottle's fit page, which stay mounted under the record made from them,
  /// ask for their verdicts again.
  int _recordsRevision = 0;

  /// What the owner writes on the saved record whose card is on screen:
  /// its price, its 총평, the entries of its tasting note and its answers
  /// as corrected there, and the ⋮ menu's way to the tasting note. The
  /// card, its tasting note and its ⋮ menu share them; each is made when
  /// first asked for, and anew for another record.
  String? _editedRecordId;
  RecordPriceEditor? _recordPrice;
  RecordMemoEditor? _recordMemo;
  TastingNoteEditor? _noteEntries;
  TasteCardAnswersEditor? _answers;
  TasteCardNoteOpener? _noteOpener;

  /// The note's changes not yet kept by 완료, kept on the phone.
  KeptDraft? _keptNote;

  /// Lets go of the editors of a record other than [recordId].
  void _editRecord(String recordId) {
    if (_editedRecordId == recordId) return;
    final old = <ChangeNotifier?>[
      _recordPrice,
      _recordMemo,
      _noteEntries,
      _answers,
      _noteOpener,
    ];
    // The old card's widgets let go of them in this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final editor in old) {
        editor?.dispose();
      }
    });
    _editedRecordId = recordId;
    _recordPrice = null;
    _recordMemo = null;
    _noteEntries = null;
    _answers = null;
    _noteOpener = null;
    _keptNote = null;
  }

  KeptDraft _keptNoteFor(String recordId) {
    _editRecord(recordId);
    return _keptNote ??= KeptDraft(
      _gateways.savedViews,
      'note_draft-${recordId.toLowerCase()}',
      keepNewest: 20,
    );
  }

  /// What was being written in 문의하기, kept on the phone.
  late final KeptDraft _keptInquiry = KeptDraft(
    _gateways.savedViews,
    'inquiry_draft',
  );

  bool _noteEditing = false;

  void _noteModeChanged() {
    final editing = _noteOpener?.editing ?? false;
    if (editing != _noteEditing && mounted) {
      setState(() => _noteEditing = editing);
    }
  }

  TasteCardNoteOpener _noteOpenerFor(String recordId) {
    _editRecord(recordId);
    // The header follows edit mode: an arrow back and 완료 while it lasts.
    return _noteOpener ??= TasteCardNoteOpener()..addListener(_noteModeChanged);
  }

  RecordPriceEditor? _recordPriceFor(String recordId) {
    final note = _noteEntriesFor(recordId);
    if (note == null) return null;
    return _recordPrice ??= RecordPriceEditor(note: note);
  }

  RecordMemoEditor? _recordMemoFor(String recordId) {
    final note = _noteEntriesFor(recordId);
    if (note == null) return null;
    return _recordMemo ??= RecordMemoEditor(note: note);
  }

  TastingNoteEditor? _noteEntriesFor(String recordId) {
    final gateway = _gateways.tastingNote;
    if (gateway == null) return null;
    _editRecord(recordId);
    return _noteEntries ??= TastingNoteEditor(
      recordId: recordId,
      gateway: gateway,
      // The 기록 tab's record card shows the price, the 총평 and the occasion.
      onListedSaved: () => ref.invalidate(historyMonthProvider),
    );
  }

  /// The answers behind [card], the saved record [recordId]'s card; null
  /// for a card that does not say which drink it is of.
  TasteCardAnswersEditor? _answersFor(String recordId, TasteCardResult card) {
    final gateway = _gateways.tasteCardAnswers;
    final catalogItemId = card.catalogItemId;
    if (gateway == null || catalogItemId == null) return null;
    _editRecord(recordId);
    return _answers ??= TasteCardAnswersEditor(
      resultId: card.resultId,
      gateway: gateway,
      // The loader reads the drink by its id; its 주종 picks the words.
      loadQuestions: () => _gateways.sensoryQuestionnaireLoader(
        DrinkSelection.catalogMatch(
          CatalogDrink(
            id: catalogItemId,
            displayName: card.viewData.product.drinkNameSnapshot,
            category: DrinkCategory.other,
            categoryKey: card.viewData.product.categoryKey,
          ),
        ),
      ),
      onRewritten: (rewritten) {
        if (!mounted) return;
        // The account's letters and guides are read from its cards, and
        // the 기록 tab shows this one.
        _recordsChanged();
        _tasteCard.showRewritten(rewritten);
      },
    );
  }

  @override
  AppRouter get router => AppRouterScope.of(context);

  AppRoute get _route => router.currentRoute;

  @override
  void refresh(VoidCallback update) => setState(update);

  @override
  void showFeedback(String message, {bool success = false}) {
    showAppSnackBar(context, message, success: success);
  }

  /// Asks before deleting the saved card on screen; the popup stays up with
  /// a spinner while the card is deleted, then the flow leaves the card.
  Future<void> _confirmRecordDelete() async {
    final navigatorContext = router.navigatorKey.currentContext;
    if (navigatorContext == null) return;
    // Set by the first 삭제; a popup closed meanwhile leaves the delete
    // running, and its outcome is still waited for below.
    Future<bool>? deletion;
    Object? failure;
    await showAppDialog<void>(
      context: navigatorContext,
      builder: (_) => RecordDeleteDialog(
        onDelete: () async {
          await (deletion ??= _deleteShownCard(
            onFailure: (error) => failure = error,
          ));
        },
      ),
    );
    final deleted = await deletion;
    if (deleted == null || !mounted) return;
    if (!deleted) {
      showFeedback(failureLine(failure, '기록을 삭제하지 못했어요. 다시 시도해 주세요.'));
      return;
    }
    _recordsChanged();
    // Answers corrected on the deleted record have no card to be sent for,
    // and its note's changes no note to go to.
    _answers?.discard();
    _keptNote?.forget();
    // A card just made and deleted at once is no moment to offer alerts.
    _newRepeatCard = false;
    if (!router.pop()) router.replaceRoot(AppRoute.home);
    // Only now that the result route has gone: forgotten earlier, the card
    // would turn into the failure screen while the popup closes.
    setState(() => _tasteCard.startNew(TasteCardViewContext.repeatRecord));
    showFeedback('기록을 삭제했어요.', success: true);
  }

  /// Whether the card on screen was deleted; [onFailure] hears what it
  /// failed with.
  Future<bool> _deleteShownCard({
    required void Function(Object error) onFailure,
  }) async {
    try {
      await _tasteCard.deleteShownCard();
      return true;
    } catch (error) {
      onFailure(error);
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    _seedRequiredDrinkForDebug(widget.initialRoute);
    switch (widget.visitorResume) {
      case ResumeAnswers(:final kept):
        _onboarding.resumeAnswers(kept);
      case ResumeCard(:final card):
        _tasteCard.showVisitorCard(card);
      case null:
        break;
    }
    _account.listenToSession();
    _lifecycle = AppLifecycleListener(onResume: _rereadAccount);
    if (widget.initialRoute == AppRoute.appLoading) _account.startAppEntry();
    _claim.start();
    _social.start();
    if (!_gateways.isWeb) unawaited(_gateways.adMeasurement?.launch());
    if (_gateways.isWeb && widget.visitorResume == null) {
      unawaited(_readySearchForVisitor());
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _fitJudgments?.changes.dispose();
    _judgmentsEditing.dispose();
    _watchedRouter?.removeListener(_routeChanged);
    _sensorySkip.dispose();
    _setupStep.dispose();
    _visitorRanking?.dispose();
    _tour.dispose();
    _recordPrice?.dispose();
    _recordMemo?.dispose();
    _noteEntries?.dispose();
    _answers?.dispose();
    _noteOpener?.dispose();
    _account.dispose();
    _claim.dispose();
    _social.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_watchedRouter != router) {
      _watchedRouter?.removeListener(_routeChanged);
      _watchedRouter = router
        ..addListener(_routeChanged)
        ..browserStepBack = _browserStepBack;
      _lastRoute = router.currentRoute;
    }
    _requestNativeDebugScreenOnce();
  }

  /// The sensory session and routes of the flow that owns [route].
  _SensoryContext? _sensoryContextFor(AppRoute route) => switch (route) {
    AppRoute.onboardingQuestions => _SensoryContext.onboarding(_onboarding),
    AppRoute.recordQuestions => _SensoryContext.record(_record),
    _ => null,
  };

  bool _canGoBackInSensoryFlow(_SensoryContext context) {
    final flow = context.session.flow;
    return flow != null && flow.current != SensoryPage.revisit;
  }

  bool _sensoryHandlesSystemBack() {
    final context = _sensoryContextFor(_route);
    return context != null && _canGoBackInSensoryFlow(context);
  }

  /// The browser's back on a question page goes back one question, as the
  /// page's own back does: the questions share one address.
  bool _browserStepBack() {
    if (!_sensoryHandlesSystemBack()) return false;
    back();
    return true;
  }

  /// The pages within one route that go back to each other first: the
  /// sign-up's questions to the one before, a visitor's card to what was found. What was
  /// found is where that visitor's way back ends.
  bool _stepBackWithin() {
    if (_route == AppRoute.profileSetup &&
        _setupStep.value != ProfileSetupStep.name) {
      if (!_account.profileSetupSaving) {
        _setupStep.value = ProfileSetupStep.values[_setupStep.value.index - 1];
      }
      return true;
    }
    if (_route == AppRoute.onboardingResult && _shownVisitorCard() != null) {
      if (_firstCardOpen) setState(() => _firstCardOpen = false);
      return !widget.isWeb;
    }
    return false;
  }

  @override
  void back() {
    final sensory = _sensoryContextFor(_route);
    if (sensory != null && _canGoBackInSensoryFlow(sensory)) {
      setState(() => sensory.session.flow!.back());
      sensory.keep();
      return;
    }
    if (_stepBackWithin()) return;
    router.pop();
  }

  @override
  Widget build(BuildContext context) {
    final navigation = router;
    return BackButtonListener(
      onBackButtonPressed: () async {
        // A sheet, a popup or a balloon over the questions closes before a
        // question goes back.
        if (await router.popOverlay()) {
          // The tour's last step is the balloon that just closed.
          if (_tour.step == HomeTourStep.term) _tour.end();
          return true;
        }
        // A card being made cannot be left: its request is already sent.
        if (_route == AppRoute.onboardingResult && _tasteCard.isMakingCard) {
          return true;
        }
        if (_tour.step != null) {
          _tour.end();
          return true;
        }
        if (_stepBackWithin()) return true;
        if (!_sensoryHandlesSystemBack()) return false;
        back();
        return true;
      },
      child: HomeTourScope(
        tour: _tour,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _navigator(navigation),
            ListenableBuilder(
              listenable: _tour,
              builder: (context, _) => HomeTourLayer(
                tour: _tour,
                onSpot: _tourSpotTouched,
                onNext: _tourNext,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navigator(AppRouter navigation) {
    return Navigator(
      key: navigation.navigatorKey,
      observers: <NavigatorObserver>[_leavingPages],
      pages: <Page<void>>[
        for (final (depth, route) in navigation.stack.indexed)
          // The four tabs share the bottom page, so switching between
          // them is no page change: see [_TabPages].
          if (depth == 0 && _activeTabOf(route) != null)
            MaterialPage<void>(
              key: _TabPages.pageKey,
              name: route.path,
              child: _TabPages(
                active: route,
                buildPage: (tab) => _buildRoutePage(context, tab),
              ),
            )
          else
            MaterialPage<void>(
              key: ValueKey<AppRoute>(route),
              name: route.path,
              child: _buildRoutePage(context, route),
            ),
      ],
      onDidRemovePage: (page) {
        final key = page.key;
        if (key is ValueKey<AppRoute>) {
          navigation.didRemovePage(key.value);
        }
      },
    );
  }
}

/// Everything the sensory questionnaire pages need from the owning flow.
class _SensoryContext {
  _SensoryContext.onboarding(OnboardingCoordinator onboarding)
    : session = onboarding.state.sensory,
      resolveSelection = (() => onboarding.selectedDrink),
      questionsRoute = AppRoute.onboardingQuestions,
      submit = onboarding.submitTasteCard,
      keep = onboarding.keepAnswers;

  _SensoryContext.record(RecordCoordinator record)
    : session = record.state.sensory,
      resolveSelection = (() => record.state.drinkSelection!),
      questionsRoute = AppRoute.recordQuestions,
      submit = record.submitTasteCard,
      keep = record.keep;

  final SensorySession session;
  final DrinkSelection Function() resolveSelection;
  final AppRoute questionsRoute;

  /// The completed questionnaire submits the record straight away; the
  /// result route it opens shows the card.
  final Future<void> Function() submit;

  /// Keeps the answers as they now stand: on the phone for a member, in
  /// the browser for a web visitor.
  final void Function() keep;
}

/// The tab pages, under one page of the Navigator. A tab that was opened
/// stays built behind the one on screen, so coming back finds it as it was
/// left: where it was scrolled to, which month or filter was chosen. All of
/// them go when the page does, as on sign-out.
class _TabPages extends StatefulWidget {
  const _TabPages({required this.active, required this.buildPage});

  static const pageKey = ValueKey<String>('tabs');

  final AppRoute active;
  final Widget Function(AppRoute tab) buildPage;

  @override
  State<_TabPages> createState() => _TabPagesState();
}

class _TabPagesState extends State<_TabPages> {
  /// In the order they were first opened, so each keeps its place.
  late final _opened = <AppRoute>[widget.active];

  /// Each tab's own scroll controller. The tabs share one page, and with
  /// it they would share the page's: a tap on the iPhone's status bar
  /// would then scroll the tabs behind to their tops as well.
  final _scrollControllers = <AppRoute, ScrollController>{};

  @override
  void didUpdateWidget(covariant _TabPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_opened.contains(widget.active)) _opened.add(widget.active);
  }

  @override
  void dispose() {
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IndexedStack(
    index: _opened.indexOf(widget.active),
    sizing: StackFit.expand,
    children: <Widget>[
      for (final tab in _opened)
        // A tab behind the others is neither animated nor focused, and
        // its notice is no second hero when a page opens over the tabs.
        TickerMode(
          key: ValueKey<AppRoute>(tab),
          enabled: tab == widget.active,
          child: HeroMode(
            enabled: tab == widget.active,
            child: ExcludeFocus(
              excluding: tab != widget.active,
              child: PrimaryScrollController(
                controller: _scrollControllers[tab] ??= ScrollController(),
                child: widget.buildPage(tab),
              ),
            ),
          ),
        ),
    ],
  );
}
