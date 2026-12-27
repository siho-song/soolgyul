import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/claim_link.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_snapshot_view_data.dart';
import 'package:soolgyul/src/features/taste_card/presentation/found_drinks_screen.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';
import 'package:soolgyul/src/widgets/app_term_tooltip.dart';

import '../support/app_test_harness.dart';
import '../support/design_taste_card.dart';
import '../support/fake_search.dart';
import '../support/sensory_fixtures.dart';
import '../support/taste_card_envelopes.dart';
import '../support/test_catalog.dart';

// The app's first visit: a record without a login, what it found, its card,
// the sign-up that keeps it, and the tour of home.

const _resultId = '20000000-0000-4000-8000-000000000001';

/// The card of the server's fixture: a 테이스팅 노트, and explained words
/// among the reasons on both sides.
final _wholeCard = readCard(
  readJsonAsset(
    'supabase/functions/_tests/fixtures/taste_card_envelope_v3.json',
  ),
).viewData;

class _Cards implements TasteCardGateway, CardHandoffGateway {
  _Cards({this.view = designTasteCard});

  final TasteCardSnapshotViewData view;
  bool signedIn = false;
  bool refuseConversion = false;
  final created = <CreateTasteCardResultRequest>[];
  final converted = <AnonymousTasteCardConversionRequest>[];
  final opened = <String>[];

  TasteCardResult _card(TasteCardOwnership ownership) => TasteCardResult(
    resultId: _resultId,
    snapshotRef: view.snapshotRef,
    ownership: ownership,
    viewData: view,
    pendingConversion: ownership == TasteCardOwnership.saved
        ? null
        : TasteCardPendingConversion(
            anonymousSessionId: 'visitor',
            resultId: _resultId,
            snapshotRef: view.snapshotRef,
            conversionToken: 'ticket',
          ),
  );

  @override
  bool get isAuthenticated => signedIn;

  @override
  Future<TasteCardCreateOutcome> create(
    CreateTasteCardResultRequest request,
  ) async {
    created.add(request);
    return TasteCardFinalOutcome(_card(TasteCardOwnership.anonymous));
  }

  @override
  Future<TasteCardResult> convert(
    AnonymousTasteCardConversionRequest request,
  ) async {
    converted.add(request);
    if (refuseConversion) {
      throw const TasteCardGatewayException(
        TasteCardGatewayOperation.convert,
        code: 'anonymous_result_expired',
      );
    }
    return _card(TasteCardOwnership.saved);
  }

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) async {
    opened.add(resultId);
    return _card(TasteCardOwnership.saved);
  }

  @override
  Future<TasteCardResult> previewVisitorCard(
    TasteCardPendingConversion ticket,
  ) async => _card(TasteCardOwnership.anonymous);

  @override
  Future<void> recordHandoff(
    TasteCardPendingConversion ticket, {
    required String platform,
    required bool arrived,
    bool displayed = false,
  }) async {}

  @override
  Future<void> deleteOwnedResult(String resultId) => throw UnimplementedError();
}

const _found = CatalogDrink(
  id: 'found-1',
  displayName: '찾은 와인',
  category: DrinkCategory.redWine,
);

class _Fit extends FakeTasteFit {
  _Fit()
    : super(
        fitAnswer([fitVerdict('found-1', TasteFitBadge.star)]),
        suggestions: const <CatalogDrink>[_found],
      );

  @override
  Future<VisitorRankingView> visitorRanking({
    required String resultId,
    required String sessionId,
    required String ticket,
    DrinkType? kind,
    String? band,
  }) async => VisitorRankingView(
    bands: const <PriceBand>[PriceBand(key: 'any', label: '상관없어요')],
    openingBand: 'any',
    band: band,
    rows: <FitListRowView>[
      if (band != null)
        FitListRowView(
          drink: _found,
          verdict: fitVerdict('found-1', TasteFitBadge.star),
        ),
    ],
  );
}

AppRouter _router(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow)));

