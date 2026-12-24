import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/core/errors/error_report.dart';
import 'package:soolgyul/src/features/auth/data/social_auth_service.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_card/data/claim_link.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/design_taste_card.dart';
import '../support/fake_search.dart';
import '../support/memory_saved_views.dart';
import '../support/taste_card_envelopes.dart';
import '../support/tasting_notes.dart';
import '../support/card_menu.dart';

// A record being answered is kept on the phone: the phone closing the app
// meanwhile loses nothing, and home offers to go on with it.

const _wine = CatalogDrink(
  id: '11111111-1111-4111-8111-111111111111',
  displayName: '연결 테스트 와인',
  category: DrinkCategory.redWine,
);

const _ticket = TasteCardPendingConversion(
  anonymousSessionId: 'anonymous-session-web',
  resultId: '20000000-0000-4000-8000-000000000009',
  snapshotRef: 'snapshot-web',
  conversionToken: 'opaque-token',
);

/// A card with a 테이스팅 노트, which its owner may write on.
TasteCardResult _cardWithNote() {
  final envelope = validEnvelope();
  viewOf(envelope)['note'] = gaugeNoteJson();
  return TasteCardResult(
    resultId: '20000000-0000-4000-8000-000000000001',
    recordId: '30000000-0000-4000-8000-000000000001',
    snapshotRef: 'snapshot-made',
    ownership: TasteCardOwnership.saved,
    viewData: readCard(envelope).viewData,
  );
}

class _Notes extends FakeTastingNotes {}

/// Makes cards for a member; [failing] refuses them.
class _Cards implements TasteCardGateway {
  bool failing = false;

  /// The card made; a card without a note by default.
  TasteCardResult? made;
  final requests = <CreateTasteCardResultRequest>[];
  final conversions = <AnonymousTasteCardConversionRequest>[];

  /// Holds the answer to the next card until completed.
  Completer<void>? hold;

  @override
  bool get isAuthenticated => true;

  @override
  Future<TasteCardCreateOutcome> create(
    CreateTasteCardResultRequest request,
  ) async {
    requests.add(request);
    await hold?.future;
    if (failing) {
      throw const TasteCardGatewayException(TasteCardGatewayOperation.create);
    }
    return TasteCardFinalOutcome(
      made ??
          TasteCardResult(
            resultId: '20000000-0000-4000-8000-000000000001',
            recordId: '30000000-0000-4000-8000-000000000001',
            snapshotRef: 'snapshot-made',
            ownership: TasteCardOwnership.saved,
            viewData: designTasteCard,
          ),
    );
  }

  @override
  Future<TasteCardResult> convert(
    AnonymousTasteCardConversionRequest request,
  ) async {
    conversions.add(request);
    return TasteCardResult(
      resultId: request.resultId,
      recordId: '30000000-0000-4000-8000-000000000009',
      snapshotRef: _ticket.snapshotRef,
      ownership: TasteCardOwnership.saved,
      viewData: designTasteCard,
    );
  }

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) =>
      throw UnimplementedError();

  @override
  Future<void> deleteOwnedResult(String resultId) => throw UnimplementedError();
}

AppRoute _route(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow))).currentRoute;

/// Opens the app signed in, as after the phone closed it: [phone] is what
/// it kept.
Future<FakeSocialAuthGateway> _open(
  WidgetTester tester, {
  required MemorySavedViews phone,
  required _Cards cards,
  Stream<Uri>? links,
  int cardCount = 1,
}) async {
  useTestViewport(tester);
  final auth = newAuthGateway();
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    App(
      socialAuthGateway: auth,
      accountCompletionGateway: FakeAccountCompletionGateway(
        status: readyAccountStatus,
      ),
      cardCountLoader: () async => cardCount,
      savedViews: phone,
      catalogSearchGateway: FakeCatalog(const <CatalogDrink>[_wine]),
      tasteCardGateway: cards,
      tastingNoteGateway: _Notes(),
      incomingLinks: links,
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
    ),
  );
  await tester.pump();
  auth.emit(SocialAuthSessionEvent.initialSession);
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// 기록하기 on home, then the wine chosen; [first] for a member with no
/// card yet, whose record walks the first record's pages.
Future<void> _startRecord(WidgetTester tester, {bool first = false}) async {
  await _tap(tester, find.byKey(const ValueKey<String>('home-record-chip')));
  expect(
    _route(tester),
    first ? AppRoute.onboardingSearch : AppRoute.recordSearch,
  );
  await tester.enterText(find.byType(TextField), '연결 테스트');
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await _tap(tester, find.text('연결 테스트 와인'));
  await _tap(tester, find.text('네, 맞아요'));
  expect(
    _route(tester),
    first ? AppRoute.onboardingQuestions : AppRoute.recordQuestions,
  );
}

/// 재음용 의사, then the nose: cherry.
Future<void> _answerTwoPages(WidgetTester tester) async {
  await tapSensoryOption(tester, 'revisit:wantAgain');
  await tapSensoryOption(tester, 'sensory-next');
  await tapSensoryOption(tester, 'aroma:nose:cherry');
  await tapSensoryOption(tester, 'sensory-next');
  expect(find.byKey(const ValueKey('sensory-step:palate')), findsOneWidget);
}

