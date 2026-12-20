import 'dart:async';

import '../../features/friends/data/notice_tap.dart';
import '../../features/auth/data/social_auth_service.dart';
import '../../features/catalog/data/catalog_search_gateway.dart';
import '../../features/catalog/data/discovery_events.dart';
import '../../features/editorial/data/editorial_article_gateway.dart';
import '../../features/friends/data/friends_gateway.dart';
import '../../features/friends/data/share_gateway.dart';
import '../../features/friends/presentation/share_card/share_card_sender.dart';
import '../../features/onboarding/data/sensory_questionnaire_data.dart';
import '../../features/profile/data/account_completion_gateway.dart';
import '../../features/profile/data/account_deletion_gateway.dart';
import '../../features/taste_fit/data/saved_drinks_gateway.dart';
import '../../features/notifications/data/notification_access.dart';
import '../../features/notifications/data/notification_prompt_memory.dart';
import '../../features/store_review/data/store_review.dart';
import '../../features/taste_fit/data/first_verdict_note_memory.dart';
import '../../features/profile/data/marketing_consent_gateway.dart';
import '../../features/profile/data/profile_preferences_gateway.dart';
import '../../features/profile/data/support_inquiry_gateway.dart';
import '../../features/records/data/tasting_note_gateway.dart';
import '../../features/taste_card/data/taste_card_answers_gateway.dart';
import '../../features/taste_card/data/taste_card_gateway.dart';
import '../../features/taste_fit/data/label_photo_picker.dart';
import '../../features/taste_fit/data/taste_fit_gateway.dart';
import '../../features/ad_measurement/data/ad_measurement.dart';
import '../../core/analytics.dart';
import '../../core/saved_views.dart';

/// Every injectable backend boundary the app flow depends on.
///
/// A `null` gateway means the matching feature runs on local placeholders,
/// which tests and design review rely on.
class AppGateways {
  const AppGateways({
    required this.sensoryQuestionnaireLoader,
    this.isWeb = false,
    this.incomingLinks,
    this.installReferrer,
    this.installClipboard,
    this.noticeTaps,
    this.socialAuth,
    this.profilePreferences,
    this.savedDrinks,
    this.tastingNote,
    this.supportInquiry,
    this.marketingConsent,
    this.notifications,
    this.notificationPromptMemory,
    this.storeReview,
    this.firstVerdictNote,
    this.adMeasurement,
    this.keepAppleAdsAttribution,
    this.accountCompletion,
    this.accountDeletion,
    this.editorialArticle,
    this.catalogSearch,
    this.discoveryEvents,
    this.tasteCard,
    this.tasteCardAnswers,
    this.tasteFit,
    this.friends,
    this.share,
    this.shareCardSender,
    this.labelPhotoPicker,
    this.savedViews,
    this.analytics = const NoAnalytics(),
  });

  final SensoryQuestionnaireLoader sensoryQuestionnaireLoader;

  /// The web starts with onboarding; the app starts with loading and login.
  final bool isWeb;

  /// Links opened in the app, such as a web card's claim link.
  final Stream<Uri>? incomingLinks;

  /// The Play install referrer of a fresh Android install, read once.
  final Future<String?> Function()? installReferrer;

  /// The clipboard's text on the first run of a fresh iPhone install, read
  /// once; it may hold the link the member came from.
  final Future<String?> Function()? installClipboard;

  /// What the notifications the member taps carry to open (their `open`).
  final Stream<NoticeTap>? noticeTaps;
  final SocialAuthGateway? socialAuth;
  final ProfilePreferencesGateway? profilePreferences;
  final SavedDrinksGateway? savedDrinks;
  final TastingNoteGateway? tastingNote;
  final SupportInquiryGateway? supportInquiry;
  final MarketingConsentGateway? marketingConsent;

  /// `null` until a phone is connected: nobody is asked to turn
  /// notifications on and the settings show no row for them.
  final NotificationAccess? notifications;
  final NotificationPromptMemory? notificationPromptMemory;

  /// `null` never asks for a store review.
  final StoreReview? storeReview;

  /// `null` never shows the note over a member's first verdict.
  final FirstVerdictNoteMemory? firstVerdictNote;

  /// Meta's ad measurement; `null` (the web, or a build without a Meta app
  /// id) measures nothing and asks nothing.
  final AdMeasurement? adMeasurement;

  /// Apple Ads: hands this iPhone install's token to the server once the
  /// account is in, until the server keeps Apple's answer; `null` (the web,
  /// Android, an uncounted build) sends nothing.
  final Future<void> Function()? keepAppleAdsAttribution;
  final AccountCompletionGateway? accountCompletion;
  final AccountDeletionGateway? accountDeletion;
  final EditorialArticleGateway? editorialArticle;
  final CatalogSearchGateway? catalogSearch;
  final DiscoveryEventGateway? discoveryEvents;
  final TasteCardGateway? tasteCard;

  /// `null` leaves a saved record's answers as they were given.
  final TasteCardAnswersGateway? tasteCardAnswers;
  final TasteFitGateway? tasteFit;

  /// 친구; `null` leaves the feed tab its articles only.
  final FriendsGateway? friends;

  /// The share card and 내 노트함; `null` leaves them out.
  final ShareGateway? share;

  /// Sends a share card out of the app; `null` leaves sharing out.
  final ShareCardSender? shareCardSender;

  /// `null` uses the device camera and gallery.
  final LabelPhotoPicker? labelPhotoPicker;

  /// What the phone keeps of the signed-in account's screens between
  /// launches; `null` keeps nothing.
  final SavedViews? savedViews;

  /// Counts the steps visitors reach; counts nothing unless one is given.
  final Analytics analytics;
}
