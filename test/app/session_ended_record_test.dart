import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/errors/error_report.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/design_taste_card.dart';
import '../support/memory_saved_views.dart';
import '../support/test_catalog.dart';

// A member whose login ended before a record was saved logs in again and
// comes back to the record, its answers as they were left.

/// Refuses the first record as a server refuses a login it no longer
/// accepts; makes the card of every record after it.
class _Cards implements TasteCardGateway {
  final requests = <CreateTasteCardResultRequest>[];

  @override
  bool get isAuthenticated => true;

  @override
  Future<TasteCardCreateOutcome> create(
    CreateTasteCardResultRequest request,
  ) async {
    requests.add(request);
    if (requests.length == 1) {
      throw const TasteCardGatewayException(
        TasteCardGatewayOperation.create,
        code: 'authorization_rejected',
      );
    }
    return TasteCardFinalOutcome(
      TasteCardResult(
        resultId: '20000000-0000-4000-8000-000000000001',
        recordId: '30000000-0000-4000-8000-000000000001',
        snapshotRef: designTasteCard.snapshotRef,
        ownership: TasteCardOwnership.saved,
        viewData: designTasteCard,
      ),
    );
  }

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) =>
      throw UnimplementedError();

  @override
  Future<void> deleteOwnedResult(String resultId) async {}

  @override
  Future<TasteCardResult> convert(AnonymousTasteCardConversionRequest r) =>
      throw UnimplementedError();
}

AppRoute _route(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute;

/// Opens the app signed in as [auth]'s account and answers a record whose
/// save finds the login ended; ends on the login screen.
Future<void> _recordUntilLoginEnded(
  WidgetTester tester,
  FakeSocialAuthGateway auth,
  _Cards cards,
  MemorySavedViews phone,
) async {
  await tester.pumpWidget(
    App(
      socialAuthGateway: auth,
      savedViews: phone,
      accountCompletionGateway: FakeAccountCompletionGateway(
        status: readyAccountStatus,
      ),
      catalogSearchGateway: const TestCatalogGateway(),
      tasteCardGateway: cards,
      cardCountLoader: () async => 2,
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
    ),
  );
  await tester.pump();
  auth.emit(SocialAuthSessionEvent.initialSession);
  await tester.pumpAndSettle();
  expect(_route(tester), AppRoute.home);

  await tester.tap(find.byKey(const ValueKey<String>('home-record-chip')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), '테스트 드라이');
  await pumpCatalogSearch(tester);
  await tester.tap(find.text('테스트 드라이 화이트 와인'));
  await tester.pump();
  await tester.ensureVisible(find.text('다음'));
  await tester.tap(find.text('다음'));
  await tester.pumpAndSettle();
  await tapSensoryOption(tester, 'revisit:wantAgain');
  await tapSensoryOption(tester, 'sensory-next');
  await completeSensoryQuestionsWithOneAnswer(tester);
}

FakeSocialAuthGateway _memberA() => newAuthGateway()
  ..signedInProvider = SocialAuthProvider.google
  ..signedInAccountId = 'member-a';

void main() {
  testWidgets('a record saved after the login ended asks for the login, not '
      'the visitors\' limit, and comes back to its answers after it', (
    tester,
  ) async {
    addTearDown(captureErrorReports((_, _, _) {}));
    useTestViewport(tester);
    final auth = _memberA();
    final cards = _Cards();
    final phone = MemorySavedViews();
    await _recordUntilLoginEnded(tester, auth, cards, phone);

    expect(cards.requests, hasLength(1));
    expect(find.text('로그인이 풀렸어요. 다시 로그인해 주세요.'), findsOneWidget);
    expect(find.text('지금은 카드를 더 만들 수 없어요'), findsNothing);
    expect(find.text('로그아웃됐어요. 다시 로그인해 주세요.'), findsNothing);
    expect(_route(tester), AppRoute.appLogin);
    expect(auth.signOutRequests, 1);
    // The sign-out forgot what the phone kept.
    phone.account = null;
    expect(phone.copies, isEmpty);
    phone.account = 'member-a';

    await tester.tap(find.byKey(const ValueKey<String>('google-login-button')));
    await tester.pumpAndSettle();

    // Back on the record's last page, over home, the answers kept, and
    // kept on the phone again for the account.
    expect(_route(tester), AppRoute.recordQuestions);
    expect(find.byKey(const ValueKey('sensory-step:review')), findsOneWidget);
    expect(await phone.read('record_draft'), isNotNull);
    // The notice has gone from over the button.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await tapSensoryOption(tester, 'sensory-next');
    expect(cards.requests, hasLength(2));
    expect(
      cards.requests.last.answers.map((answer) => answer.toJson()).toList(),
      cards.requests.first.answers.map((answer) => answer.toJson()).toList(),
    );
    expect(find.byType(TasteCardScreen), findsOneWidget);
    expect(await phone.read('record_draft'), isNull);
  });

  testWidgets('another account logging in after the login ended lands on '
      'home, the record\'s answers dropped', (tester) async {
    addTearDown(captureErrorReports((_, _, _) {}));
    useTestViewport(tester);
    final auth = _memberA();
    final cards = _Cards();
    final phone = MemorySavedViews();
    await _recordUntilLoginEnded(tester, auth, cards, phone);
    expect(_route(tester), AppRoute.appLogin);

    auth.signedInAccountId = 'member-b';
    phone.account = 'member-b';
    await tester.tap(find.byKey(const ValueKey<String>('google-login-button')));
    await tester.pumpAndSettle();

    final router = AppRouterScope.of(tester.element(find.byType(AppFlow)));
    expect(router.stack, const <AppRoute>[AppRoute.home]);
    expect(find.byKey(const ValueKey('sensory-step:review')), findsNothing);
    // Nothing of the record is kept, for either account; home offers none.
    expect(phone.copies['member-a']?['record_draft'], isNull);
    expect(phone.copies['member-b']?['record_draft'], isNull);
    expect(find.text('작성하던 기록이 있어요.\n이어서 할까요?'), findsNothing);

    // The same drink chosen again starts from the first question.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('home-record-chip')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '테스트 드라이');
    await pumpCatalogSearch(tester);
    await tester.tap(find.text('테스트 드라이 화이트 와인'));
    await tester.pump();
    await tester.ensureVisible(find.text('다음'));
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sensory-step:revisit')), findsOneWidget);
    expect(find.byKey(const ValueKey('sensory-step:review')), findsNothing);
    expect(cards.requests, hasLength(1));
  });
}
