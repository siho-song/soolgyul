import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/app/state/visitor_keep.dart';
import 'package:soolgyul/src/core/sensory/sensory_question_flow.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/features/taste_card/presentation/web_found_drinks_screen.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';
import '../support/memory_browser_keep.dart';
import '../support/taste_card_envelopes.dart';
import '../support/test_catalog.dart';

// A web visitor's answers and card stay in their browser: a refresh, or the
// tab closed and opened again, goes on from where they were.

const _resultId = '20000000-0000-4000-8000-000000000002';

/// The card as the server sends a visitor: no account's yet, with the
/// ticket that takes it into the app.
Map<String, Object?> _visitorEnvelope() => <String, Object?>{
  ...validEnvelope(),
  'record_id': null,
  'ownership_state': 'anonymous',
  'conversion': <String, Object?>{
    'anonymous_session_id': 'anonymous-session-web',
    'conversion_token': 'opaque-token',
  },
};

class _Cards implements TasteCardGateway {
  final List<CreateTasteCardResultRequest> createRequests =
      <CreateTasteCardResultRequest>[];

  /// While true, a card asked for never arrives: the page is loaded anew
  /// while the server is still making it.
  bool holdCards = false;

  @override
  bool get isAuthenticated => false;

  @override
  Future<TasteCardCreateOutcome> create(
    CreateTasteCardResultRequest request,
  ) async {
    createRequests.add(request);
    if (holdCards) return Completer<TasteCardCreateOutcome>().future;
    return readOutcome(<String, Object?>{
      'state': 'final',
      'result': _visitorEnvelope(),
    });
  }

  @override
  Future<TasteCardResult> convert(
    AnonymousTasteCardConversionRequest request,
  ) => throw UnimplementedError('the web claims nothing');

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) =>
      throw UnimplementedError('the web opens no saved card');

  @override
  Future<void> deleteOwnedResult(String resultId) =>
      throw UnimplementedError('the web deletes no card');
}

/// What a card request sends, by the contract's names.
Map<String, Object?> _sent(
  CreateTasteCardResultRequest request,
) => <String, Object?>{
  'idempotency_key': request.idempotencyKey,
  'anonymous_session_id': request.anonymousSessionId,
  'answers': <Object?>[for (final answer in request.answers) answer.toJson()],
};

AppRouter _router(WidgetTester tester) =>
    AppRouterScope.of(tester.element(find.byType(AppFlow)));

