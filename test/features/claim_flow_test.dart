import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_detail_screen.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/fit_lineup_screen.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/taste_card/presentation/found_drinks_screen.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/claim_link.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/core/errors/connection_failure.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import 'package:soolgyul/src/features/friends/data/invite_link.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/data/notice_tap.dart';
import 'package:soolgyul/src/widgets/app_bottom_nav.dart';

import '../support/app_test_harness.dart';
import '../support/handoff_analytics.dart';
import '../support/fake_share.dart';
import '../support/fake_social.dart';
import '../support/design_taste_card.dart';
import '../support/fake_search.dart';

// A card made on the web follows the visitor into the app: its ticket
// arrives as a link or as the Play install referrer and is claimed for the
// account, before or after the sign-in.

const _ticket = TasteCardPendingConversion(
  anonymousSessionId: 'anonymous-session-web',
  resultId: '20000000-0000-4000-8000-000000000001',
  snapshotRef: 'snapshot-web',
  conversionToken: 'opaque-token',
);

// Older web builds included the selected kind and price band.
final _legacyRankingLink = Uri.parse(
  "${TasteCardClaimLink.build('https://soolgyul.com', _ticket)}&k=wine&b=5to10",
);

const _readyAccount = AccountCompletionStatus(
  profileComplete: true,
  displayName: '민지',
  adultAgeConfirmed: true,
  termsVersion: AccountPolicyVersions.terms,
  privacyVersion: AccountPolicyVersions.privacy,
  marketingOptIn: false,
  deletionState: 'active',
);