final _dim = find.byKey(const ValueKey<String>('home-tour-dim'));
final _tourAction = find.byKey(const ValueKey<String>('home-tour-action'));

/// Lets the tour find its spot.
Future<void> _look(WidgetTester tester) async {
  await tester.pumpAndSettle();
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Records the first drink with nobody logged in, up to what it found.
Future<(FakeSocialAuthGateway, _Cards)> _recordFirst(
  WidgetTester tester, {
  AccountCompletionStatus? account,
  TasteCardSnapshotViewData view = designTasteCard,
}) async {
  useTestViewport(tester);
  final social = newAuthGateway();
  final cards = _Cards(view: view);
  await tester.pumpWidget(
    App(
      socialAuthGateway: social,
      accountCompletionGateway: FakeAccountCompletionGateway(status: account),
      tasteCardGateway: cards,
      tasteFitGateway: _Fit(),
      cardCountLoader: () async => 1,
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      catalogSearchGateway: const TestCatalogGateway(),
    ),
  );
  await tester.pump();
  social.emit(SocialAuthSessionEvent.noSession);
  await tester.pumpAndSettle();
  await startOnboarding(tester);
  await tester.enterText(find.byType(TextFormField), '스모키');
  await pumpCatalogSearch(tester);
  await tester.tap(find.text('테스트 스모키 위스키'));
  await tester.pumpAndSettle();
  await tapSensoryOption(tester, 'revisit:wantAgain');
  await tapSensoryOption(tester, 'sensory-next');
  await completeSensoryQuestionsWithOneAnswer(tester);
  expect(find.byType(FoundDrinksScreen), findsOneWidget);
  return (social, cards);
}

Future<void> _logIn(WidgetTester tester, _Cards cards) async {
  await tester.tap(find.text('내 술결 카드 열어 보기'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('카드 저장하기'));
  await tester.pumpAndSettle();
  cards.signedIn = true;
  await tester.tap(find.byKey(const ValueKey<String>('kakao-login-button')));
  await tester.pumpAndSettle();
}

TasteCardPendingConversion _ticketOf(TasteCardSnapshotViewData view) =>
    TasteCardPendingConversion(
      anonymousSessionId: 'visitor',
      resultId: _resultId,
      snapshotRef: view.snapshotRef,
      conversionToken: 'ticket',
    );

/// The tour's four steps before the card.
Future<void> _tourToCard(WidgetTester tester) async {
  await _look(tester);
  await tester.tapAt(
    tester.getCenter(find.byKey(const ValueKey<String>('home-search-bar'))),
  );
  await _look(tester);
  await tester.tapAt(tester.getCenter(find.text('찾은 와인')));
  await _look(tester);
  await tester.tap(find.text('다음'));
  await _look(tester);
  await tester.tapAt(
    tester.getCenter(find.byKey(const ValueKey<String>('home-record-chip'))),
  );
  await _look(tester);
}

/// The celebration over the 기록 tab, which 완료하기 leaves.
Future<void> _expectCelebration(WidgetTester tester) async {
  expect(_dim, findsNothing);
  expect(_router(tester).stack, <AppRoute>[AppRoute.preference]);
  expect(find.text('첫 번째 기록 완료!'), findsOneWidget);
  expect(find.text('테스터님의 술결,\n이제 시작이에요'), findsOneWidget);
  await tester.tap(find.text('완료하기'));
  await tester.pumpAndSettle();
  expect(find.text('첫 번째 기록 완료!'), findsNothing);
  expect(_router(tester).stack, <AppRoute>[AppRoute.preference]);
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('a visitor records without a login; back goes from the card to '
      'what was found and no further', (tester) async {
    final (_, cards) = await _recordFirst(tester);
    expect(cards.created.single.anonymousSessionId, isNotNull);
    expect(find.byTooltip('이전 화면으로 이동'), findsNothing);

    await tester.tap(find.text('내 술결 카드 열어 보기'));
    await tester.pumpAndSettle();
    expect(find.text('첫 술결 카드가 도착했어요'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FoundDrinksScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FoundDrinksScreen), findsOneWidget);
    expect(_router(tester).currentRoute, AppRoute.onboardingResult);
  });

  testWidgets('카드 저장하기 leads through the sign-up to home, whose tour shows '
      'the search, a face, the verdict and the first card, then the 기록 tab', (
    tester,
  ) async {
    final (_, cards) = await _recordFirst(tester);
    await _logIn(tester, cards);
    expect(_router(tester).currentRoute, AppRoute.profileSetup);
    expect(
      find.byKey(const ValueKey<String>('kakao-login-button')),
      findsNothing,
    );
    await completeProfileSetup(tester, name: '테스터');
    expect(cards.converted.single.conversionToken, 'ticket');
    expect(_router(tester).stack, <AppRoute>[AppRoute.home]);

    await _look(tester);
    expect(find.text('1/5'), findsOneWidget);
    expect(find.text('여기를 눌러 궁금한 술을 찾아볼까요?'), findsOneWidget);
    // Nothing but the lit spot takes a touch.
    await tester.tapAt(const Offset(200, 800));
    await _look(tester);
    expect(_router(tester).currentRoute, AppRoute.home);

    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey<String>('home-search-bar'))),
    );
    await _look(tester);
    expect(_router(tester).currentRoute, AppRoute.tasteFitSearch);
    expect(find.text('2/5'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('찾은 와인')));
    await _look(tester);
    expect(_router(tester).currentRoute, AppRoute.tasteFitDetail);
    expect(find.text('3/5'), findsOneWidget);
    await tester.tap(find.text('다음'));
    await _look(tester);
    expect(_router(tester).currentRoute, AppRoute.home);
    expect(find.text('4/5'), findsOneWidget);
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey<String>('home-record-chip'))),
    );
    await _look(tester);
    expect(cards.opened, <String>[_resultId]);
    expect(find.byType(TasteCardScreen), findsOneWidget);
    expect(find.text('5/5'), findsOneWidget);
    expect(find.text('좋게 느끼신 점, 부담으로 느끼신 점을\n풀어뒀어요'), findsOneWidget);
    await tester.tap(_tourAction);
    await _look(tester);
    await _expectCelebration(tester);
  });

  testWidgets('the tour of a whole card goes on over its note and an '
      'explained word to the first record\'s celebration', (tester) async {
    final (_, cards) = await _recordFirst(tester, view: _wholeCard);
    await _logIn(tester, cards);
    await completeProfileSetup(tester, name: '테스터');
    await _tourToCard(tester);

    expect(find.text('5/7'), findsOneWidget);
    expect(find.text('알려 주신 맛을\n제가 노트로 정리해 뒀어요'), findsOneWidget);
    expect(_dim, findsOneWidget);
    await tester.tap(find.text('다음'));
    await _look(tester);
    // The note offers no form: the tour has spoken of it.
    expect(find.text('테이스팅 노트를 채웠어요'), findsNothing);
    expect(find.text('6/7'), findsOneWidget);
    expect(find.text('밑줄 친 단어를 눌러볼까요?'), findsOneWidget);
    expect(find.byType(TermTooltipLayer), findsNothing);

    final word = find
        .byKey(const ValueKey<String>('taste-card-term-까베르네 소비뇽'))
        .hitTestable(at: Alignment.center);
    expect(word, findsNothing, reason: 'only the tour takes the touch');
    await tester.tapAt(
      tester.getCenter(
        find.byKey(const ValueKey<String>('taste-card-term-까베르네 소비뇽')).first,
      ),
    );
    await _look(tester);
    expect(find.text('7/7'), findsOneWidget);
    expect(find.byType(TermTooltipLayer), findsOneWidget);
    expect(find.textContaining('테스터님 용어 사전에'), findsOneWidget);
    await tester.tap(find.text('알겠어요'));
    await _look(tester);
    expect(find.byType(TermTooltipLayer), findsNothing);
    await _expectCelebration(tester);
  });

  testWidgets('the phone\'s back on the last step closes the balloon and '
      'ends the tour on the card', (tester) async {
    final (_, cards) = await _recordFirst(tester, view: _wholeCard);
    await _logIn(tester, cards);
    await completeProfileSetup(tester, name: '테스터');
    await _tourToCard(tester);
    await tester.tap(find.text('다음'));
    await _look(tester);
    await tester.tapAt(
      tester.getCenter(
        find.byKey(const ValueKey<String>('taste-card-term-까베르네 소비뇽')).first,
      ),
    );
    await _look(tester);
    expect(find.byType(TermTooltipLayer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _look(tester);
    expect(find.byType(TermTooltipLayer), findsNothing);
    expect(_dim, findsNothing);
    expect(find.byType(TasteCardScreen), findsOneWidget);
    expect(find.text('첫 번째 기록 완료!'), findsNothing);
  });

  testWidgets('건너뛰기 on the card leaves it as it is, with no celebration', (
    tester,
  ) async {
    final (_, cards) = await _recordFirst(tester, view: _wholeCard);
    await _logIn(tester, cards);
    await completeProfileSetup(tester, name: '테스터');
    await _tourToCard(tester);
    await tester.tap(find.text('다음'));
    await _look(tester);
    await tester.tap(find.text('건너뛰기'));
    await _look(tester);
    expect(_dim, findsNothing);
    expect(_router(tester).currentRoute, AppRoute.onboardingResult);
    expect(find.text('첫 번째 기록 완료!'), findsNothing);
  });

  testWidgets('a card brought from the web is opened, kept by a new account '
      'and toured as one made in the app', (tester) async {
    useTestViewport(tester);
    final social = newAuthGateway();
    final cards = _Cards(view: _wholeCard);
    await tester.pumpWidget(
      App(
        socialAuthGateway: social,
        accountCompletionGateway: FakeAccountCompletionGateway(),
        tasteCardGateway: cards,
        tasteFitGateway: _Fit(),
        cardCountLoader: () async => 1,
        installReferrer: () async => TasteCardClaimLink.build(
          'https://soolgyul.com',
          _ticketOf(_wholeCard),
        ).fragment,
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        catalogSearchGateway: const TestCatalogGateway(),
      ),
    );
    await tester.pump();
    social.emit(SocialAuthSessionEvent.noSession);
    await tester.pumpAndSettle();
    await tester.tap(find.text('맞는 술 보기'));
    await tester.pumpAndSettle();
    expect(find.text('찾은 와인'), findsOneWidget);
    await _logIn(tester, cards);
    await completeProfileSetup(tester, name: '테스터');
    expect(cards.created, isEmpty);
    expect(cards.converted.single.conversionToken, 'ticket');
    expect(_router(tester).stack, <AppRoute>[AppRoute.home]);
    await _look(tester);
    expect(find.text('1/7'), findsOneWidget);
  });

  testWidgets('건너뛰기 and the phone\'s back end the tour where it stands, and it '
      'does not come again', (tester) async {
    final (_, cards) = await _recordFirst(tester);
    await _logIn(tester, cards);
    await completeProfileSetup(tester, name: '테스터');
    await _look(tester);
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey<String>('home-search-bar'))),
    );
    await _look(tester);
    await tester.tap(_tourAction);
    await _look(tester);
    expect(_dim, findsNothing);
    expect(_router(tester).currentRoute, AppRoute.tasteFitSearch);
    _router(tester).pop();
    await _look(tester);
    expect(_dim, findsNothing);
  });

  testWidgets('a member who joined before logs in with the card: it is kept '
      'and shown over home, with no tour', (tester) async {
    final (_, cards) = await _recordFirst(tester, account: readyAccountStatus);
    await _logIn(tester, cards);
    expect(cards.converted, hasLength(1));
    expect(_router(tester).stack, <AppRoute>[
      AppRoute.home,
      AppRoute.onboardingResult,
    ]);
    expect(find.text('카드 저장하기'), findsNothing);
    await _look(tester);
    expect(_dim, findsNothing);
  });
}