/// From the palate on: a step on the sweetness, the finish's page as it
/// stands, then the review and 저장. [settle] false leaves the card being
/// made on screen.
Future<void> _finish(WidgetTester tester, {bool settle = true}) async {
  await tapSensoryOption(tester, 'gauge:sweetness:2');
  await tapSensoryOption(tester, 'sensory-next');
  expect(find.byKey(const ValueKey('sensory-step:finish')), findsOneWidget);
  await tapSensoryOption(tester, 'sensory-next');
  if (settle) return tapSensoryOption(tester, 'sensory-next');
  await tester.tap(find.byKey(const ValueKey('sensory-next')));
  await tester.pump();
  await tester.pump();
}

const _offer = '작성하던 기록이 있어요.\n이어서 할까요?';

void main() {
  testWidgets('answers kept on the phone come back where they were left, '
      'after the app was closed', (tester) async {
    final phone = MemorySavedViews();
    final cards = _Cards();
    await _open(tester, phone: phone, cards: cards);
    expect(find.text(_offer), findsNothing);
    await _startRecord(tester);
    await _answerTwoPages(tester);
    expect(phone.copies['member-a'], contains('record_draft'));

    // The phone closes the app; it opens again on home.
    await _open(tester, phone: phone, cards: cards);
    expect(_route(tester), AppRoute.home);
    expect(find.text(_offer), findsOneWidget);
    await _tap(tester, find.text('이어서 하기'));

    expect(_route(tester), AppRoute.recordQuestions);
    expect(find.byKey(const ValueKey('sensory-step:palate')), findsOneWidget);
    // Back leads through the answers as they were.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sensory-step:nose')), findsOneWidget);
    await tapSensoryOption(tester, 'sensory-next');
    await _finish(tester);

    expect(cards.requests, hasLength(1));
    final sent = cards.requests.single.answers.expand(
      (answer) => answer.selectedOptionKeys,
    );
    expect(sent, containsAll(<String>['revisit:wantAgain']));
    expect(sent.any((key) => key.startsWith('aroma:nose:cherry')), isTrue);
    expect(sent.any((key) => key.startsWith('level:sweetness:2')), isTrue);
    // The card made, nothing is kept.
    await tester.pumpAndSettle();
    expect(phone.copies['member-a'], isNot(contains('record_draft')));
  });

  testWidgets('a member\'s first record is kept and comes back on the '
      'first record\'s pages', (tester) async {
    final phone = MemorySavedViews();
    final cards = _Cards();
    await _open(tester, phone: phone, cards: cards, cardCount: 0);
    await _startRecord(tester, first: true);
    await _answerTwoPages(tester);

    await _open(tester, phone: phone, cards: cards, cardCount: 0);
    await _tap(tester, find.text('이어서 하기'));
    expect(_route(tester), AppRoute.onboardingQuestions);
    expect(find.byKey(const ValueKey('sensory-step:palate')), findsOneWidget);
    await _finish(tester);
    expect(cards.requests, hasLength(1));
    expect(phone.copies['member-a'], isNot(contains('record_draft')));
  });

  testWidgets('a send that failed comes back on its failure, and 다시 시도 '
      'sends it under the same key', (tester) async {
    addTearDown(captureErrorReports((_, _, _) {}));
    final phone = MemorySavedViews();
    final cards = _Cards()..failing = true;
    await _open(tester, phone: phone, cards: cards);
    await _startRecord(tester);
    await _answerTwoPages(tester);
    await _finish(tester);
    expect(find.text('한잔 카드를 완성하지 못했어요'), findsOneWidget);
    final key = cards.requests.single.idempotencyKey;

    await _open(tester, phone: phone, cards: cards);
    await _tap(tester, find.text('이어서 하기'));
    expect(_route(tester), AppRoute.onboardingResult);
    expect(find.text('한잔 카드를 완성하지 못했어요'), findsOneWidget);

    cards.failing = false;
    await _tap(tester, find.byKey(const ValueKey('taste-card-retry')));
    expect(cards.requests, hasLength(2));
    expect(cards.requests.last.idempotencyKey, key);
    expect(
      cards.requests.last.answers.map((answer) => answer.toJson()),
      cards.requests.first.answers.map((answer) => answer.toJson()),
    );
    expect(phone.copies['member-a'], isNot(contains('record_draft')));
  });

  testWidgets('answers on their way as the app closed go again at once, '
      'under the same key', (tester) async {
    final phone = MemorySavedViews();
    final cards = _Cards()..hold = Completer<void>();
    await _open(tester, phone: phone, cards: cards);
    await _startRecord(tester);
    await _answerTwoPages(tester);
    await _finish(tester, settle: false);
    expect(cards.requests, hasLength(1));

    cards.hold = null;
    await _open(tester, phone: phone, cards: cards);
    await _tap(tester, find.text('이어서 하기'));
    expect(cards.requests, hasLength(2));
    expect(
      cards.requests.last.idempotencyKey,
      cards.requests.first.idempotencyKey,
    );
    expect(_route(tester), AppRoute.onboardingResult);
    expect(phone.copies['member-a'], isNot(contains('record_draft')));
  });

  testWidgets('지우기 gives the kept record up, and so does backing out of '
      'the drink search', (tester) async {
    final phone = MemorySavedViews();
    final cards = _Cards();
    await _open(tester, phone: phone, cards: cards);
    await _startRecord(tester);
    await _answerTwoPages(tester);

    await _open(tester, phone: phone, cards: cards);
    await _tap(tester, find.text('지우기'));
    expect(_route(tester), AppRoute.home);
    expect(phone.copies['member-a'], isNot(contains('record_draft')));

    await _startRecord(tester);
    expect(phone.copies['member-a'], contains('record_draft'));
    // Back through the questions and the wine asked about, and out of the
    // search, to home.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_route(tester), AppRoute.recordSearch);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_route(tester), AppRoute.recordSearch);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_route(tester), AppRoute.home);
    expect(phone.copies['member-a'], isNot(contains('record_draft')));
  });

  testWidgets('another account does not see the record, and signing out '
      'forgets it', (tester) async {
    final phone = MemorySavedViews();
    final cards = _Cards();
    await _open(tester, phone: phone, cards: cards);
    await _startRecord(tester);
    await _answerTwoPages(tester);

    phone.account = 'member-b';
    await _open(tester, phone: phone, cards: cards);
    expect(find.text(_offer), findsNothing);

    phone.account = 'member-a';
    final auth = await _open(tester, phone: phone, cards: cards);
    expect(find.text(_offer), findsOneWidget);
    await _tap(tester, find.text('이어서 하기'));
    auth.emit(SocialAuthSessionEvent.signedOut);
    await tester.pumpAndSettle();
    expect(phone.copies, isEmpty);
  });

  testWidgets('a web card arriving over the questions asks first: 계속 작성 '
      'leaves the link, 카드 보기 opens the card and home offers the record '
      'again', (tester) async {
    final links = StreamController<Uri>.broadcast();
    addTearDown(links.close);
    final phone = MemorySavedViews();
    final cards = _Cards();
    await _open(tester, phone: phone, cards: cards, links: links.stream);
    await _startRecord(tester);
    await _answerTwoPages(tester);

    links.add(TasteCardClaimLink.build('https://soolgyul.com', _ticket));
    await tester.pumpAndSettle();
    expect(find.text('작성 중인 기록이 있어요.\n카드를 먼저 볼까요?'), findsOneWidget);
    await _tap(tester, find.text('계속 작성'));
    expect(cards.conversions, isEmpty);
    expect(_route(tester), AppRoute.recordQuestions);
    expect(find.byKey(const ValueKey('sensory-step:palate')), findsOneWidget);

    links.add(TasteCardClaimLink.build('https://soolgyul.com', _ticket));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('카드 보기'));
    expect(cards.conversions, hasLength(1));
    expect(_route(tester), AppRoute.onboardingResult);
    expect(
      AppRouterScope.of(tester.element(find.byType(AppFlow))).stack,
      <AppRoute>[AppRoute.home, AppRoute.onboardingResult],
    );

    await _tap(tester, find.byKey(const ValueKey('app-top-bar-close')));
    expect(_route(tester), AppRoute.home);
    expect(find.text(_offer), findsOneWidget);
    await _tap(tester, find.text('이어서 하기'));
    expect(_route(tester), AppRoute.recordQuestions);
    expect(find.byKey(const ValueKey('sensory-step:palate')), findsOneWidget);
  });

  testWidgets('a web card arriving over a note with changes asks first too; '
      'the changes wait for the note to be written again', (tester) async {
    final links = StreamController<Uri>.broadcast();
    addTearDown(links.close);
    final phone = MemorySavedViews();
    final cards = _Cards()..made = _cardWithNote();
    await _open(tester, phone: phone, cards: cards, links: links.stream);
    await _startRecord(tester);
    await _answerTwoPages(tester);
    await _finish(tester);
    expect(_route(tester), AppRoute.onboardingResult);
    await chooseCardAction(tester, '수정');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('taste-card-note-pairing')),
        matching: find.byType(EditableText),
      ),
      '치즈',
    );
    await tester.pump();
    final notes = phone.copies['member-a']!.keys.where(
      (name) => name.startsWith('note_draft-'),
    );
    expect(notes, hasLength(1));

    links.add(TasteCardClaimLink.build('https://soolgyul.com', _ticket));
    await tester.pumpAndSettle();
    expect(find.text('작성 중인 기록이 있어요.\n카드를 먼저 볼까요?'), findsOneWidget);
    await _tap(tester, find.text('카드 보기'));
    expect(cards.conversions, hasLength(1));
    expect(phone.copies['member-a'], contains(notes.single));
  });
}