AppRoute _currentRoute(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute;

Future<(FakeSocialAuthGateway, _ClaimingTasteCardGateway)> _pumpApp(
  WidgetTester tester, {
  HandoffAnalytics? analytics,
  Stream<Uri>? links,
  String? installReferrer,
  Future<String?> Function()? installClipboard,
  Stream<NoticeTap>? noticeTaps,
  FriendsGateway? friends,
  FakeShare? share,
  TasteFitGateway? tasteFit,
  Future<TasteCardResult> Function(TasteCardPendingConversion ticket)? preview,
}) async {
  tester.view.physicalSize = defaultAppTestViewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final social = FakeSocialAuthGateway();
  addTearDown(social.close);
  final tasteCard = _ClaimingTasteCardGateway();
  if (preview != null) tasteCard.preview = preview;
  await tester.pumpWidget(
    App(
      analytics: analytics ?? HandoffAnalytics(),
      socialAuthGateway: social,
      accountCompletionGateway: FakeAccountCompletionGateway(
        status: _readyAccount,
      ),
      tasteCardGateway: tasteCard,
      tasteFitGateway: tasteFit,
      friendsGateway: friends,
      shareGateway: share,
      shareCardSender: share == null ? null : FakeShareCardSender(),
      incomingLinks: links,
      installClipboard: installClipboard,
      noticeTaps: noticeTaps,
      installReferrer: installReferrer == null
          ? null
          : () async => installReferrer,
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
    ),
  );
  await tester.pump();
  return (social, tasteCard);
}

/// The 인기 술 of whisky and of wine, keeping the band each read asked for.
class _Lineups extends FakeTasteFit {
  _Lineups()
    : super(
        fitAnswer(const []),
        lineupCardList: <LineupCard>[
          for (final kind in <DrinkType>[DrinkType.whisky, DrinkType.wine])
            LineupCard(
              key: kind.key,
              kind: kind,
              note: '가격대별 인기 술',
              count: 0,
              photos: const <String>[],
            ),
        ],
      );

  final List<String?> askedBands = <String?>[];

  @override
  Future<LineupFitView> lineup(String key, {String? band}) {
    askedBands.add('$key:$band');
    return super.lineup(key, band: band);
  }
}

/// Keeps the tickets the drinks were ranked with.
class _Ranks extends FakeTasteFit {
  _Ranks() : super(fitAnswer(const []));

  final List<String> tickets = <String>[];

  @override
  Future<VisitorRankingView> visitorRanking({
    required String resultId,
    required String sessionId,
    required String ticket,
    DrinkType? kind,
    String? band,
  }) async {
    tickets.add(ticket);
    return VisitorRankingView(
      bands: const <PriceBand>[PriceBand(key: 'any', label: '상관없어요')],
      openingBand: 'any',
      band: band,
      rows: const <FitListRowView>[],
    );
  }
}

void _expectSavedCard(WidgetTester tester, _ClaimingTasteCardGateway gateway) {
  expect(_currentRoute(tester), AppRoute.onboardingResult);
  expect(gateway.conversionRequests, hasLength(1));
  expect(gateway.conversionRequests.single.resultId, _ticket.resultId);
  expect(gateway.conversionRequests.single.conversionToken, 'opaque-token');
  final screen = tester.widget<TasteCardScreen>(find.byType(TasteCardScreen));
  expect(screen.viewData, designTasteCard);
}

Future<void> _expectCloseButton(WidgetTester tester) async {
  await tester.pumpAndSettle();
  // In the app the card closes from the header's X; nothing under it.
  expect(
    find.byKey(const ValueKey<String>('app-top-bar-close')),
    findsOneWidget,
  );
  expect(find.text('홈으로'), findsNothing);
}

const _knowsCard = '이미 만들어 두신\n카드가 있으시군요!';

/// From the first page, which knows the web card, through the drinks it
/// finds and the card itself, to the login that keeps it.
Future<void> _goThroughWebCard(
  WidgetTester tester, {
  VoidCallback? beforeCard,
}) async {
  expect(_currentRoute(tester), AppRoute.onboardingWelcome);
  expect(find.text(_knowsCard), findsOneWidget);
  expect(find.text('이미 계정이 있어요'), findsNothing);
  await tester.tap(find.byKey(const ValueKey<String>('web-card-open')));
  await tester.pumpAndSettle();
  expect(_currentRoute(tester), AppRoute.onboardingResult);
  expect(find.byType(FoundDrinksScreen), findsOneWidget);
  beforeCard?.call();
  await tester.tap(find.byKey(const ValueKey<String>('open-first-card')));
  await tester.pumpAndSettle();
  expect(
    tester.widget<TasteCardScreen>(find.byType(TasteCardScreen)).viewData,
    designTasteCard,
  );
  await tester.tap(find.text('카드 저장하기'));
  await tester.pumpAndSettle();
}

/// What the member did with friends; the reads the app warms while it
/// loads (every friend's first notes, the bell's count) are not acts.
extension on FakeFriends {
  List<String> get acts => <String>[
    for (final line in done)
      if (line != 'feed:null' && line != 'unreadNotices') line,
  ];
}

void main() {
  for (final signOut in [true, false]) {
    testWidgets(
      'during login conversion, ${signOut ? "sign-out wins" : "the newest link opens"}',
      (tester) async {
        final links = StreamController<Uri>.broadcast();
        addTearDown(links.close);
        final (social, cards) = await _pumpApp(tester, links: links.stream);
        social.emit(SocialAuthSessionEvent.noSession);
        await tester.pumpAndSettle();
        final link = TasteCardClaimLink.build('https://soolgyul.com', _ticket);
        links.add(link);
        await tester.pumpAndSettle();
        await _goThroughWebCard(tester);
        final wait = cards.conversionWait = Completer<void>();
        cards.authenticated = true;
        await tester.tap(
          find.byKey(const ValueKey<String>('kakao-login-button')),
        );
        await tester.pump();
        expect(cards.conversionRequests, hasLength(1));
        const nextId = '20000000-0000-4000-8000-000000000002';
        links.add(link);
        await tester.pump();
        expect(cards.conversionRequests, hasLength(1));
        if (signOut) {
          cards.authenticated = false;
          social.emit(SocialAuthSessionEvent.signedOut);
        } else {
          links.add(
            Uri.parse(link.toString().replaceFirst(_ticket.resultId, nextId)),
          );
        }
        await tester.pump();
        wait.complete();
        await tester.pumpAndSettle();
        if (signOut) {
          expect(_currentRoute(tester), AppRoute.appLogin);
          expect(find.byType(WebCardPreview), findsNothing);
        } else {
          expect(cards.conversionRequests.map((e) => e.resultId), [
            _ticket.resultId,
            nextId,
          ]);
          expect(_currentRoute(tester), AppRoute.onboardingResult);
        }
      },
    );
  }

  testWidgets(
    'paste denied keeps the ordinary welcome until a direct web link arrives, which the first page then knows',
    (tester) async {
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      final (social, cards) = await _pumpApp(
        tester,
        links: links.stream,
        installClipboard: () async => null,
      );
      social.emit(SocialAuthSessionEvent.noSession);
      await tester.pumpAndSettle();
      expect(_currentRoute(tester), AppRoute.onboardingWelcome);
      expect(find.byType(WebCardPreview), findsNothing);
      expect(cards.receipts, isEmpty);
      links.add(TasteCardClaimLink.build('https://soolgyul.com', _ticket));
      await tester.pumpAndSettle();
      await _goThroughWebCard(tester);
      expect(cards.conversionRequests, isEmpty);
      cards.authenticated = true;
      await tester.tap(
        find.byKey(const ValueKey<String>('kakao-login-button')),
      );
      await tester.pumpAndSettle();
      _expectSavedCard(tester, cards);
    },
  );

  testWidgets('an expired visitor card leaves login and home usable', (
    tester,
  ) async {
    final links = StreamController<Uri>.broadcast();
    addTearDown(links.close);
    final (social, cards) = await _pumpApp(tester, links: links.stream);
    cards.preview = (_) async => throw const TasteCardGatewayException(
      TasteCardGatewayOperation.preview,
      code: 'anonymous_result_expired',
    );
    social.emit(SocialAuthSessionEvent.noSession);
    await tester.pumpAndSettle();
    links.add(TasteCardClaimLink.build('https://soolgyul.com', _ticket));
    await tester.pumpAndSettle();
    expect(find.text(_knowsCard), findsNothing);
    expect(find.text('나한테 맞는 술\n같이 찾아볼까요?'), findsOneWidget);
    await openLoginFromWelcome(tester);
    cards.authenticated = true;
    await tester.tap(find.byKey(const ValueKey<String>('kakao-login-button')));
    await tester.pumpAndSettle();
    expect(_currentRoute(tester), AppRoute.home);
    expect(cards.conversionRequests, isEmpty);
  });

  testWidgets('맞는 술 보기 says what it reads, offers another try without a '
      'connection, and the drinks are ranked with the ticket', (tester) async {
    final fit = _Ranks();
    var reads = 0;
    var answer = Completer<TasteCardResult>();
    final (social, cards) = await _pumpApp(
      tester,
      installReferrer: TasteCardClaimLink.build(
        'https://soolgyul.com',
        _ticket,
      ).fragment,
      tasteFit: fit,
      preview: (_) {
        reads++;
        return answer.future;
      },
    );
    social.emit(SocialAuthSessionEvent.noSession);
    await tester.pumpAndSettle();
    expect(find.text(_knowsCard), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('web-card-open')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('웹에서 받아온 결과를\n정리하고 있어요'), findsOneWidget);
    // The read the first page began is the one waited for.
    final before = reads;
    answer.completeError(ConnectionFailure('offline'));
    await tester.pumpAndSettle();
    expect(find.text('다시 시도'), findsOneWidget);
    expect(reads, before);

    answer = Completer<TasteCardResult>()
      ..complete(
        TasteCardResult(
          resultId: _ticket.resultId,
          snapshotRef: _ticket.snapshotRef,
          ownership: TasteCardOwnership.anonymous,
          viewData: designTasteCard,
        ),
      );
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(reads, before + 1);
    expect(find.byType(FoundDrinksScreen), findsOneWidget);
    expect(fit.tickets.toSet(), <String>{'opaque-token'});
    expect(cards.conversionRequests, isEmpty);
  });

  testWidgets('a card that passed its week by 맞는 술 보기 says so, and 확인 '
      'leaves the ordinary first page', (tester) async {
    final (social, cards) = await _pumpApp(
      tester,
      installReferrer: TasteCardClaimLink.build(
        'https://soolgyul.com',
        _ticket,
      ).fragment,
      preview: (_) async => throw ConnectionFailure('offline'),
    );
    social.emit(SocialAuthSessionEvent.noSession);
    await tester.pumpAndSettle();
    cards.preview = (_) async => throw const TasteCardGatewayException(
      TasteCardGatewayOperation.preview,
      code: 'anonymous_result_expired',
    );
    await tester.tap(find.byKey(const ValueKey<String>('web-card-open')));
    await tester.pumpAndSettle();
    expect(find.text('앱으로 가져올 수 있는\n기간이 지난 카드예요.'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('taste-card-claim-close')),
    );
    await tester.pumpAndSettle();
    expect(_currentRoute(tester), AppRoute.onboardingWelcome);
    expect(find.text('이미 계정이 있어요'), findsOneWidget);
  });

  for (final (text, expected) in [
    ('https://soolgyul.com/claim', 'ios_clip_link_no_fragment'),
    ('https://soolgyul.com/claim#t=private', 'ios_clip_link_invalid'),
    ('https://example.com/claim#t=private', 'ios_clip_link_other'),
  ]) {
    testWidgets('an unusable clipboard link reports only $expected', (
      tester,
    ) async {
      final analytics = HandoffAnalytics();
      final (social, cards) = await _pumpApp(
        tester,
        analytics: analytics,
        installClipboard: () async => text,
      );
      social.emit(SocialAuthSessionEvent.noSession);
      await tester.pumpAndSettle();
      expect(analytics.events, [expected]);
      expect(analytics.parameters, isEmpty);
      expect(cards.receipts, isEmpty);
      expect(_currentRoute(tester), AppRoute.onboardingWelcome);
    });
  }

  testWidgets(
    'a slow first paste cannot replace the explicit card, and a failed preview still allows claiming',
    (tester) async {
      final analytics = HandoffAnalytics();
      final clipboard = Completer<String?>();
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      final (social, cards) = await _pumpApp(
        tester,
        links: links.stream,
        analytics: analytics,
        installClipboard: () => clipboard.future,
      );
      cards.preview = (_) async => throw StateError('offline');
      social.emit(SocialAuthSessionEvent.noSession);
      await tester.pumpAndSettle();
      final link = TasteCardClaimLink.build('https://soolgyul.com', _ticket);
      links.add(link);
      await tester.pumpAndSettle();
      clipboard.complete(link.toString().replaceFirst(_ticket.resultId, 'old'));
      await tester.pumpAndSettle();
      expect(cards.receipts, hasLength(1));
      expect(analytics.events, [
        'web_card_preview_failed',
        'ios_clip_link_skipped',
      ]);
      expect(analytics.parameters, isEmpty);
      // Its card cannot be read: the login can still take it.
      await tester.tap(find.byKey(const ValueKey<String>('web-card-open')));
      await tester.pumpAndSettle();
      expect(_currentRoute(tester), AppRoute.appLogin);
      expect(find.byType(WebCardPreview), findsNothing);
      cards.authenticated = true;
      await tester.tap(
        find.byKey(const ValueKey<String>('kakao-login-button')),
      );
      await tester.pumpAndSettle();
      _expectSavedCard(tester, cards);
    },
  );

  testWidgets(
    'a claim link opened while signed in is claimed at once and shows the card as saved',
    (tester) async {
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      final (social, tasteCard) = await _pumpApp(tester, links: links.stream);
      tasteCard.authenticated = true;
      social.emit(SocialAuthSessionEvent.initialSession);
      await tester.pumpAndSettle();
      expect(_currentRoute(tester), AppRoute.home);

      links.add(TasteCardClaimLink.build('https://soolgyul.com', _ticket));
      await tester.pumpAndSettle();

      _expectSavedCard(tester, tasteCard);
      expect(tasteCard.displays, [_ticket.resultId]);
      // Back from the card is home, not the web's onboarding.
      await _expectCloseButton(tester);
      await tester.tap(find.byKey(const ValueKey<String>('app-top-bar-close')));
      await tester.pumpAndSettle();
      expect(_currentRoute(tester), AppRoute.home);
    },
  );

  testWidgets(
    'a fresh install with the ticket in the Play referrer claims it right '
    'after the sign-in and lands on the card over home',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final referrer = TasteCardClaimLink.build(
          'https://soolgyul.com',
          _ticket,
        ).fragment;
        final analytics = HandoffAnalytics();
        final (social, tasteCard) = await _pumpApp(
          tester,
          analytics: analytics,
          installReferrer: referrer,
        );
        social.emit(SocialAuthSessionEvent.noSession);
        await tester.pumpAndSettle();
        expect(tasteCard.receipts, [('android', true, _ticket.resultId)]);
        expect(analytics.events, ['android_referrer_valid']);
        expect(tasteCard.displays, isEmpty);
        await _goThroughWebCard(
          tester,
          beforeCard: () => expect(tasteCard.displays, isEmpty),
        );
        expect(tasteCard.displays, [_ticket.resultId]);
        expect(tasteCard.conversionRequests, isEmpty);

        tasteCard.authenticated = true;
        await tester.tap(
          find.byKey(const ValueKey<String>('kakao-login-button')),
        );
        await tester.pumpAndSettle();

        _expectSavedCard(tester, tasteCard);
        await _expectCloseButton(tester);
        await tester.tap(
          find.byKey(const ValueKey<String>('app-top-bar-close')),
        );
        await tester.pumpAndSettle();
        expect(_currentRoute(tester), AppRoute.home);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'a fresh iPhone install with the claim link on the clipboard claims it '
    'right after the sign-in, and the clipboard is asked only once',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final analytics = HandoffAnalytics();
        var asked = 0;
        const recordId = '30000000-0000-4000-8000-000000000001';
        final share = FakeShare()
          ..cards[recordId] = testShareCard(
            recordId,
            rating: null,
            revisit: 'want_again',
          );
        final lineups = _Lineups();
        final (social, tasteCard) = await _pumpApp(
          tester,
          analytics: analytics,
          installClipboard: () async {
            asked++;
            return _legacyRankingLink.toString();
          },
          tasteFit: lineups,
          friends: FakeFriends(),
          share: share,
        );
        social.emit(SocialAuthSessionEvent.noSession);
        await tester.pumpAndSettle();
        expect(tasteCard.receipts, [('ios', true, _ticket.resultId)]);
        expect(analytics.events, ['ios_clip_link_valid']);
        expect(tasteCard.displays, isEmpty);
        expect(analytics.parameters, isEmpty);
        await _goThroughWebCard(tester);
        expect(tasteCard.conversionRequests, isEmpty);

        tasteCard.authenticated = true;
        await tester.tap(
          find.byKey(const ValueKey<String>('kakao-login-button')),
        );
        await tester.pumpAndSettle();

        _expectSavedCard(tester, tasteCard);
        expect(asked, 1);
        expect(analytics.events, [
          'ios_clip_link_valid',
          'web_card_displayed',
          'web_card_saved',
        ]);
        expect(analytics.parameters, isEmpty);
        expect(tasteCard.displays, [_ticket.resultId]);
        // Saving a record still asks who may see it.
        await tester.tap(
          find.byKey(const ValueKey<String>('visibility-confirm')),
        );
        await tester.pumpAndSettle();
        _expectSavedCard(tester, tasteCard);
        expect(lineups.askedBands, isEmpty);
        expect(find.byType(FitLineupResults), findsNothing);
        expect(find.text(ShareWords.composerTitle), findsNothing);
        expect(share.done, isEmpty);
        await tester.tap(
          find.byKey(const ValueKey<String>('taste-card-share')),
        );
        await tester.pumpAndSettle();
        expect(share.done, ['card:$recordId']);
        expect(find.text(ShareWords.composerTitle), findsOneWidget);
        await tester.tap(find.byTooltip('이전 화면으로 이동'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('app-top-bar-close')),
        );
        await tester.pumpAndSettle();
        expect(_currentRoute(tester), AppRoute.home);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('an old ranking link opens only its card while signed in', (
    tester,
  ) async {
    final links = StreamController<Uri>.broadcast();
    addTearDown(links.close);
    final lineups = _Lineups();
    final (social, tasteCard) = await _pumpApp(
      tester,
      links: links.stream,
      tasteFit: lineups,
    );
    tasteCard.authenticated = true;
    social.emit(SocialAuthSessionEvent.initialSession);
    await tester.pumpAndSettle();

    links.add(_legacyRankingLink);
    await tester.pumpAndSettle();

    _expectSavedCard(tester, tasteCard);
    expect(lineups.askedBands, isEmpty);
    expect(find.byType(FitLineupResults), findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('app-top-bar-close')));
    await tester.pumpAndSettle();
    expect(find.byType(FitLineupResults), findsNothing);
    expect(_currentRoute(tester), AppRoute.home);
  });

  testWidgets('a legacy Play referrer opens only the card after sign-in', (
    tester,
  ) async {
    final referrer = _legacyRankingLink.fragment;
    final lineups = _Lineups();
    final (social, tasteCard) = await _pumpApp(
      tester,
      installReferrer: referrer,
      tasteFit: lineups,
    );
    social.emit(SocialAuthSessionEvent.noSession);
    await tester.pumpAndSettle();
    await _goThroughWebCard(tester);

    tasteCard.authenticated = true;
    await tester.tap(find.byKey(const ValueKey<String>('kakao-login-button')));
    await tester.pumpAndSettle();

    _expectSavedCard(tester, tasteCard);
    expect(lineups.askedBands, isEmpty);
    expect(find.byType(FitLineupResults), findsNothing);
  });

  testWidgets(
    'a claim from the web\'s ranking that the server refuses shows the '
    'retry, not the ranking',
    (tester) async {
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      final lineups = _Lineups();
      final (social, tasteCard) = await _pumpApp(
        tester,
        links: links.stream,
        tasteFit: lineups,
      );
      tasteCard
        ..authenticated = true
        ..refusal = 'conversion_token_rejected';
      social.emit(SocialAuthSessionEvent.initialSession);
      await tester.pumpAndSettle();

      links.add(_legacyRankingLink);
      await tester.pumpAndSettle();

      expect(_currentRoute(tester), AppRoute.onboardingResult);
      expect(find.byType(FitLineupResults), findsNothing);
      expect(lineups.askedBands, isEmpty);
    },
  );

  testWidgets('a claim the server refuses shows the retry, not a card', (
    tester,
  ) async {
    final links = StreamController<Uri>.broadcast();
    addTearDown(links.close);
    final (social, tasteCard) = await _pumpApp(tester, links: links.stream);
    tasteCard
      ..authenticated = true
      ..refusal = 'conversion_token_rejected';
    social.emit(SocialAuthSessionEvent.initialSession);
    await tester.pumpAndSettle();

    links.add(TasteCardClaimLink.build('https://soolgyul.com', _ticket));
    await tester.pumpAndSettle();

    expect(_currentRoute(tester), AppRoute.onboardingResult);
    expect(find.byType(TasteCardScreen), findsNothing);
    expect(find.text('술결 카드를 완성하지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);

    tasteCard.refusal = null;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(tasteCard.conversionRequests, hasLength(2));
    expect(find.byType(TasteCardScreen), findsOneWidget);
  });

  for (final (referrer, event) in [
    ('', 'android_referrer_empty'),
    (
      'utm_source=meta&utm_medium=paid&utm_content=private',
      'android_referrer_meta_paid',
    ),
    ('utm_source=meta&utm_medium=organic', 'android_referrer_other'),
    ('t=opaque-token&r=card', 'android_referrer_incomplete'),
    ('r=%zz', 'android_referrer_invalid'),
  ]) {
    testWidgets('Play referrer without a card reports only $event', (
      tester,
    ) async {
      final analytics = HandoffAnalytics();
      final (social, cards) = await _pumpApp(
        tester,
        analytics: analytics,
        installReferrer: referrer,
      );
      social.emit(SocialAuthSessionEvent.noSession);
      await tester.pumpAndSettle();
      expect(analytics.events, [event]);
      expect(analytics.parameters, isEmpty);
      expect(cards.receipts, isEmpty);
      expect(cards.displays, isEmpty);
    });
  }

  for (final (code, words) in <(String, String)>[
    ('anonymous_result_claimed', '이미 다른 계정을 통해\n앱으로 가져간 카드예요.'),
    ('anonymous_result_expired', '앱으로 가져올 수 있는\n기간이 지난 카드예요.'),
  ]) {
    testWidgets('a claim refused with $code says so, and 확인 closes it to '
        'where the member was', (tester) async {
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      final analytics = HandoffAnalytics();
      final (social, tasteCard) = await _pumpApp(
        tester,
        links: links.stream,
        analytics: analytics,
      );
      tasteCard
        ..authenticated = true
        ..refusal = code;
      social.emit(SocialAuthSessionEvent.initialSession);
      await tester.pumpAndSettle();
      expect(_currentRoute(tester), AppRoute.home);

      links.add(TasteCardClaimLink.build('https://soolgyul.com', _ticket));
      await tester.pumpAndSettle();

      expect(_currentRoute(tester), AppRoute.onboardingResult);
      expect(find.text(words), findsOneWidget);
      expect(analytics.events, ['web_card_save_rejected']);
      expect(tasteCard.displays, isEmpty);
      expect(find.text('술결 카드를 완성하지 못했어요'), findsNothing);
      expect(find.text('다시 시도'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey<String>('taste-card-claim-close')),
      );
      await tester.pumpAndSettle();
      expect(_currentRoute(tester), AppRoute.home);
      expect(tasteCard.conversionRequests, hasLength(1));
    });
  }

  testWidgets('a link that is not a claim changes nothing', (tester) async {
    final links = StreamController<Uri>.broadcast();
    addTearDown(links.close);
    final (social, tasteCard) = await _pumpApp(tester, links: links.stream);
    tasteCard.authenticated = true;
    social.emit(SocialAuthSessionEvent.initialSession);
    await tester.pumpAndSettle();

    final ticket = TasteCardClaimLink.build('https://soolgyul.com', _ticket);
    for (final link in <Uri>[
      // The app's own scheme is not a claim.
      Uri.parse('soolgyul://x/claim#${ticket.fragment}'),
      Uri.parse('https://soolgyul.com/faq/'),
    ]) {
      links.add(link);
      await tester.pumpAndSettle();

      expect(_currentRoute(tester), AppRoute.home, reason: '$link');
      expect(tasteCard.receipts, isEmpty);
      expect(tasteCard.conversionRequests, isEmpty, reason: '$link');
    }
  });

  testWidgets('a Play referrer carrying an old friend invitation does '
      'nothing after the sign-in', (tester) async {
    final friends = FakeFriends();
    final (social, tasteCard) = await _pumpApp(
      tester,
      installReferrer: 'f=friendtoken',
      friends: friends,
    );
    social.emit(SocialAuthSessionEvent.noSession);
    await tester.pumpAndSettle();
    await openLoginFromWelcome(tester);
    tasteCard.authenticated = true;
    await tester.tap(find.byKey(const ValueKey<String>('kakao-login-button')));
    await tester.pumpAndSettle();
    expect(_currentRoute(tester), AppRoute.home);
    expect(friends.acts, isEmpty);
  });

  group('links from friends', () {
    const site = 'https://soolgyul.com';

    Future<(FakeFriends, StreamController<Uri>)> signedIn(
      WidgetTester tester, {
      Future<String?> Function()? installClipboard,
      Stream<NoticeTap>? noticeTaps,
    }) async {
      final friends = FakeFriends();
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      final (social, tasteCard) = await _pumpApp(
        tester,
        links: links.stream,
        installClipboard: installClipboard,
        noticeTaps: noticeTaps,
        friends: friends,
      );
      tasteCard.authenticated = true;
      social.emit(SocialAuthSessionEvent.initialSession);
      await tester.pumpAndSettle();
      // A link already waiting (the clipboard) has opened its drink's page.
      expect(
        _currentRoute(tester),
        anyOf(AppRoute.home, AppRoute.tasteFitDetail),
      );
      return (friends, links);
    }

    BottleShare reading(FakeFriends friends, String? status) =>
        BottleShare.fromJson(<String, Object?>{
          ...friends.acceptingShare.share!.toJson(),
          'friend_status': ?status,
        });

    final shareLink = InviteLinks.share.build(site, 'sharetoken0123456');

    Future<void> back(WidgetTester tester) async {
      await tester.tap(find.byTooltip('이전 화면으로 이동').last);
      await tester.pumpAndSettle();
    }

    testWidgets('a bottle link opens the drink\'s own page over home, '
        'befriends nobody, and offers the sender on home once it is '
        'closed', (tester) async {
      final (friends, links) = await signedIn(tester);
      friends.reading = reading(friends, 'not_friends');
      links.add(shareLink);
      await tester.pumpAndSettle();
      expect(friends.acts, <String>['share:sharetoken0123456']);
      expect(_currentRoute(tester), AppRoute.tasteFitDetail);
      expect(find.text('라프로익 10년'), findsWidgets);
      expect(
        find.byKey(const ValueKey<String>('befriend-sheet')),
        findsNothing,
      );
      expect(find.text(FriendsWords.befriendTitle('하린')), findsNothing);

      await back(tester);
      expect(_currentRoute(tester), AppRoute.home);
      expect(find.text('하린님을 친구로 추가할까요?'), findsOneWidget);
      expect(find.text(FriendsWords.befriendBody), findsOneWidget);
      expect(find.text('친구 맺기'), findsOneWidget);
      expect(find.text('닫기'), findsOneWidget);
      expect(friends.acts, <String>['share:sharetoken0123456']);

      await tester.tap(find.byKey(const ValueKey<String>('befriend-confirm')));
      await tester.pumpAndSettle();
      expect(friends.acts, <String>[
        'share:sharetoken0123456',
        'acceptShare:sharetoken0123456',
      ]);
      expect(
        find.byKey(const ValueKey<String>('befriend-sheet')),
        findsNothing,
      );
      expect(find.text('하린님과 친구가 됐어요'), findsOneWidget);
    });

    testWidgets('the offer closed with 닫기 befriends nobody, and comes '
        'once', (tester) async {
      final (friends, links) = await signedIn(tester);
      friends.reading = reading(friends, 'not_friends');
      links.add(shareLink);
      await tester.pumpAndSettle();
      await back(tester);
      await tester.tap(find.byKey(const ValueKey<String>('befriend-close')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('befriend-sheet')),
        findsNothing,
      );
      expect(friends.acts, <String>['share:sharetoken0123456']);
      expect(_currentRoute(tester), AppRoute.home);
    });

    for (final status in <String>['friends', 'self']) {
      testWidgets('$status: the drink\'s page, and no offer', (tester) async {
        final (friends, links) = await signedIn(tester);
        friends.reading = reading(friends, status);
        links.add(shareLink);
        await tester.pumpAndSettle();
        expect(_currentRoute(tester), AppRoute.tasteFitDetail);
        await back(tester);
        expect(_currentRoute(tester), AppRoute.home);
        expect(
          find.byKey(const ValueKey<String>('befriend-sheet')),
          findsNothing,
        );
        expect(friends.acts, <String>['share:sharetoken0123456']);
      });
    }

    testWidgets('a link that is gone says so, with no drink page', (
      tester,
    ) async {
      final (friends, links) = await signedIn(tester);
      friends.reading = const BottleShare(open: false);
      links.add(shareLink);
      await tester.pumpAndSettle();
      expect(find.text(FriendsWords.linkGone), findsOneWidget);
      expect(_currentRoute(tester), AppRoute.home);
      expect(
        find.byKey(const ValueKey<String>('befriend-sheet')),
        findsNothing,
      );
    });

    testWidgets('a /friend/ link, on the site or in the app\'s own scheme, '
        'does nothing', (tester) async {
      final (friends, links) = await signedIn(tester);
      for (final link in <Uri>[
        Uri.parse('$site/friend/#f=friendtoken'),
        Uri.parse('soolgyul://friend?f=friendtoken'),
      ]) {
        links.add(link);
        await tester.pumpAndSettle();
        expect(_currentRoute(tester), AppRoute.home, reason: '$link');
      }
      expect(friends.acts, isEmpty);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('the link on the clipboard of a fresh iPhone install is '
        'opened like a tapped one', (tester) async {
      final (friends, _) = await signedIn(
        tester,
        installClipboard: () async =>
            '이거 마셔 봐요\n${InviteLinks.share.build(site, 'sharetoken0123456')}',
      );
      expect(friends.acts, <String>['share:sharetoken0123456']);
      expect(_currentRoute(tester), AppRoute.tasteFitDetail);
    });

    testWidgets('other text on the clipboard opens nothing', (tester) async {
      final (friends, _) = await signedIn(
        tester,
        installClipboard: () async => 'https://example.com/share/#s=abc',
      );
      expect(friends.acts, isEmpty);
    });

    testWidgets('+ 친구 on the feed opens the nickname search, not a link '
        'copy', (tester) async {
      final (friends, _) = await signedIn(tester);
      friends.people['하린'] = const FriendSearchPerson(
        id: 'p1',
        name: '하린',
        status: 'none',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AppBottomNav),
          matching: find.text('피드'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('feed-add-friend')));
      await tester.pumpAndSettle();
      expect(find.text(FriendsWords.searchTitle), findsWidgets);
      await tester.enterText(
        find.byKey(const ValueKey<String>('friend-search-field')),
        '하린',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('friend-search-add')),
        findsOneWidget,
      );
      expect(friends.done, contains('search:하린'));
    });

    testWidgets('tapping the notice of a friend request opens 내 친구 관리', (
      tester,
    ) async {
      final taps = StreamController<NoticeTap>.broadcast();
      addTearDown(taps.close);
      await signedIn(tester, noticeTaps: taps.stream);
      taps.add(const NoticeTap('friends_manage'));
      await tester.pumpAndSettle();
      expect(find.text(FriendsWords.manageTitle), findsWidgets);
      expect(find.text(FriendsWords.remove), findsNothing);
    });
  });

  group('notices', () {
    testWidgets('a tapped push with open notices opens 알림', (tester) async {
      final taps = StreamController<NoticeTap>.broadcast();
      addTearDown(taps.close);
      final friends = FakeFriends();
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      final (social, tasteCard) = await _pumpApp(
        tester,
        links: links.stream,
        noticeTaps: taps.stream,
        friends: friends,
      );
      tasteCard.authenticated = true;
      social.emit(SocialAuthSessionEvent.initialSession);
      await tester.pumpAndSettle();
      taps.add(const NoticeTap('notices'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('notices')), findsOneWidget);
      expect(friends.done, contains('readNotices'));
    });
  });

  group('a tapped push by its kind', () {
    Future<
      (FakeFriends, _ClaimingTasteCardGateway, StreamController<NoticeTap>)
    >
    pump(WidgetTester tester) async {
      final taps = StreamController<NoticeTap>.broadcast();
      addTearDown(taps.close);
      final friends = FakeFriends()..unread = 3;
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      final (social, tasteCard) = await _pumpApp(
        tester,
        links: links.stream,
        noticeTaps: taps.stream,
        friends: friends,
      );
      tasteCard.authenticated = true;
      social.emit(SocialAuthSessionEvent.initialSession);
      await tester.pumpAndSettle();
      return (friends, tasteCard, taps);
    }

    testWidgets('an old push of kind note_saved just opens the inbox', (
      tester,
    ) async {
      final (friends, tasteCard, taps) = await pump(tester);
      taps.add(const NoticeTap('notices', kind: 'note_saved', noticeId: 'n7'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('notices')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('my-feed')), findsNothing);
      expect(friends.done, contains('unreadNotices'));
      expect(tasteCard.opened, isEmpty);
    });

    testWidgets('a card on the feed tab opens that drink\'s fit page', (
      tester,
    ) async {
      final (friends, _, _) = await pump(tester);
      friends.notes = <FriendNote>[testFriendNote(1)];
      await tester.tap(find.text('피드'));
      await tester.pumpAndSettle();
      expect(_currentRoute(tester), AppRoute.explore);
      await tester.tap(find.text('라프로익 1년'));
      await tester.pumpAndSettle();
      expect(_currentRoute(tester), AppRoute.tasteFitDetail);
      expect(
        tester
            .widget<TasteFitDetailScreen>(find.byType(TasteFitDetailScreen))
            .selection
            .drink
            .id,
        'drink-1',
      );
    });

    for (final kind in <String>['friend_request', 'friend_made']) {
      testWidgets('$kind opens the inbox and reads the count again', (
        tester,
      ) async {
        final (friends, _, taps) = await pump(tester);
        taps.add(
          NoticeTap('notices', kind: kind, noticeId: 'n3', friendId: 'f1'),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey<String>('notices')), findsOneWidget);
        expect(friends.done, contains('unreadNotices'));
      });
    }
  });

  group('claim link', () {
    const site = 'https://soolgyul.com';
    const ticket = TasteCardPendingConversion(
      anonymousSessionId: 'anon-session',
      resultId: '20000000-0000-4000-8000-000000000001',
      snapshotRef: 'snapshot/ref v3',
      conversionToken: 'a.b-c_d',
    );

    test('the link carries the whole ticket and parses back to it', () {
      final link = TasteCardClaimLink.build(site, ticket);
      expect(link.host, 'soolgyul.com');
      expect(link.path, '/claim');
      // Nothing of the ticket is in the part a server sees.
      expect(link.query, isEmpty);
      final parsed = TasteCardClaimLink.parse(link, baseUrl: site)!;
      expect(parsed.anonymousSessionId, ticket.anonymousSessionId);
      expect(parsed.resultId, ticket.resultId);
      expect(parsed.snapshotRef, ticket.snapshotRef);
      expect(parsed.conversionToken, ticket.conversionToken);
      expect(
        Uri.splitQueryString(link.fragment).keys,
        unorderedEquals(['s', 'r', 'n', 't']),
      );
    });

    test('other links and incomplete tickets are not a claim', () {
      TasteCardPendingConversion? parse(String link) =>
          TasteCardClaimLink.parse(Uri.parse(link), baseUrl: site);
      expect(parse('https://soolgyul.com/'), isNull);
      expect(parse('https://soolgyul.com/claim#s=x&r=y'), isNull);
      expect(TasteCardClaimLink.parseInstallReferrer(null), isNull);
      expect(
        TasteCardClaimLink.parseInstallReferrer('utm_source=play'),
        isNull,
      );
    });

    test('a link is a claim only on the intro site', () {
      final ticketPart = TasteCardClaimLink.build(site, ticket).fragment;
      TasteCardPendingConversion? parse(String link) =>
          TasteCardClaimLink.parse(Uri.parse(link), baseUrl: site);
      // The site answers on www and with a trailing slash.
      expect(parse('https://www.soolgyul.com/claim/#$ticketPart'), isNotNull);
      // Any page can write a link with the app's scheme or another host.
      expect(parse('soolgyul://x/claim#$ticketPart'), isNull);
      expect(parse('https://evil.example/claim#$ticketPart'), isNull);
      expect(parse('http://soolgyul.com/claim#$ticketPart'), isNull);
      // The ticket is read after the "#" only.
      expect(parse('https://soolgyul.com/claim?$ticketPart'), isNull);
    });

    test('the Play install referrer is the link\'s part after the #', () {
      final query = TasteCardClaimLink.build(site, ticket).fragment;
      final parsed = TasteCardClaimLink.parseInstallReferrer(query)!;
      expect(parsed.resultId, ticket.resultId);
      expect(parsed.snapshotRef, ticket.snapshotRef);
      expect(parsed.conversionToken, ticket.conversionToken);
    });

    test('the clipboard\'s claim is the first claim link in its text', () {
      final link = TasteCardClaimLink.build(site, ticket).toString();
      final found = TasteCardClaimLink.inspectClipboard(
        'https://soolgyul.com/claim\n술결 카드\n$link',
        baseUrl: site,
      );
      expect(found.claim?.conversionToken, ticket.conversionToken);
      expect(found.status, ClipboardLinkStatus.valid);
      for (final (text, reason) in [
        ('https://soolgyul.com/share/#s=abc', ClipboardLinkStatus.other),
        ('https://example.com/claim', ClipboardLinkStatus.other),
        ('https://soolgyul.com/claim/', ClipboardLinkStatus.missingFragment),
        ('https://soolgyul.com/claim#s=abc', ClipboardLinkStatus.invalidTicket),
      ]) {
        final result = TasteCardClaimLink.inspectClipboard(text, baseUrl: site);
        expect(result.claim, isNull);
        expect(result.status, reason);
      }
    });
  });
}

final class _ClaimingTasteCardGateway
    implements TasteCardGateway, CardHandoffGateway {
  Future<TasteCardResult> Function(TasteCardPendingConversion)? preview;
  @override
  Future<TasteCardResult> previewVisitorCard(
    TasteCardPendingConversion ticket,
  ) async => preview != null
      ? preview!(ticket)
      : TasteCardResult(
          resultId: ticket.resultId,
          snapshotRef: ticket.snapshotRef,
          ownership: TasteCardOwnership.anonymous,
          viewData: designTasteCard,
        );

  final displays = <String>[];
  final receipts = <(String, bool, String)>[];

  @override
  Future<void> recordHandoff(
    TasteCardPendingConversion ticket, {
    required String platform,
    required bool arrived,
    bool displayed = false,
  }) async {
    if (displayed) {
      displays.add(ticket.resultId);
      return;
    }
    receipts.add((platform, arrived, ticket.resultId));
    // Even a failed receipt must leave sign-in and claiming usable.
    throw StateError('offline');
  }

  bool authenticated = false;

  /// The error code every claim is refused with; null takes the card.
  String? refusal;
  Completer<void>? conversionWait;
  final List<AnonymousTasteCardConversionRequest> conversionRequests =
      <AnonymousTasteCardConversionRequest>[];

  @override
  bool get isAuthenticated => authenticated;

  @override
  Future<TasteCardCreateOutcome> create(
    CreateTasteCardResultRequest request,
  ) async => throw UnimplementedError('the claim flow creates no card');

  @override
  Future<TasteCardResult> convert(
    AnonymousTasteCardConversionRequest request,
  ) async {
    conversionRequests.add(request);
    if (conversionWait case final wait?) await wait.future;
    if (refusal case final code?) {
      throw TasteCardGatewayException(
        TasteCardGatewayOperation.convert,
        code: code,
      );
    }
    return TasteCardResult(
      resultId: request.resultId,
      recordId: '30000000-0000-4000-8000-000000000001',
      snapshotRef: _ticket.snapshotRef,
      ownership: TasteCardOwnership.saved,
      viewData: designTasteCard,
    );
  }

  /// The saved cards opened by id.
  final List<String> opened = <String>[];

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) async {
    opened.add(resultId);
    return TasteCardResult(
      resultId: resultId,
      recordId: '30000000-0000-4000-8000-000000000001',
      snapshotRef: _ticket.snapshotRef,
      ownership: TasteCardOwnership.saved,
      viewData: designTasteCard,
    );
  }

  @override
  Future<void> deleteOwnedResult(String resultId) async =>
      throw UnimplementedError('the claim flow deletes no card');
}
