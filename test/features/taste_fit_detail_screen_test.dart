import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/widgets/step_scale.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/widgets/app_chip.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';
import 'package:soolgyul/src/widgets/app_term_tooltip.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_detail_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_fact_chips.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_level_card.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_paper_card.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_headline.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_search_screen.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/widgets/level_gauge.dart';
import 'package:soolgyul/src/widgets/app_surface.dart';

import '../support/fake_search.dart';
import '../support/gauge_definitions.dart';
import '../support/app_test_harness.dart';

const _drink = CatalogDrink(
  id: 'croisade-sb',
  displayName: '라 크라사드 소비뇽 블랑',
  nameEn: 'La Croisade Sauvignon Blanc',
  category: DrinkCategory.whiteWine,
  categoryKey: 'wine',
  styleKey: 'white_wine',
  styleLabel: '화이트 와인',
  abvPercent: 12,
);

final _star = fitVerdict(
  'croisade-sb',
  TasteFitBadge.star,
  headline: '딱 맞는 PICK',
  tags: <String>['#상큼한_과일향', '#침고이는_산미', '#부드러운_목넘김'],
  sentence: '평소 민지님께서 좋아하신 상큼한 과일 향, 산뜻한 산미, 부드러운 목넘김을 갖고 있는 술이라 시도해 보셔도 괜찮아요.',
  gauges: fitGauges('wine', 'white_wine', <String, int>{
    'sweetness': 1,
    'acidity': 5,
    'astringency': 1,
    'body': 4,
    'finish_length': 5,
  }),
  facts: <TasteFitFact>[
    TasteFitFact(
      kind: TasteFitFactKind.grape,
      label: '소비뇽 블랑',
      description: '향이 또렷한 청포도 품종이에요.',
      key: null,
    ),
    TasteFitFact(
      kind: TasteFitFactKind.region,
      label: '랑그독',
      description: null,
      key: null,
    ),
  ],
);

