import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/presentation/found_drinks_screen.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/design_taste_card.dart';
import '../support/fake_search.dart';
import '../support/test_catalog.dart';

// The app's first visit: a record without a login, what it found, its card,
// the sign-up that keeps it, and the tour of home.

const _resultId = '20000000-0000-4000-8000-000000000001';

class _Cards implements TasteCardGateway {
  bool signedIn = false;
  bool refuseConversion = false;
  final created = <CreateTasteCardResultRequest>[];
  final converted = <AnonymousTasteCardConversionRequest>[];
  final opened = <String>[];

  TasteCardResult _card(TasteCardOwnership ownership) => TasteCardResult(
    resultId: _resultId,
    snapshotRef: designTasteCard.snapshotRef,
    ownership: ownership,
    viewData: designTasteCard,
    pendingConversion: ownership == TasteCardOwnership.saved
        ? null
        : TasteCardPendingConversion(
            anonymousSessionId: 'visitor',
            resultId: _resultId,
            snapshotRef: designTasteCard.snapshotRef,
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
}) async {
  useTestViewport(tester);
  final social = newAuthGateway();
  final cards = _Cards();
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
  await tester.tap(find.text('내 한잔 카드 열어 보기'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('카드 저장하기'));
  await tester.pumpAndSettle();
  cards.signedIn = true;
  await tester.tap(find.byKey(const ValueKey<String>('kakao-login-button')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a visitor records without a login; back goes from the card to '
      'what was found and no further', (tester) async {
    final (_, cards) = await _recordFirst(tester);
    expect(cards.created.single.anonymousSessionId, isNotNull);
    expect(find.byTooltip('이전 화면으로 이동'), findsNothing);

    await tester.tap(find.text('내 한잔 카드 열어 보기'));
    await tester.pumpAndSettle();
    expect(find.text('첫 한잔 카드가 도착했어요'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FoundDrinksScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FoundDrinksScreen), findsOneWidget);
    expect(_router(tester).currentRoute, AppRoute.onboardingResult);
  });

  testWidgets('카드 저장하기 leads through the sign-up to home, whose tour shows '
      'the search, a face, the verdict and the first card', (tester) async {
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
    expect(find.text('1/4'), findsOneWidget);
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
    expect(find.text('2/4'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('찾은 와인')));
    await _look(tester);
    expect(_router(tester).currentRoute, AppRoute.tasteFitDetail);
    expect(find.text('3/4'), findsOneWidget);
    await tester.tap(find.text('다음'));
    await _look(tester);
    expect(_router(tester).currentRoute, AppRoute.home);
    expect(find.text('4/4'), findsOneWidget);
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey<String>('home-record-chip'))),
    );
    await _look(tester);
    expect(cards.opened, <String>[_resultId]);
    expect(find.byType(TasteCardScreen), findsOneWidget);
    expect(_dim, findsNothing);
    expect(tester.takeException(), isNull);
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
