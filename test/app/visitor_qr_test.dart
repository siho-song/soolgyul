import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/app/state/visitor_keep.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_card/data/claim_link.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/presentation/web_found_drinks_screen.dart';
import 'package:soolgyul/src/features/taste_card/presentation/widgets/visitor_qr_dialog.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';
import '../support/handoff_analytics.dart';
import '../support/memory_browser_keep.dart';
import '../support/taste_card_envelopes.dart';
import '../support/test_catalog.dart';

Map<String, Object?> _visitorEnvelope() => <String, Object?>{
  ...validEnvelope(),
  'record_id': null,
  'ownership_state': 'anonymous',
  'conversion': <String, Object?>{
    'anonymous_session_id': 'anonymous-session-web',
    'conversion_token': 'opaque-token',
  },
};

class _VisitorCards implements TasteCardGateway, CardHandoffGateway {
  @override
  Future<TasteCardResult> previewVisitorCard(
    TasteCardPendingConversion ticket,
  ) => throw UnimplementedError();
  final events = <(String, bool, String)>[];
  @override
  Future<void> recordHandoff(
    TasteCardPendingConversion ticket, {
    required String platform,
    required bool arrived,
    bool displayed = false,
  }) {
    events.add((platform, arrived, ticket.resultId));
    if (events.length == 1) throw StateError('count failed');
    return Future.value();
  }

  @override
  bool get isAuthenticated => false;
  @override
  Future<TasteCardCreateOutcome> create(
    CreateTasteCardResultRequest request,
  ) async => readOutcome(<String, Object?>{
    'state': 'final',
    'result': _visitorEnvelope(),
  });
  @override
  Future<TasteCardResult> convert(
    AnonymousTasteCardConversionRequest request,
  ) => throw UnimplementedError();
  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) =>
      throw UnimplementedError();
  @override
  Future<void> deleteOwnedResult(String resultId) => throw UnimplementedError();
}

class _Ranking extends FakeTasteFit {
  _Ranking() : super(fitAnswer(const []));
  static const _bands = <PriceBand>[
    PriceBand(key: '3to5', label: '3~5만원'),
    PriceBand(key: 'any', label: '상관없어요'),
  ];
  @override
  Future<VisitorRankingView> visitorRanking({
    required String resultId,
    required String sessionId,
    required String ticket,
    DrinkType? kind,
    String? band,
  }) async => band == null
      ? const VisitorRankingView(
          bands: _bands,
          kind: 'wine',
          openingBand: '3to5',
        )
      : VisitorRankingView(
          bands: _bands,
          band: band,
          rows: <FitListRowView>[
            for (var i = 0; i < 5; i++)
              FitListRowView(
                drink: CatalogDrink(
                  id: 'wine-$i',
                  displayName: '와인 $i',
                  category: DrinkCategory.redWine,
                ),
                verdict: fitVerdict('wine-$i', TasteFitBadge.star),
              ),
          ],
        );
}

