import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/format/dates.dart';
import 'package:soolgyul/src/widgets/kept_text.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/taste_card/data/claim_link.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_snapshot_view_data.dart';
import 'package:soolgyul/src/widgets/app_chip.dart';
import 'package:soolgyul/src/widgets/app_term_tooltip.dart';
import 'package:soolgyul/src/widgets/text_underline.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import '../support/design_taste_card.dart';
import '../support/fake_search.dart' show fitVerdict;
import '../support/taste_card_envelopes.dart';

void main() {
  testWidgets('opening a saved card does not read as making one', (
    tester,
  ) async {
    Future<void> pump(bool savedCard) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: TasteCardStatusScreen(
          state: TasteCardLoadState.loading,
          savedCard: savedCard,
        ),
      ),
    );
    await pump(false);
    expect(find.text('나만의 술결을 분석하고 있어요'), findsOneWidget);
    // The title stands alone under the spinner: no line of description.
    expect(
      find.descendant(
        of: find.byType(TasteCardStatusScreen),
        matching: find.byType(KeptText),
      ),
      findsOneWidget,
    );
    await pump(true);
    expect(find.text('술결 카드를 불러오고 있어요'), findsOneWidget);
    expect(find.text('나만의 술결을 분석하고 있어요'), findsNothing);
  });

  testWidgets('a card waiting to be tried again names the connection: a new '
      'one with the answers kept, a saved one in the connection\'s own '
      'words', (tester) async {
    Future<void> pump({required bool savedCard}) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: TasteCardStatusScreen(
          state: TasteCardLoadState.retryable,
          savedCard: savedCard,
        ),
      ),
    );
    await pump(savedCard: false);
    expect(find.text('네트워크 연결이 불안정해요'), findsOneWidget);
    expect(find.text('작성한 내용은 안전하게 보관 중이에요.\n다시 시도해 주세요.'), findsOneWidget);
    await pump(savedCard: true);
    expect(find.text('네트워크 연결이 불안정해요'), findsOneWidget);
    expect(find.text('연결을 확인한 뒤 다시 시도해 주세요.'), findsOneWidget);
    expect(find.text('술결 카드를 불러오지 못했어요'), findsNothing);
    expect(find.text('다시 시도'), findsOneWidget);
  });

  testWidgets('a saved card whose record was deleted says so and leads '
      'back, with no 다시 시도', (tester) async {
    final pressed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: TasteCardStatusScreen(
          state: TasteCardLoadState.deleted,
          savedCard: true,
          onRetry: () => pressed.add('retry'),
          onBack: () => pressed.add('back'),
        ),
      ),
    );
    expect(find.text('삭제된 기록이에요.'), findsOneWidget);
    expect(find.text('술결 카드를 불러오지 못했어요'), findsNothing);
    expect(find.text('다시 시도'), findsNothing);
    await tester.tap(find.text('돌아가기'));
    expect(pressed, ['back']);
  });

  testWidgets('a visitor past the limit is told when a card may be made '
      'again and led on, with no 다시 시도: to the app on the web, to the '
      'login in the app', (tester) async {
    final pressed = <String>[];
    final retryAt = DateTime.now().add(const Duration(hours: 5));
    Future<void> pump({required bool web, DateTime? at}) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: TasteCardStatusScreen(
          state: TasteCardLoadState.visitorLimit,
          retryAt: at,
          onRetry: () => pressed.add('retry'),
          onOpenApp: web ? () => pressed.add('app') : null,
          onLogin: () => pressed.add('login'),
        ),
      ),
    );
    await pump(web: true, at: retryAt);
    expect(find.text('지금은 카드를 더 만들 수 없어요'), findsOneWidget);
    final when = formatKoreanMoment(retryAt, DateTime.now());
    expect(when, matches(RegExp(r'^(오늘|내일) 오[전후] \d{1,2}시( \d{1,2}분)?$')));
    expect(find.text('$when부터 다시 만들 수 있어요.'), findsOneWidget);
    expect(find.text('술결 앱에서는 계속 기록하고\n카드를 모아둘 수 있어요.'), findsOneWidget);
    // The time comes first, the app's invitation under it.
    expect(
      tester.getTopLeft(find.text('$when부터 다시 만들 수 있어요.')).dy,
      lessThan(
        tester.getTopLeft(find.text('술결 앱에서는 계속 기록하고\n카드를 모아둘 수 있어요.')).dy,
      ),
    );
    expect(find.text('술결 카드를 완성하지 못했어요'), findsNothing);
    expect(find.text('다시 시도'), findsNothing);
    await tester.tap(find.text('앱에서 계속하기'));
    // A server that does not say when asks for a while.
    await pump(web: false);
    expect(find.text('잠시 후 다시 시도해 주세요.'), findsOneWidget);
    expect(find.textContaining('부터 다시 만들 수 있어요.'), findsNothing);
    expect(find.text('앱에서 계속하기'), findsNothing);
    expect(find.text('다시 시도'), findsNothing);
    await tester.tap(find.text('로그인하고 계속하기'));
    expect(pressed, ['app', 'login']);

    // Any other failure still offers the retry.
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: TasteCardStatusScreen(
          state: TasteCardLoadState.failure,
          onRetry: () => pressed.add('retry'),
          onOpenApp: () => pressed.add('app'),
        ),
      ),
    );
    await tester.tap(find.text('다시 시도'));
    expect(pressed.last, 'retry');
  });

  testWidgets('while a new card is being made the page cannot be swiped '
      'or sent back; a failed one and a saved card being opened can', (
    tester,
  ) async {
    Future<bool> staysAfterBack(
      TasteCardLoadState state, {
      bool savedCard = false,
    }) async {
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: AppTheme.light,
          home: const Scaffold(body: Text('질문')),
        ),
      );
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                TasteCardStatusScreen(state: state, savedCard: savedCard),
          ),
        ),
      );
      // The spinner never settles; the page transitions are over by then.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await navigator.currentState!.maybePop();
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      return find.byType(TasteCardStatusScreen).evaluate().isNotEmpty;
    }

    expect(await staysAfterBack(TasteCardLoadState.loading), isTrue);
    expect(await staysAfterBack(TasteCardLoadState.failure), isFalse);
    expect(await staysAfterBack(TasteCardLoadState.retryable), isFalse);
    expect(await staysAfterBack(TasteCardLoadState.visitorLimit), isFalse);
    expect(
      await staysAfterBack(TasteCardLoadState.loading, savedCard: true),
      isFalse,
    );
  });

  testWidgets('a tap on the iPhone status bar scrolls the card to its top', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    // The phone's status bar takes room at the top; its tap is heard there.
    tester.view.padding = const FakeViewPadding(top: 54);
    addTearDown(tester.view.resetPadding);
    await _pumpTasteCard(tester, viewData: _viewData());
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;

    position.jumpTo(300);
    await tester.pump();
    tester.simulateStatusBarTap();
    await tester.pumpAndSettle();
    expect(position.pixels, 0);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'the card shows the product, the nickname, tags and summary and the two '
    'reason sections in order, with nothing to unfold',
    (tester) async {
      final viewData = _viewData();
      await _pumpTasteCard(
        tester,
        viewData: viewData,
        viewportSize: const Size(402, 5200),
      );

      final bite = find.byKey(const ValueKey<String>('taste-card-bite'));
      final nickname = find.byKey(
        const ValueKey<String>('taste-card-nickname'),
      );
      final summary = find.byKey(const ValueKey<String>('taste-card-summary'));
      final positive = find.byKey(
        const ValueKey<String>('taste-card-positive'),
      );
      final burden = find.byKey(const ValueKey<String>('taste-card-burden'));
      // A card that still carries a guide does not draw it.
      expect(
        find.byKey(const ValueKey<String>('taste-card-guide')),
        findsNothing,
      );
      expect(find.text('다음 술은 이렇게 골라보세요!'), findsNothing);
      expect(find.text('떫은맛만 줄인 레드 와인으로 가보세요.'), findsNothing);
      expect(find.text('취향 분석 키워드'), findsNothing);
      // Everything stands on the one sheet, under the nickname and tags.
      for (final section in <Finder>[positive, burden, summary]) {
        expect(find.descendant(of: bite, matching: section), findsOneWidget);
      }
      // The drink the card is about is named at the top of 술결 한입.
      final drinkName = find.byKey(
        const ValueKey<String>('taste-card-drink-name'),
      );
      expect(
        tester.widget<Text>(drinkName).data,
        viewData.product.drinkNameSnapshot,
      );
      expect(find.text('레드 와인 · 13.5% · 2026.11.08'), findsOneWidget);
      final tops = <double>[
        for (final part in <Finder>[
          drinkName,
          nickname,
          find.byKey(const ValueKey<String>('taste-card-tags')),
          summary,
          positive,
          burden,
        ])
          tester.getTopLeft(part).dy,
      ];
      expect(tops, <double>[...tops]..sort());

      for (final text in <String>[
        viewData.bite.nickname,
        ...viewData.bite.tags.map((tag) => '#${tag.label}'),
        '좋았던 맛의 정체',
        '아쉬웠던 맛의 정체',
        '01',
        '02',
        viewData.positive.first.answer,
        // Marked words (**산미**) are drawn as bold spans; the finder sees plain text.
        viewData.burden.single.text.replaceAll('**', ''),
        viewData.bite.summary.replaceAll('**', ''),
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      for (final text in <String>[
        '조금 더 자세히 알아볼까요?',
        '펼치기',
        '접기',
        '술결 한입',
        '한눈에 보기 좋게, 민지님의 이번 술결에서 핵심만 정리했어요.',
        '핵심 요약',
        '술결 딥다이브',
        '이번 발견',
        '취향 공식',
        '다음 선택',
        '다음 방향',
        '03',
        '술결 맞춤픽',
        '다음에 살펴볼 점',
        '다른 매력도 즐겨볼까요?',
        '챙길 결',
        '바꿀 결',
      ]) {
        expect(find.textContaining(text), findsNothing, reason: text);
      }
      // The card ends on itself: no button under it.
      expect(find.text('홈으로'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a section with nothing to say is left out, heading and all, and '
      'the next takes its number; the one-line summary always stays', (
    tester,
  ) async {
    await _pumpTasteCard(
      tester,
      viewData: _viewData(positive: const <TasteCardParagraphViewData>[]),
      viewportSize: const Size(402, 5200),
    );
    expect(find.text('좋았던 맛의 정체'), findsNothing);
    expect(find.text('아쉬웠던 맛의 정체'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('02'), findsNothing);
    final summary = find.byKey(const ValueKey<String>('taste-card-summary'));
    expect(summary, findsOneWidget);

    await _pumpTasteCard(
      tester,
      viewData: _viewData(
        positive: const <TasteCardParagraphViewData>[],
        burden: const <TasteCardParagraphViewData>[],
      ),
      viewportSize: const Size(402, 5200),
    );
    expect(summary, findsOneWidget);
    expect(find.text('01'), findsNothing);
    expect(find.byKey(const ValueKey<String>('taste-card-next')), findsNothing);
    expect(find.text('다음 방향'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an explained word is underlined, opens its balloon, and the first sheet carries the hint',
    (tester) async {
      const term = TasteCardTermViewData(
        word: '산미',
        label: '산미',
        kind: '맛',
        description: '레몬이나 풋사과를 깨물었을 때처럼 침이 고이는 새콤한 맛의 강도예요',
      );
      await _pumpTasteCard(
        tester,
        viewData: _viewData(
          positive: const <TasteCardParagraphViewData>[
            TasteCardParagraphViewData(
              answer: '깔끔하게 떨어지는 산미',
              text:
                  '단맛이 거의 없어서 **산미** 특유의 산뜻함이 드러나요. 이 특징이 **기분 좋은 매력**으로 다가온 것 같아요.',
              terms: <TasteCardTermViewData>[term],
            ),
          ],
          burden: const <TasteCardParagraphViewData>[
            TasteCardParagraphViewData(
              answer: '떫은 조임',
              text: '**떫은 조임**이 혀를 붙들어요.',
            ),
          ],
        ),
        viewportSize: const Size(402, 5200),
      );
      // No line tells the reader about underlined words; the line says it.
      expect(find.text('점선 친 말을 누르면 뜻을 볼 수 있어요'), findsNothing);
      // The explained word is its own underlined span; the verdict stays plain bold.
      final word = find.byKey(const ValueKey<String>('taste-card-term-산미'));
      expect(word, findsOneWidget);
      expect(
        find.descendant(of: word, matching: find.byType(TextUnderline)),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('taste-card-term-기분 좋은 매력')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('taste-card-term-떫은 조임')),
        findsNothing,
      );

      await tester.tap(word);
      await tester.pumpAndSettle();
      expect(find.byType(TermTooltipLayer), findsOneWidget);
      expect(find.text(term.description), findsOneWidget);
      expect(
        tester.getRect(find.text(term.description)).bottom,
        lessThan(tester.getRect(word).top),
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(TermTooltipLayer), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a tag the dictionary explains is underlined and opens the same balloon',
    (tester) async {
      await _pumpTasteCard(
        tester,
        viewData: _viewData(
          tags: const <TasteCardTagViewData>[
            TasteCardTagViewData(
              label: '복숭아향',
              kind: TasteCardTagKind.liked,
              term: TasteCardTermViewData(
                word: '복숭아향',
                label: '복숭아',
                kind: '향',
                description: '잘 익은 복숭아를 베어 물었을 때 퍼지는 달콤하고 보드라운 과즙 향이에요',
              ),
            ),
            TasteCardTagViewData(label: '떫은맛', kind: TasteCardTagKind.less),
          ],
        ),
        viewportSize: const Size(402, 5200),
      );
      final explained = find.byKey(
        const ValueKey<String>('taste-card-tag-term-복숭아향'),
      );
      expect(explained, findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('taste-card-tag-term-떫은맛')),
        findsNothing,
      );
      expect(
        find.descendant(of: explained, matching: find.byType(TextUnderline)),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text('#떫은맛'),
          matching: find.byType(TextUnderline),
        ),
        findsNothing,
      );
      await tester.tap(explained);
      await tester.pumpAndSettle();
      expect(find.byType(TermTooltipLayer), findsOneWidget);
      expect(find.textContaining('복숭아  향'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('term-tooltip-close')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TermTooltipLayer), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the balanced card shows 왜 편안했을까요 as its only section', (
    tester,
  ) async {
    await _pumpTasteCard(
      tester,
      viewData: _viewData(
        positive: const <TasteCardParagraphViewData>[],
        burden: const <TasteCardParagraphViewData>[],
        balanced: const <TasteCardParagraphViewData>[
          TasteCardParagraphViewData(
            answer: '산미가 튀지 않고 적당했어요',
            text: '사실 테스트 리슬링은 일반 와인보다 산미가 꽤 높은 편(산도 4)에 속해요.',
          ),
        ],
      ),
      viewportSize: const Size(402, 5200),
    );
    expect(
      find.byKey(const ValueKey<String>('taste-card-balanced')),
      findsOneWidget,
    );
    expect(find.text('편안하게 다가왔던 이유'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('좋았던 맛의 정체'), findsNothing);
    expect(find.text('아쉬웠던 맛의 정체'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on the web a bar fixed at the bottom opens the app', (
    tester,
  ) async {
    var opened = 0;
    await _pumpTasteCard(tester, onOpenApp: ({ranking}) => opened++);
    final openApp = find.byKey(const ValueKey<String>('open-app-button'));
    expect(openApp, findsOneWidget);
    expect(find.text('이 입맛으로 1등 술 보러 가기'), findsOneWidget);
    // Visible at once, and still there once the card is scrolled.
    final before = tester.getTopLeft(openApp);
    expect(before.dy, lessThan(874));
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(openApp), before);
    await tester.tap(openApp);
    expect(opened, 1);
  });

  testWidgets(
    'on the web the card ends with a blurred peek at the top three, which opens the app',
    (tester) async {
      var opened = 0;
      await _pumpTasteCard(tester, onOpenApp: ({ranking}) => opened++);
      final teaser = find.byKey(const ValueKey<String>('top-drink-teaser'));
      await tester.scrollUntilVisible(
        teaser,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(teaser);
      await tester.pumpAndSettle();
      expect(find.text('내게 맞는 술 찾기'), findsOneWidget);
      expect(find.byType(ImageFiltered), findsNWidgets(3));
      await tester.tap(teaser);
      expect(opened, 1);
    },
  );

  testWidgets(
    'on the web the tasting note has no peek at the top three; the bar that opens the app stays',
    (tester) async {
      final envelope = validEnvelope();
      viewOf(envelope)['note'] = gaugeNoteJson();
      await _pumpTasteCard(
        tester,
        viewData: readCard(envelope).viewData,
        onOpenApp: ({ranking}) {},
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('taste-card-tab-note')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('taste-card-note-scroll')),
          matching: find.byKey(const ValueKey<String>('top-drink-teaser')),
        ),
        findsNothing,
      );
      expect(find.text('이 입맛으로 1등 술 보러 가기'), findsOneWidget);
    },
  );

  testWidgets(
    'on an iPhone the ranking\'s sheet says under its button to allow the '
    'paste, which no other phone is told',
    (tester) async {
      for (final platform in <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        final ranking = _VisitorRankingScript();
        await _pumpTasteCard(
          tester,
          onOpenApp: ({ranking}) {},
          visitorRanking: ranking.ask,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('ranking-sheet-button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(pasteHint),
          platform == TargetPlatform.iOS ? findsOneWidget : findsNothing,
          reason: '$platform',
        );
        Navigator.of(tester.element(find.text('내 입맛에 맞는 술 순위'))).pop();
        await tester.pumpAndSettle();
      }
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'on the web the bar opens the ranking\'s sheet: the band the server opens on, the first two places hidden, chips for the others, and the button that opens the app',
    (tester) async {
      final opened = <TasteCardClaimRanking?>[];
      var sheets = 0;
      final ranking = _VisitorRankingScript();
      await _pumpTasteCard(
        tester,
        onOpenApp: ({ranking}) => opened.add(ranking),
        visitorRanking: ranking.ask,
        onRankingOpened: () => sheets++,
      );
      // The card asks only for the bands, and its bar speaks of the ranking.
      expect(ranking.asked, <String?>[null]);
      expect(find.text('내 취향 술 순위대로 보기'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('ranking-sheet-button')),
      );
      await tester.pumpAndSettle();
      expect(sheets, 1);
      expect(ranking.asked, <String?>[null, '3to5']);
      expect(find.text('내 입맛에 맞는 술 순위'), findsOneWidget);
      expect(_chipSelected(tester, '3to5'), isTrue);
      for (final place in <String>['1위', '2위', '3위', '4위', '5위']) {
        expect(find.text(place), findsOneWidget);
      }
      // The first two are named only under the blur.
      for (final (index, name) in _VisitorRankingScript.names.indexed) {
        expect(
          find.descendant(
            of: find.byType(ImageFiltered),
            matching: find.text(name),
          ),
          index < 2 ? findsOneWidget : findsNothing,
        );
        expect(find.text(name), findsOneWidget);
      }
      // Under the five, why a place may not fit perfectly yet.
      expect(find.text('기록이 쌓이면 더 정확해지고 딱 맞는 술이 늘어날 수 있어요'), findsOneWidget);
      expect(find.text('앱에서 확인하기'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('price-band:any')));
      await tester.pumpAndSettle();
      expect(ranking.asked, <String?>[null, '3to5', 'any']);
      expect(_chipSelected(tester, 'any'), isTrue);
      await tester.tap(
        find.byKey(const ValueKey<String>('ranking-open-app-button')),
      );
      // The app opens on the ranking shown.
      expect(opened, <TasteCardClaimRanking?>[(kind: 'wine', band: 'any')]);

      // Closed and opened again, the sheet keeps the band picked.
      Navigator.of(tester.element(find.text('내 입맛에 맞는 술 순위'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('ranking-sheet-button')),
      );
      await tester.pumpAndSettle();
      expect(sheets, 2);
      expect(ranking.asked, <String?>[null, '3to5', 'any']);
      expect(_chipSelected(tester, 'any'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('on the web a band with one fitting bottle hides it', (
    tester,
  ) async {
    await _pumpTasteCard(
      tester,
      onOpenApp: ({ranking}) {},
      visitorRanking: _VisitorRankingScript(fits: 1).ask,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('ranking-sheet-button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('1위'), findsOneWidget);
    expect(find.text('2위'), findsNothing);
  });

  testWidgets(
    'on the web a drink without bands, or bands that cannot be had, keep the blurred peek and the bar that opens the app',
    (tester) async {
      for (final ask in <VisitorRankingAsk>[
        ({String? band}) async =>
            const VisitorRankingView(bands: <PriceBand>[]),
        ({String? band}) async => throw StateError('offline'),
      ]) {
        await _pumpTasteCard(
          tester,
          onOpenApp: ({ranking}) {},
          visitorRanking: ask,
        );
        expect(find.text('이 입맛으로 1등 술 보러 가기'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('top-drink-teaser')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.byType(ImageFiltered), findsNWidgets(3));
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets(
    'on the web a ranking that cannot be had says so in the sheet, and a band chip asks again',
    (tester) async {
      final ranking = _VisitorRankingScript(failRanking: true);
      await _pumpTasteCard(
        tester,
        onOpenApp: ({ranking}) {},
        visitorRanking: ranking.ask,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('ranking-sheet-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('visitor-ranking-failed')),
        findsOneWidget,
      );
      expect(find.text('앱에서 확인하기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('price-band:lt3')));
      await tester.pumpAndSettle();
      expect(ranking.asked, <String?>[null, '3to5', 'lt3']);
    },
  );

  testWidgets('in the app the card has no peek at the top three', (
    tester,
  ) async {
    await _pumpTasteCard(tester);
    expect(
      find.byKey(
        const ValueKey<String>('top-drink-teaser'),
        skipOffstage: false,
      ),
      findsNothing,
    );
  });
}

/// Whether the sheet's chip for [band] is the one picked.
bool _chipSelected(WidgetTester tester, String band) => tester
    .widget<AppChip>(find.byKey(ValueKey<String>('price-band:$band')))
    .selected;

Future<void> _pumpTasteCard(
  WidgetTester tester, {
  TasteCardSnapshotViewData? viewData,
  void Function({TasteCardClaimRanking? ranking})? onOpenApp,
  VisitorRankingAsk? visitorRanking,
  VoidCallback? onRankingOpened,
  Size viewportSize = const Size(402, 874),
}) async {
  tester.view.physicalSize = viewportSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        body: TasteCardScreen(
          viewData: viewData ?? designTasteCard,
          onOpenApp: onOpenApp,
          visitorRanking: visitorRanking,
          onRankingOpened: onRankingOpened,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

TasteCardSnapshotViewData _viewData({
  String snapshotRef = 'snapshot-widget',
  String drinkName = '테스트 리슬링',
  String? categoryLabel = '와인',
  List<TasteCardParagraphViewData>? positive,
  List<TasteCardParagraphViewData>? burden,
  List<TasteCardParagraphViewData> balanced =
      const <TasteCardParagraphViewData>[],
  List<TasteCardTagViewData> tags = const <TasteCardTagViewData>[
    TasteCardTagViewData(label: '복숭아향', kind: TasteCardTagKind.liked),
    TasteCardTagViewData(label: '산미', kind: TasteCardTagKind.liked),
    TasteCardTagViewData(label: '떫은맛', kind: TasteCardTagKind.less),
  ],
  TasteCardGuideViewData? guide = const TasteCardGuideViewData(
    head: '떫은맛만 줄인 레드 와인으로 가보세요.',
    picks: <TasteCardGuidePickViewData>[
      TasteCardGuidePickViewData(
        country: 'it',
        place: '이탈리아 피에몬테',
        keyword: '바르베라',
      ),
    ],
  ),
}) {
  return TasteCardSnapshotViewData(
    product: TasteCardProductViewData(
      drinkNameSnapshot: drinkName,
      userName: '민지',
      categoryLabel: categoryLabel,
      styleLabel: '레드 와인',
      abvPercent: 13.5,
    ),
    bite: TasteCardBiteViewData(
      nickname: '선명한 프루티 러버',
      tags: tags,
      summary:
          '싱그러운 **복숭아 향**과 침샘을 자극하는 깔끔한 **산미**는 반갑지만, '
          '입안을 꽉 조이는 **떫은맛**은 아직 조금 버거워요.',
      guide: guide,
    ),
    positive:
        positive ??
        const <TasteCardParagraphViewData>[
          TasteCardParagraphViewData(
            answer: '또렷한 과일 향과 깔끔하게 떨어지는 산미',
            text:
                '이 와인은 향이 짙어서 여러 풍미가 섞여 있어도 **복숭아 향**이 또렷하게 피어올라요. '
                '또한 단맛이 거의 없어서 **산미** 특유의 산뜻함이 그대로 드러나요. '
                '이 두 가지 특징이 입안에서 **기분 좋은 매력**으로 다가온 것 같아요.',
          ),
        ],
    burden:
        burden ??
        const <TasteCardParagraphViewData>[
          TasteCardParagraphViewData(
            answer: '떫은 조임',
            text:
                '이 와인은 타닌이 많아서 **떫은 조임**이 혀와 입안을 붙들며 본래의 매끄러운 촉감을 가려 버려요. '
                '이 특징이 **부담**으로 다가온 것 같아요.',
          ),
        ],
    balanced: balanced,
    snapshotRef: snapshotRef,
    recordedAt: DateTime(2026, 11, 8, 21),
  );
}

/// A server that offers the wine bands, opens on 3~5만원, and ranks [fits]
/// wines (five at most) for whichever band is asked, and keeps what it was
/// asked.
class _VisitorRankingScript {
  _VisitorRankingScript({this.failRanking = false, this.fits = 5});

  final bool failRanking;
  final int fits;
  final List<String?> asked = <String?>[];

  static const names = <String>['첫째 와인', '둘째 와인', '셋째 와인', '넷째 와인', '다섯째 와인'];

  static const _bands = <PriceBand>[
    PriceBand(key: 'lt3', label: '3만원 미만'),
    PriceBand(key: '3to5', label: '3~5만원'),
    PriceBand(key: 'any', label: '상관없어요'),
  ];

  Future<VisitorRankingView> ask({String? band}) async {
    asked.add(band);
    if (band == null) {
      return const VisitorRankingView(
        bands: _bands,
        kind: 'wine',
        openingBand: '3to5',
      );
    }
    if (failRanking) throw StateError('offline');
    return VisitorRankingView(
      bands: _bands,
      band: band,
      rows: <FitListRowView>[
        for (final (index, name) in names.take(fits).indexed)
          FitListRowView(
            drink: CatalogDrink(
              id: 'wine-$index',
              displayName: name,
              category: DrinkCategory.redWine,
              styleLabel: '레드 와인',
            ),
            verdict: fitVerdict('wine-$index', TasteFitBadge.star),
          ),
      ],
    );
  }
}