/// Loads the web page, anew each time: what is on screen is gone, and only
/// what [keep] holds is left.
Future<void> _loadPage(
  WidgetTester tester,
  MemoryBrowserKeep keep,
  _Cards cards,
) async {
  useTestViewport(tester);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    App(
      isWeb: true,
      browserKeep: keep,
      tasteCardGateway: cards,
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      catalogSearchGateway: const TestCatalogGateway(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pickDrink(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField), '테스트 드라이');
  await pumpCatalogSearch(tester);
  await tester.tap(find.text('테스트 드라이 화이트 와인'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('네, 맞아요'));
  await tester.pumpAndSettle();
}

/// Answers as little as a record takes and presses 저장; the page then
/// waits, its spinner turning, for a card that does not come.
Future<void> _sendWhileTheCardIsMade(WidgetTester tester) async {
  await tapSensoryOption(tester, 'revisit:wouldAcceptAgain');
  await tapSensoryOption(tester, 'sensory-next');
  await tapSensoryOption(tester, 'nose:unsure');
  await tapSensoryOption(tester, 'sensory-next');
  await tapSensoryOption(tester, 'gauge:finish_length:3');
  await tapSensoryOption(tester, 'sensory-next');
  final save = find.byKey(const ValueKey('sensory-next'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  expect(find.byType(TasteCardStatusScreen), findsOneWidget);
}

final _reopen = find.byKey(
  const ValueKey<String>('onboarding-welcome-reopen-card'),
);

void main() {
  test('a click retry is tied to the original ticket and expires with it', () {
    var now = DateTime.utc(2026, 12, 27);
    final browser = MemoryBrowserKeep();
    VisitorKeep load() => VisitorKeep(browser, now: () => now);
    load()
      ..keepCard(_visitorEnvelope())
      ..rememberClick(_resultId);
    expect(load().pendingClick()?.resultId, _resultId);
    load().clearClick('old');
    expect(load().pendingClick()?.resultId, _resultId);
    load().keepCard(_visitorEnvelope());
    expect(load().pendingClick(), isNull);
    load().rememberClick(_resultId);
    now = now.add(VisitorKeep.cardKeptFor);
    expect(load().pendingClick(), isNull);
    expect(browser.values, isEmpty);
  });
  testWidgets('a refresh while answering goes on from the same question with '
      'the same answers, and they are forgotten once the card is made', (
    tester,
  ) async {
    final keep = MemoryBrowserKeep();
    final cards = _Cards();
    await _loadPage(tester, keep, cards);
    await startOnboarding(tester);
    await _pickDrink(tester);
    await tapSensoryOption(tester, 'revisit:wantAgain');
    await tapSensoryOption(tester, 'sensory-next');
    await tapSensoryOption(tester, 'aroma:nose:cherry');

    await _loadPage(tester, keep, cards);

    expect(_router(tester).stack, <AppRoute>[
      AppRoute.onboardingWelcome,
      AppRoute.onboardingSearch,
      AppRoute.onboardingQuestions,
    ]);
    expect(find.byKey(const ValueKey('sensory-step:nose')), findsOneWidget);
    await tapSensoryOption(tester, 'sensory-next');
    await tapSensoryOption(tester, 'sensory-next');
    await tapSensoryOption(tester, 'sensory-next');
    await tapSensoryOption(tester, 'sensory-next');

    expect(find.byType(WebFoundDrinksScreen), findsOneWidget);
    final sent = _sent(cards.createRequests.single);
    expect(sent['answers'].toString(), contains('revisit:wantAgain'));
    expect(sent['answers'].toString(), contains('cherry'));
    expect(keep.values.containsKey('answers'), isFalse);
    expect(keep.values.containsKey('card'), isTrue);
  });

  testWidgets('a refresh while the card is being made sends the answers '
      'again under the same key and session, so the card already made comes '
      'back and no second is counted; the key goes with the answers', (
    tester,
  ) async {
    final keep = MemoryBrowserKeep();
    final cards = _Cards()..holdCards = true;
    await _loadPage(tester, keep, cards);
    await startOnboarding(tester);
    await _pickDrink(tester);
    await _sendWhileTheCardIsMade(tester);
    expect(cards.createRequests, hasLength(1));
    final first = _sent(cards.createRequests.single);
    expect(keep.values['answers'], contains(first['idempotency_key']));

    cards.holdCards = false;
    await _loadPage(tester, keep, cards);
    expect(_router(tester).currentRoute, AppRoute.onboardingQuestions);
    expect(find.byKey(const ValueKey('sensory-step:review')), findsOneWidget);
    await tapSensoryOption(tester, 'sensory-next');

    expect(find.byType(WebFoundDrinksScreen), findsOneWidget);
    final again = _sent(cards.createRequests.last);
    expect(cards.createRequests, hasLength(2));
    expect(again['idempotency_key'], first['idempotency_key']);
    expect(again['anonymous_session_id'], first['anonymous_session_id']);
    expect(jsonEncode(again['answers']), jsonEncode(first['answers']));
    expect(keep.values.containsKey('answers'), isFalse);
  });

  testWidgets('answers changed after a refresh go under a new key', (
    tester,
  ) async {
    final keep = MemoryBrowserKeep();
    final cards = _Cards()..holdCards = true;
    await _loadPage(tester, keep, cards);
    await startOnboarding(tester);
    await _pickDrink(tester);
    await _sendWhileTheCardIsMade(tester);
    final first = _sent(cards.createRequests.single);

    cards.holdCards = false;
    await _loadPage(tester, keep, cards);
    // A chip of the review turned to the burden look changes the answers.
    final chip = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('review:'),
    );
    await tester.ensureVisible(chip.first);
    await tester.tap(chip.first);
    await tester.pumpAndSettle();
    expect(keep.values['answers'], isNot(contains(first['idempotency_key'])));
    await tapSensoryOption(tester, 'sensory-next');

    expect(find.byType(WebFoundDrinksScreen), findsOneWidget);
    expect(
      _sent(cards.createRequests.last)['idempotency_key'],
      isNot(first['idempotency_key']),
    );
  });

  testWidgets('a refresh on the drink search, come back from the questions, '
      'stays there with the drink; back to the intro leaves nothing to go on '
      'from', (tester) async {
    final keep = MemoryBrowserKeep();
    final cards = _Cards();
    await _loadPage(tester, keep, cards);
    await startOnboarding(tester);
    await _pickDrink(tester);
    expect(keep.values.containsKey('answers'), isTrue);

    _router(tester).pop();
    await tester.pumpAndSettle();
    await _loadPage(tester, keep, cards);
    expect(_router(tester).stack, <AppRoute>[
      AppRoute.onboardingWelcome,
      AppRoute.onboardingSearch,
    ]);
    expect(find.text('테스트 드라이 화이트 와인'), findsWidgets);

    _router(tester).pop();
    await tester.pumpAndSettle();
    expect(_router(tester).currentRoute, AppRoute.onboardingWelcome);
    expect(keep.values.containsKey('answers'), isFalse);

    await _loadPage(tester, keep, cards);
    expect(_router(tester).stack, <AppRoute>[AppRoute.onboardingWelcome]);
  });

  testWidgets('a refresh on the card shows it again without making another; '
      'back leads to the intro, which opens it again', (tester) async {
    final keep = MemoryBrowserKeep();
    final cards = _Cards();
    await _loadPage(tester, keep, cards);
    await startOnboarding(tester);
    await _pickDrink(tester);
    await tapSensoryOption(tester, 'revisit:wouldAcceptAgain');
    await tapSensoryOption(tester, 'sensory-next');
    await completeSensoryQuestionsWithOneAnswer(tester);
    expect(find.byType(WebFoundDrinksScreen), findsOneWidget);
    expect(cards.createRequests, hasLength(1));

    await _loadPage(tester, keep, cards);

    expect(_router(tester).stack, <AppRoute>[
      AppRoute.onboardingWelcome,
      AppRoute.onboardingResult,
    ]);
    expect(find.byType(WebFoundDrinksScreen), findsOneWidget);
    expect(cards.createRequests, hasLength(1));
    // The way into the app goes on: the card still holds its ticket.
    expect(find.text('앱에서 계속 찾아보기'), findsOneWidget);

    _router(tester).pop();
    await tester.pumpAndSettle();
    expect(_router(tester).currentRoute, AppRoute.onboardingWelcome);
    expect(_reopen, findsOneWidget);
    expect(find.text('방금 본 결과 다시 보기'), findsOneWidget);

    // On the intro a refresh stays on the intro.
    await _loadPage(tester, keep, cards);
    expect(_router(tester).stack, <AppRoute>[AppRoute.onboardingWelcome]);

    await tester.ensureVisible(_reopen);
    await tester.tap(_reopen);
    await tester.pumpAndSettle();
    expect(_router(tester).currentRoute, AppRoute.onboardingResult);
    expect(find.byType(WebFoundDrinksScreen), findsOneWidget);
    expect(cards.createRequests, hasLength(1));
  });

  testWidgets('a card made more than a day ago is not shown again', (
    tester,
  ) async {
    final keep = MemoryBrowserKeep();
    VisitorKeep(
      keep,
      now: () => DateTime.now().subtract(const Duration(hours: 25)),
    ).keepCard(_visitorEnvelope());

    await _loadPage(tester, keep, _Cards());

    expect(_router(tester).stack, <AppRoute>[AppRoute.onboardingWelcome]);
    expect(_reopen, findsNothing);
  });

  testWidgets('the phone app starts as always, whatever a browser keeps', (
    tester,
  ) async {
    final keep = MemoryBrowserKeep();
    VisitorKeep(keep).keepCard(_visitorEnvelope());
    useTestViewport(tester);
    await tester.pumpWidget(
      App(
        isWeb: false,
        browserKeep: keep,
        sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      ),
    );
    await tester.pump();
    expect(_router(tester).currentRoute, isNot(AppRoute.onboardingResult));
    expect(find.byType(TasteCardScreen), findsNothing);
  });

  group('visitor keep', () {
    test('the browser keeps its search assignment across reloads', () {
      final keep = MemoryBrowserKeep();
      final group = VisitorKeep(keep).withSearch;
      expect(keep.read("ranking_search_v1"), group);
      expect(VisitorKeep(keep).withSearch, group);
    });

    final made = DateTime.utc(2026, 12, 1, 9);
    const drink = CatalogDrink(
      id: 'drink-1',
      displayName: '테스트 드라이 화이트 와인',
      category: DrinkCategory.whiteWine,
      styleKey: 'white_wine',
      abvPercent: 12.5,
    );

    test('keeps the card for a day from its making, with its ticket', () {
      final keep = MemoryBrowserKeep();
      var now = made;
      final visitor = VisitorKeep(keep, now: () => now)
        ..keepCard(_visitorEnvelope())
        ..markOpenedApp();

      now = made.add(const Duration(hours: 23, minutes: 59));
      expect(VisitorKeep(keep, now: () => now).openedApp, isTrue);
      final resumed = visitor.resume();
      expect(resumed, isA<ResumeCard>());
      final card = (resumed! as ResumeCard).card;
      expect(card.resultId, _resultId);
      expect(card.pendingConversion?.conversionToken, 'opaque-token');

      now = made.add(const Duration(hours: 24));
      expect(visitor.openedApp, isFalse);
      expect(visitor.hasCard, isFalse);
      expect(visitor.resume(), isNull);
      expect(keep.values, isEmpty);
    });

    test('a new card starts without a previous store visit', () {
      final visitor = VisitorKeep(MemoryBrowserKeep(), now: () => made)
        ..keepCard(_visitorEnvelope())
        ..markOpenedApp();
      expect(visitor.openedApp, isTrue);
      visitor.keepCard(_visitorEnvelope());
      expect(visitor.openedApp, isFalse);
    });

    test('answers being given come before the card, and read back as kept', () {
      final keep = MemoryBrowserKeep();
      final visitor = VisitorKeep(keep, now: () => made)
        ..keepCard(_visitorEnvelope())
        ..keepAnswers(
          const KeptAnswers(
            drink: drink,
            onQuestions: true,
            answers: <String>['revisit:wantAgain'],
            page: SensoryPage.nose,
            look: <String, String>{'appearance': 'straw'},
            idempotencyKey: 'key-1',
            anonymousSessionId: 'session-1',
          ),
        );

      final resumed = visitor.resume()! as ResumeAnswers;
      expect(resumed.stack.last, AppRoute.onboardingQuestions);
      expect(resumed.kept.drink.id, 'drink-1');
      expect(resumed.kept.drink.category, DrinkCategory.whiteWine);
      expect(resumed.kept.drink.abvPercent, 12.5);
      expect(resumed.kept.answers, <String>['revisit:wantAgain']);
      expect(resumed.kept.page, SensoryPage.nose);
      expect(resumed.kept.look, <String, String>{'appearance': 'straw'});
      expect(resumed.kept.idempotencyKey, 'key-1');
      expect(resumed.kept.anonymousSessionId, 'session-1');
    });

    test('what cannot be read is forgotten', () {
      final keep = MemoryBrowserKeep()
        ..write('answers', <String, Object?>{'drink': 'nothing'});
      expect(VisitorKeep(keep).resume(), isNull);
      expect(keep.values, isEmpty);
    });
  });
}