Future<void> _openAppFromRanking(
  WidgetTester tester,
  _VisitorCards cards, {
  MemoryBrowserKeep? keep,
  HandoffAnalytics? analytics,
}) async {
  tester.view.physicalSize = defaultAppTestViewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    App(
      isWeb: true,
      analytics: analytics ?? HandoffAnalytics(),
      browserKeep: keep ?? MemoryBrowserKeep(),
      tasteCardGateway: cards,
      tasteFitGateway: _Ranking(),
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      catalogSearchGateway: const TestCatalogGateway(),
    ),
  );
  await startOnboarding(tester);
  await tester.enterText(find.byType(TextFormField), '테스트 드라이');
  await pumpCatalogSearch(tester);
  await tester.tap(find.text('테스트 드라이 화이트 와인'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('네, 맞아요'));
  await tester.pumpAndSettle();
  await tapSensoryOption(tester, 'revisit:wouldAcceptAgain');
  await tapSensoryOption(tester, 'sensory-next');
  await tapSensoryOption(tester, 'nose:unsure');
  await tapSensoryOption(tester, 'sensory-next');
  await tapSensoryOption(tester, 'gauge:finish_length:3');
  await tapSensoryOption(tester, 'sensory-next');
  await tapSensoryOption(tester, 'sensory-next');
  await tester.pumpAndSettle();
  expect(find.byType(WebFoundDrinksScreen), findsOneWidget);

  await tester.tap(find.byKey(const ValueKey<String>('keep-record-button')));
  await tester.pumpAndSettle();
  expect(cards.events, isEmpty);
  await tester.tap(find.byKey(const ValueKey<String>('open-app-button')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('opening the card without rankings counts the handoff', (
    tester,
  ) async {
    final cards = _VisitorCards();
    final keep = MemoryBrowserKeep();
    VisitorKeep(keep).keepCard(_visitorEnvelope());
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => true);
    try {
      await tester.pumpWidget(
        App(
          isWeb: true,
          browserKeep: keep,
          tasteCardGateway: cards,
          sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
        ),
      );
      await tester.pumpAndSettle();
      expect(cards.events, isEmpty);
      await tester.tap(
        find.byKey(const ValueKey<String>('keep-record-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('open-app-button')));
      await tester.pumpAndSettle();
      expect(cards.events, [('android', false, validEnvelope()['result_id'])]);
    } finally {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final (platform, refused) in [
    (TargetPlatform.iOS, false),
    (TargetPlatform.iOS, true),
    (TargetPlatform.android, false),
  ]) {
    testWidgets(
      'ranking tap on $platform (copy refused $refused) sends one click and opens the card even when counting fails',
      (tester) async {
        final cards = _VisitorCards();
        final opened = <String>[];
        final analytics = HandoffAnalytics();
        final copied = <String>[];
        const channel = MethodChannel('plugins.flutter.io/url_launcher');
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied.add(call.arguments['text'] as String);
            if (refused) throw PlatformException(code: 'copy_fail');
          }
          return null;
        });
        messenger.setMockMethodCallHandler(channel, (call) async {
          opened.add(call.arguments['url'] as String);
          return true;
        });
        debugDefaultTargetPlatformOverride = platform;
        try {
          final keep = MemoryBrowserKeep();
          await _openAppFromRanking(
            tester,
            cards,
            keep: keep,
            analytics: analytics,
          );
          expect(cards.events, [
            (platform.name.toLowerCase(), false, validEnvelope()['result_id']),
          ]);
          expect(copied, platform == TargetPlatform.iOS ? opened : <String>[]);
          final uri = Uri.parse(opened.single);
          expect(uri.origin, 'https://soolgyul.com');
          expect(uri.path, '/claim');
          expect(
            Uri.splitQueryString(uri.fragment).keys,
            unorderedEquals(['s', 'r', 'n', 't']),
          );
          final reopen = find.text('설치한 앱에서 이어 보기');
          if (platform == TargetPlatform.iOS) {
            // The sheet closed with the store in front; back from it, the
            // way into the installed app comes up by itself.
            expect(find.text('술결 앱에서 계속하기'), findsNothing);
            tester.binding
              ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
              ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
            await tester.pumpAndSettle();
            expect(reopen, findsOneWidget);
            // Safari may reload the page while the store is in front.
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
            await tester.pumpWidget(
              App(
                isWeb: true,
                analytics: analytics,
                browserKeep: keep,
                tasteCardGateway: cards,
                tasteFitGateway: _Ranking(),
                sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
              ),
            );
            await tester.pumpAndSettle();
            expect(reopen, findsOneWidget);
            await tester.tap(reopen);
            await tester.pumpAndSettle();
            expect(opened, [uri.toString(), uri.toString()]);
            final ticket = TasteCardClaimLink.parse(
              Uri.parse(opened.last),
              baseUrl: 'https://soolgyul.com',
            );
            expect(ticket?.resultId, validEnvelope()['result_id']);
            expect(ticket?.conversionToken, 'opaque-token');
            expect(copied, [uri.toString()]);
            expect(cards.events, hasLength(2));
            expect(cards.events.first, cards.events.last);
          } else {
            expect(reopen, findsNothing);
          }
          expect(analytics.events, [
            if (platform == TargetPlatform.iOS)
              refused ? 'web_ios_copy_failed' : 'web_ios_copy_ok',
          ]);
          expect(analytics.parameters, isEmpty);
          expect(analytics.startTaps, 1);
          expect(analytics.storeTaps, 1);
          expect(tester.takeException(), isNull);
        } finally {
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
          messenger.setMockMethodCallHandler(channel, null);
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  testWidgets('on a computer the web card goes on to a phone by a code of its '
      'own page, with the card\'s ticket', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final cards = _VisitorCards();
    final analytics = HandoffAnalytics();
    await _openAppFromRanking(tester, cards, analytics: analytics);
    expect(analytics.storeTaps, 0);
    expect(cards.events, isEmpty);
    expect(find.text('휴대폰으로 이어 보기'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('visitor-qr-code')),
      findsOneWidget,
    );
    final code = tester.widget<VisitorQrCode>(find.byType(VisitorQrCode));
    final link = TasteCardVisitorLink.parse(code.link)!;
    expect(link.sessionId, 'anonymous-session-web');
    expect(link.resultId, validEnvelope()['result_id']);
    expect(link.token, 'opaque-token');

    await tester.tap(find.byKey(const ValueKey<String>('visitor-qr-close')));
    await tester.pumpAndSettle();
    expect(find.text('휴대폰으로 이어 보기'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  test('the card\'s page link carries the ticket after the # and is read '
      'back only on its own path', () {
    const ticket = TasteCardPendingConversion(
      anonymousSessionId: 'session-1',
      resultId: 'result-1',
      snapshotRef: 'snapshot-1',
      conversionToken: 'token.part.sig',
    );
    final link = TasteCardVisitorLink.build('https://app.soolgyul.com', ticket);
    expect(link.path, '/card');
    expect(link.query, isEmpty);
    expect(link.fragment, contains('t=token.part.sig'));
    expect(link.toString(), isNot(contains('snapshot-1')));
    final read = TasteCardVisitorLink.parse(link)!;
    expect(
      (read.sessionId, read.resultId, read.token),
      ('session-1', 'result-1', 'token.part.sig'),
    );
    expect(TasteCardVisitorLink.parse(link.replace(path: '/claim')), isNull);
    expect(
      TasteCardVisitorLink.parse(Uri.parse('https://app.soolgyul.com/card')),
      isNull,
    );
  });
}