void main() {
  testWidgets('the save button stands right under the verdict, above the '
      'levels', (tester) async {
    const save = SizedBox(key: ValueKey<String>('save'), height: 52);
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: _star,
          noCardsNote: null,
          judged: true,
        ),
        saveButton: save,
      ),
    );
    final top = tester.getTopLeft(find.byKey(const ValueKey<String>('save')));
    expect(
      top.dy,
      greaterThan(tester.getBottomLeft(find.text(_star.sentence)).dy),
    );
    expect(
      top.dy,
      lessThan(tester.getTopLeft(find.byType(TasteFitLevelCard)).dy),
    );
  });

  testWidgets('기록하기 stands at the left of the save button and starts a '
      'record', (tester) async {
    var started = 0;
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: _star,
          noCardsNote: null,
          judged: true,
        ),
        saveButton: const SizedBox(key: ValueKey<String>('save'), height: 52),
        onRecord: () => started++,
      ),
    );
    final record = find.byKey(
      const ValueKey<String>('taste-fit-record-button'),
    );
    final save = find.byKey(const ValueKey<String>('save'));
    expect(tester.getCenter(record).dy, tester.getCenter(save).dy);
    expect(tester.getTopRight(record).dx, lessThan(tester.getTopLeft(save).dx));
    await tester.ensureVisible(record);
    await tester.tap(record);
    expect(started, 1);
  });

  testWidgets('renders the verdict card and the levels, and no record button', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: _star,
          noCardsNote: null,
          judged: true,
        ),
      ),
    );

    expect(find.text('라 크라사드 소비뇽 블랑'), findsOneWidget);
    expect(find.text('La Croisade Sauvignon Blanc'), findsOneWidget);
    expect(find.text('와인 · 화이트 와인'), findsOneWidget);
    expect(find.text('ALC. 12% VOL'), findsOneWidget);
    expect(find.text('딱 맞는 PICK'), findsOneWidget);
    // The verdict word is on the pill 결이 holds, on the card.
    final headline = find.byType(TasteFitHeadline);
    expect(headline, findsOneWidget);
    expect(
      find.descendant(of: headline, matching: find.text('딱 맞는 PICK')),
      findsOneWidget,
    );
    final peek = tester.widget<Image>(
      find.descendant(of: headline, matching: find.byType(Image)),
    );
    expect(
      (peek.image as AssetImage).assetName,
      TasteFitHeadline.peekAssetOf(TasteFitBadge.star),
    );
    // The old round face beside the name is gone.
    expect(find.byType(TasteFitBadgeIcon), findsNothing);
    expect(
      find.descendant(
        of: find.byType(TasteFitPaperCard),
        matching: find.text('딱 맞는 PICK'),
      ),
      findsOneWidget,
    );
    // The page shows no hashtags.
    for (final tag in _star.tags) {
      expect(find.text(tag), findsNothing);
    }
    expect(find.text(_star.sentence), findsOneWidget);
    // The verdict is a white card in a hairline border; the levels still
    // lie on the page.
    final card = tester.widget<Container>(
      find.byKey(const ValueKey<String>('taste-fit-verdict-card')),
    );
    final cardDecoration = card.decoration! as BoxDecoration;
    expect(cardDecoration.color, AppColors.surfaceCard);
    expect(
      cardDecoration.borderRadius,
      BorderRadius.circular(AppRadii.compactCard),
    );
    expect(
      (cardDecoration.border! as Border).top,
      const BorderSide(color: AppColors.borderSubtle),
    );
    expect(
      find.descendant(
        of: find.byType(TasteFitLevelCard),
        matching: find.byType(AppSection),
      ),
      findsOneWidget,
    );
    expect(find.byType(AppSectionRule), findsOneWidget);

    // The meta chips sit on white edged in a hairline.
    final chip = tester.widget<AppChip>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('taste-fit-fact-grape-소비뇽 블랑')),
        matching: find.byType(AppChip),
      ),
    );
    expect(chip.variant, AppChipVariant.card);
    final chipInk = tester.widget<Ink>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('taste-fit-fact-grape-소비뇽 블랑')),
        matching: find.byType(Ink),
      ),
    );
    final chipFill = chipInk.decoration! as BoxDecoration;
    expect(chipFill.color, AppColors.surfaceCard);
    expect((chipFill.border! as Border).top.color, AppColors.borderSubtle);

    // The levels are drawn as the 테이스팅 노트 draws a record's: the
    // gauges a white wine is asked, in the sheet's order and under its
    // names, each on the questionnaire's bar with the sheet's end words.
    final rows = tester
        .widget<StepGaugeRows>(
          find.descendant(
            of: find.byType(TasteFitLevelCard),
            matching: find.byType(StepGaugeRows),
          ),
        )
        .rows;
    expect(rows, <StepGaugeRow>[
      (label: '당도', level: 1, ends: ('드라이', '스위트')),
      (label: '산미', level: 5, ends: ('로우', '하이')),
      (label: '바디', level: 4, ends: ('라이트', '풀바디')),
      (label: '여운', level: 5, ends: ('쇼트', '롱 피니시')),
    ]);
    expect(find.byType(StepScale), findsNWidgets(4));
    // The bar's middle word under each, as on the note.
    expect(find.text('보통'), findsNWidgets(4));
    // A white wine is not asked 탄닌: the bottle's level for it is not
    // drawn. No level, no row; and none of the page's old names.
    expect(find.text('탄닌'), findsNothing);
    expect(find.text('탄산'), findsNothing);
    for (final old in ['단맛', '바디감', '피니시']) {
      expect(find.text(old), findsNothing, reason: old);
    }
    expect(find.byType(LevelGauge), findsNothing);

    // The page is read before buying; no record starts from it.
    expect(find.text('이 술 기록하기'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('결이 and the pill hang on the card top, clear of the sentence '
      'and the meta chips', (tester) async {
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: _star,
          noCardsNote: null,
          judged: true,
        ),
      ),
    );
    final card = tester.getRect(
      find.byKey(const ValueKey<String>('taste-fit-verdict-card')),
    );
    final pill = tester.getRect(
      find.byKey(const ValueKey<String>('taste-fit-verdict-pill')),
    );
    final peek = tester.getRect(
      find.descendant(
        of: find.byType(TasteFitHeadline),
        matching: find.byType(Image),
      ),
    );
    final sentence = tester.getRect(find.text(_star.sentence));
    final chips = tester.getRect(find.byType(TasteFitFactChips));

    // The paws rest on the pill's top edge, inside its width.
    expect(peek.bottom, inInclusiveRange(pill.top - 1, pill.top + 6));
    expect(peek.left, greaterThanOrEqualTo(pill.left));
    // The pill straddles the card's top border: part above, part inside.
    expect(pill.top, lessThan(card.top));
    expect(pill.bottom, greaterThan(card.top));
    // The sentence sits below the pill, flush with its left edge.
    expect(sentence.top, greaterThan(pill.bottom));
    expect(sentence.top - pill.bottom, greaterThanOrEqualTo(6));
    expect(sentence.left, closeTo(pill.left, 2));
    // The card keeps the room above its border for 결이, and its ears stay
    // clear of the meta chips above.
    expect(peek.top, lessThan(card.top));
    expect(peek.top, greaterThan(chips.bottom));
    expect(
      card.top - peek.top,
      AppSizes.fitVerdictPillLift +
          AppSizes.fitPeekHeight -
          AppSizes.fitPeekPawOverlap,
    );
  });

  test('the level card draws the gauges the server gave, in its order, each '
      'held to the bar\'s five steps', () {
    final rows = TasteFitLevelCard(
      gauges: const <TasteFitGauge>[
        TasteFitGauge(axis: 'body', label: '바디', level: 9, ends: null),
        TasteFitGauge(
          axis: 'finish_character',
          label: '끝맛의 인상',
          level: 2,
          ends: <String>['드라이', '과실'],
        ),
      ],
    ).rows;
    expect(
      <(String, int)>[for (final row in rows) (row.label, row.level)],
      [('바디', 5), ('끝맛의 인상', 2)],
    );
    expect(rows.last.ends, ('드라이', '과실'));
    expect(const TasteFitLevelCard(gauges: <TasteFitGauge>[]).rows, isEmpty);
  });

  test('a producer is called 생산자 whatever the drink, as the card and the '
      'dictionary call it', () {
    expect(TasteFitFactChips.kindLabel(TasteFitFactKind.producer), '생산자');
  });

  testWidgets('fact chips open the dictionary explanation in a balloon', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: _star,
          noCardsNote: null,
          judged: true,
        ),
      ),
    );

    expect(find.text('소비뇽 블랑'), findsOneWidget);
    expect(find.text('랑그독'), findsOneWidget);
    await tester.tap(find.text('소비뇽 블랑'));
    await tester.pumpAndSettle();

    expect(find.textContaining('소비뇽 블랑  품종'), findsOneWidget);
    expect(find.text('향이 또렷한 청포도 품종이에요.'), findsOneWidget);
    // The balloon sits by the chip and the page stays visible around it.
    expect(find.byType(TermTooltipLayer), findsOneWidget);
    expect(find.text('라 크라사드 소비뇽 블랑'), findsOneWidget);
    final balloon = tester.getRect(find.text('향이 또렷한 청포도 품종이에요.'));
    final chip = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('taste-fit-fact-grape-소비뇽 블랑')),
        matching: find.text('소비뇽 블랑'),
      ),
    );
    expect(balloon.bottom, lessThan(chip.top));

    // The tapped chip stays filled while the balloon is open.
    AppChip chipOf(String label) => tester.widget<AppChip>(
      find.descendant(
        of: find.byKey(ValueKey<String>('taste-fit-fact-grape-$label')),
        matching: find.byType(AppChip),
      ),
    );
    expect(chipOf('소비뇽 블랑').selected, isTrue);

    // Its ✕ closes it.
    await tester.tap(find.byKey(const ValueKey<String>('term-tooltip-close')));
    await tester.pumpAndSettle();
    expect(find.byType(TermTooltipLayer), findsNothing);
    expect(find.text('향이 또렷한 청포도 품종이에요.'), findsNothing);
    expect(chipOf('소비뇽 블랑').selected, isFalse);

    // So does any tap outside.
    await tester.tap(find.text('소비뇽 블랑'));
    await tester.pumpAndSettle();
    expect(find.byType(TermTooltipLayer), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(TermTooltipLayer), findsNothing);

    // Only the chip with an explanation carries the ⓘ mark (랑그독 has none).
    expect(
      find.byWidgetPredicate(
        (w) => w is AppIcon && w.icon == AppIconAsset.info,
      ),
      findsOneWidget,
    );
  });

  testWidgets('without saved cards the hint replaces the paper card', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: _star,
          noCardsNote: noCardsNote,
          judged: true,
        ),
      ),
    );

    expect(find.text(noCardsNote), findsOneWidget);
    expect(find.byType(TasteFitPaperCard), findsNothing);
    expect(find.text('딱 맞는 PICK'), findsNothing);
    expect(find.byType(TasteFitLevelCard), findsOneWidget);
  });

  testWidgets('a caution verdict shows the empty heart and its level', (
    tester,
  ) async {
    final caution = fitVerdict(
      'croisade-sb',
      TasteFitBadge.caution,
      headline: '아쉬운 PICK',
      tags: <String>['#침고이는_산미'],
      sentence: '산미가 강한 편이라 부담스러우실 수 있어요.',
      gauges: fitGauges('wine', 'white_wine', <String, int>{
        'acidity': 5,
        'carbonation': 5,
      }),
    );
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: caution,
          noCardsNote: null,
          judged: true,
        ),
      ),
    );

    expect(find.text('아쉬운 PICK'), findsOneWidget);
    expect(
      tester
          .widget<TasteFitHeadline>(find.byType(TasteFitHeadline))
          .verdict
          .badge,
      TasteFitBadge.caution,
    );
    final pill = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey<String>('taste-fit-verdict-pill')),
    );
    expect(
      (pill.decoration as BoxDecoration).color,
      AppColors.fitDisappointedPill,
    );
    expect(find.text('산미'), findsOneWidget);
    expect(find.text('하이'), findsOneWidget);
    expect(
      tester
          .widget<StepScale>(
            find.byKey(const ValueKey<String>('taste-fit-level-산미')),
          )
          .level,
      5,
    );
    // A white wine is not asked 탄산: the bottle's level for it is not drawn.
    expect(find.text('탄산'), findsNothing);
  });

  testWidgets('a bottle tapped before its badge came waits for its verdict', (
    tester,
  ) async {
    final answer = Completer<TasteFitResponse>();
    final gateway = _Gateway(answer.future);
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: null,
          noCardsNote: null,
          judged: false,
        ),
        gateway: gateway,
      ),
    );

    expect(gateway.asked, <List<String>>[
      <String>[_drink.id],
    ]);
    expect(
      find.byKey(const ValueKey<String>('taste-fit-judging')),
      findsOneWidget,
    );
    expect(find.byType(TasteFitPaperCard), findsNothing);

    answer.complete(
      TasteFitResponse(
        hasCards: true,
        verdicts: <String, TasteFitVerdict>{_drink.id: _star},
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('taste-fit-judging')),
      findsNothing,
    );
    expect(find.text(_star.headline), findsOneWidget);
    expect(find.byType(TasteFitPaperCard), findsOneWidget);
  });

  testWidgets('a bottle the fit call already answered asks nothing more', (
    tester,
  ) async {
    final gateway = _Gateway(Completer<TasteFitResponse>().future);
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: null,
          noCardsNote: null,
          judged: true,
        ),
        gateway: gateway,
      ),
    );

    expect(gateway.asked, isEmpty);
    expect(
      find.byKey(const ValueKey<String>('taste-fit-judging')),
      findsNothing,
    );
  });

  testWidgets('a verdict that did not come says so and can be asked for '
      'again', (tester) async {
    final gateway = _ScriptedGateway(<Future<TasteFitResponse> Function()>[
      () async => throw const TasteFitGatewayException(),
      () async => TasteFitResponse(
        hasCards: true,
        verdicts: <String, TasteFitVerdict>{_drink.id: _star},
      ),
    ]);
    await pumpTestScreen(
      tester,
      // As 내 술 저장고 opens it: nothing is known of the reader's cards yet.
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: null,
          noCardsNote: null,
          judged: false,
        ),
        gateway: gateway,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(tasteFitJudgeFailedMessage), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    // The first-record hint is for a reader the server said has no cards.
    expect(find.text(noCardsNote), findsNothing);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(gateway.asked, hasLength(2));
    expect(find.text(tasteFitJudgeFailedMessage), findsNothing);
    expect(find.text(_star.headline), findsOneWidget);
    expect(find.byType(TasteFitPaperCard), findsOneWidget);
  });

  testWidgets('a bottle not judged yet shows no first-record hint', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      TasteFitDetailScreen(
        selection: (
          drink: _drink,
          verdict: null,
          noCardsNote: null,
          judged: false,
        ),
      ),
    );

    expect(find.text(noCardsNote), findsNothing);
  });

  testWidgets('a saved record asks for the verdict again', (tester) async {
    final gateway = _ScriptedGateway(<Future<TasteFitResponse> Function()>[
      () async => TasteFitResponse(
        hasCards: true,
        verdicts: <String, TasteFitVerdict>{_drink.id: _star},
      ),
    ]);
    final judged = <TasteFitVerdict?>[];
    Widget page(int revision) => TasteFitDetailScreen(
      selection: (
        drink: _drink,
        verdict: null,
        noCardsNote: noCardsNote,
        judged: true,
      ),
      gateway: gateway,
      revision: revision,
      onJudged: (verdict, _) => judged.add(verdict),
    );
    await pumpTestScreen(tester, page(0));
    expect(find.text(noCardsNote), findsOneWidget);
    expect(gateway.asked, isEmpty);

    // The reader recorded their first drink from here and came back.
    await pumpTestScreen(tester, page(1));
    await tester.pumpAndSettle();

    expect(gateway.asked, hasLength(1));
    expect(find.text(noCardsNote), findsNothing);
    expect(find.text(_star.headline), findsOneWidget);
    expect(find.byType(TasteFitPaperCard), findsOneWidget);
    expect(judged, <TasteFitVerdict?>[_star]);
  });

  testWidgets('a verdict on screen stays when asking again fails', (
    tester,
  ) async {
    final gateway = _ScriptedGateway(<Future<TasteFitResponse> Function()>[
      () async => throw const TasteFitGatewayException(),
    ]);
    Widget page(int revision) => TasteFitDetailScreen(
      selection: (
        drink: _drink,
        verdict: _star,
        noCardsNote: null,
        judged: true,
      ),
      gateway: gateway,
      revision: revision,
    );
    await pumpTestScreen(tester, page(0));
    await pumpTestScreen(tester, page(1));
    await tester.pumpAndSettle();

    expect(gateway.asked, hasLength(1));
    expect(find.byType(TasteFitPaperCard), findsOneWidget);
    expect(find.text(tasteFitJudgeFailedMessage), findsNothing);
  });
}

/// Answers each fit call with the next of [answers].
class _ScriptedGateway with FitRowsByJudging {
  _ScriptedGateway(this.answers);

  final List<Future<TasteFitResponse> Function()> answers;
  final List<List<String>> asked = <List<String>>[];

  @override
  Future<TasteFitResponse> judge(List<String> productIds) {
    asked.add(productIds);
    return answers[asked.length - 1]();
  }
}

class _Gateway with FitRowsByJudging {
  _Gateway(this.answer);

  final Future<TasteFitResponse> answer;
  final List<List<String>> asked = <List<String>>[];

  @override
  Future<TasteFitResponse> judge(List<String> productIds) {
    asked.add(productIds);
    return answer;
  }
}
