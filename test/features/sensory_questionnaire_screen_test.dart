import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/core/sensory/revisit_intent.dart';
import 'package:soolgyul/src/core/sensory/sensory_gauges.dart';
import 'package:soolgyul/src/features/onboarding/adaptive/onboarding_aroma_menu.dart';
import 'package:soolgyul/src/core/sensory/sensory_question_flow.dart';
import 'package:soolgyul/src/features/onboarding/data/often_aromas.dart';
import 'package:soolgyul/src/features/onboarding/data/question_kind.dart';
import 'package:soolgyul/src/features/onboarding/presentation/sensory/sensory_question_copy.dart';
import 'package:soolgyul/src/features/onboarding/presentation/sensory_questionnaire_screen.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/aroma_chips.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/aroma_picture.dart';
import 'package:soolgyul/src/features/onboarding/presentation/widgets/gyeol_card.dart';
import 'package:soolgyul/src/widgets/app_button.dart';

import '../support/sensory_fixtures.dart';

void main() {
  final registry = sensoryRegistry();
  final menu = aromaMenuFor('wine', 'red_wine');
  final redWine = questionnaireData('wine', 'red_wine').gauges;
  const kind = QuestionKind(category: 'wine', style: 'red_wine');
  const description = '저에게 살짝 알려 주세요';
  final often = oftenAromas(kind, menu);

  /// A flow standing on [page], every page before it passed unanswered.
  SensoryQuestionFlow flowAt(SensoryPage page, [GaugeSet? gauges]) {
    final flow = registry.createFlow(gauges ?? redWine)
      ..setRevisit(RevisitIntent.wantAgain);
    while (flow.current != page) {
      if (flow.current == SensoryPage.nose) flow.skipNose();
      flow.next();
    }
    return flow;
  }

  Future<void> pump(
    WidgetTester tester,
    SensoryQuestionFlow flow, {
    VoidCallback? complete,
    OnboardingAromaMenu? aromaMenu,
    QuestionKind drink = kind,
  }) async {
    tester.view.physicalSize = const Size(411, 891);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // 건너뛰기 and the bar live in the app header; this stands in for it.
    final skip = SensorySkipNotifier();
    addTearDown(skip.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          appBar: AppBar(
            title: SensoryStepBar(step: skip.step),
            actions: [SensorySkipHeaderAction(skip: skip)],
          ),
          body: SensoryQuestionnaireScreen(
            // A flow pumped after another starts with a fresh screen.
            key: ObjectKey(flow),
            skip: skip,
            flow: flow,
            registry: registry,
            aromaMenu: aromaMenu ?? menu,
            kind: drink,
            onChanged: () {},
            onComplete: complete ?? () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
    // No page sorts an answer into liked or disliked while it is given.
    expect(find.textContaining('좋았어요'), findsNothing);
    expect(find.textContaining('아쉬웠어요'), findsNothing);
    expect(find.text('맞는 표현이 없어요'), findsNothing);
    // No page has a text field; answers stay choices.
    expect(find.byType(TextFormField), findsNothing);
  }

  AppButton nextButton(WidgetTester tester) =>
      tester.widget<AppButton>(find.byKey(const ValueKey('sensory-next')));

  testWidgets('the revisit question offers three answers and no unsure one; '
      '건너뛰기 stores it', (tester) async {
    final flow = registry.createFlow(redWine);
    await pump(tester, flow);
    expect(find.text('이 술, 다음에 또 마시고 싶나요?'), findsOneWidget);
    expect(find.text(description), findsOneWidget);
    for (final (key, label) in [
      ('revisit:wantAgain', '꼭 다시 마시고 싶어요'),
      ('revisit:wouldAcceptAgain', '무난하게 괜찮았어요'),
      ('revisit:doNotWantAgain', '아니요, 다른 술을 마셔볼래요'),
    ]) {
      expect(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }
    expect(find.text('아직은 잘 모르겠어요'), findsNothing);
    expect(nextButton(tester).onPressed, isNull);
    expect(find.byKey(const ValueKey('revisit:unsure')), findsOneWidget);
    await tap(tester, 'revisit:unsure');
    expect(flow.revisit, RevisitIntent.unsure);
    expect(flow.current, SensoryPage.nose);
  });

  testWidgets('the nose shows 건너뛰기 in the header, not the body; the pages '
      'that may be left empty have none', (tester) async {
    final flow = flowAt(SensoryPage.nose);
    await pump(tester, flow);

    expect(find.text('잘 모르겠어요'), findsNothing);
    expect(find.text('건너뛰기'), findsOneWidget);
    // In the app's own font, which a button's own style does not inherit.
    final skipLabel = tester.widget<RichText>(
      find.descendant(
        of: find.text('건너뛰기'),
        matching: find.byType(RichText),
      ),
    );
    expect(skipLabel.text.style?.fontFamily, AppFonts.body);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byKey(const ValueKey('nose:unsure')),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('건너뛰기'));
    await tester.pumpAndSettle();
    expect(flow.noseSkipped, isTrue);
    expect(flow.current, SensoryPage.palate);
    expect(find.text('건너뛰기'), findsNothing);
    // The finish has a page of its own, with no 건너뛰기 either.
    await tester.tap(find.byKey(const ValueKey('sensory-next')));
    await tester.pumpAndSettle();
    expect(flow.current, SensoryPage.finish);
    expect(find.text('여운은 어땠나요?'), findsOneWidget);
    expect(find.text('건너뛰기'), findsNothing);
  });

  testWidgets('the bar in the header has a part for each question, those '
      'reached in brown', (tester) async {
    int reached() => tester
        .widgetList<AnimatedContainer>(
          find.descendant(
            of: find.byType(SensoryStepBar),
            matching: find.byType(AnimatedContainer),
          ),
        )
        .where(
          (part) =>
              (part.decoration! as BoxDecoration).color ==
              AppColors.actionPrimary,
        )
        .length;
    final flow = registry.createFlow(redWine);
    await pump(tester, flow);
    expect(reached(), 1);
    expect(find.bySemanticsLabel('5단계 중 1단계'), findsOneWidget);
    for (final (page, at) in [
      (SensoryPage.nose, 2),
      (SensoryPage.palate, 3),
      (SensoryPage.finish, 4),
    ]) {
      await pump(tester, flowAt(page));
      expect(reached(), at);
      expect(find.bySemanticsLabel('5단계 중 $at단계'), findsOneWidget);
    }
  });

  Finder chip(String key, [String stage = 'nose']) =>
      find.byKey(ValueKey('aroma:$stage:$key'));
  String word(String key) => registry.aromaLabel(key)!;

  Finder sheetScroll() => find.byKey(const ValueKey('aroma-sheet-scroll'));

  testWidgets('the aroma question: 결이 brings twelve aromas of the kind, in '
      'the order of the menu, and any number may be picked', (tester) async {
    final flow = flowAt(SensoryPage.nose);
    await pump(tester, flow);

    expect(find.text('어떤 향이 났나요?'), findsOneWidget);
    expect(find.text(description), findsOneWidget);
    expect(find.text('레드 와인에서 자주 나는 향을 가져왔어요'), findsOneWidget);
    expect(
      tester.widget<GyeolCard>(find.byType(GyeolCard)).pose.asset,
      'assets/mascot/gyeol_sniff.webp',
    );
    expect(often, hasLength(12));
    expect(
      tester
          .widgetList<SmallChip>(find.byType(SmallChip))
          .map((chip) => (chip.key! as ValueKey<String>).value),
      [for (final key in often) 'aroma:nose:$key'],
    );
    expect(find.text('다른 향 찾기'), findsOneWidget);
    // No search and no count: any number of aromas is taken.
    expect(find.textContaining('/5'), findsNothing);
    // 다음 waits for a pick; 건너뛰기 in the header is the way past the page.
    expect(nextButton(tester).onPressed, isNull);
    for (final key in often) {
      await tap(tester, 'aroma:nose:$key');
    }
    expect(flow.aromas.toList(), often);
    expect(find.byType(SnackBar), findsNothing);
    await tap(tester, 'sensory-next');
    expect(flow.current, SensoryPage.palate);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap picks an aroma and a second unpicks it; a picked chip '
      'carries the number of its turn', (tester) async {
    final flow = flowAt(SensoryPage.nose);
    final [first, second] = often.take(2).toList();
    await pump(tester, flow);
    Finder turn(String key) => find.byKey(ValueKey('aroma:nose:$key:turn'));
    Finder number(String key, String number) =>
        find.descendant(of: turn(key), matching: find.text(number));

    await tap(tester, 'aroma:nose:$first');
    await tap(tester, 'aroma:nose:$second');
    expect(flow.aromas.toList(), [first, second]);
    for (final key in [first, second]) {
      expect(tester.widget<SmallChip>(chip(key)).selected, isTrue);
    }
    expect(number(first, '1'), findsOneWidget);
    expect(number(second, '2'), findsOneWidget);

    // Unpicking the first moves the next one up to 1.
    await tap(tester, 'aroma:nose:$first');
    expect(flow.aromas, {second});
    expect(tester.widget<SmallChip>(chip(first)).selected, isFalse);
    expect(turn(first), findsNothing);
    expect(number(second, '1'), findsOneWidget);
    await tap(tester, 'aroma:nose:$second');
    expect(flow.aromas, isEmpty);
    expect(nextButton(tester).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('다른 향 찾기 opens the rest of the menu by family; a pick there '
      'shows at once and stays under the row, where a tap takes it away', (
    tester,
  ) async {
    final flow = flowAt(SensoryPage.nose);
    await pump(tester, flow);
    await tap(tester, 'aroma:nose:${often.first}');
    await tap(tester, 'find:aroma:nose:');

    for (final group in menu.groups) {
      expect(
        find.descendant(of: sheetScroll(), matching: find.text(group.title)),
        findsOneWidget,
      );
    }
    // What the card already shows is not shown a second time.
    for (final key in often) {
      expect(
        find.descendant(of: sheetScroll(), matching: chip(key)),
        findsNothing,
      );
    }
    // Every other aroma of the menu is there, behind 더 보기 or not.
    for (var family = 0; family < menu.groups.length; family++) {
      final more = find.byKey(ValueKey('aroma-more:$family'));
      final rest = [
        for (final each in menu.groups[family].chips)
          if (!often.contains(each.key)) each.key,
      ];
      expect(more, rest.length > 8 ? findsOneWidget : findsNothing);
      if (rest.length > 8) {
        expect(chip(rest[7]), findsOneWidget);
        expect(chip(rest[8]), findsNothing);
        await tap(tester, 'aroma-more:$family');
      }
      for (final key in rest) {
        expect(chip(key), findsOneWidget, reason: key);
      }
      expect(more, findsNothing);
    }

    final other = menu.keys.lastWhere((key) => !often.contains(key));
    await tap(tester, 'aroma:nose:$other');
    expect(flow.aromas.toList(), [often.first, other]);
    expect(tester.widget<SmallChip>(chip(other)).selected, isTrue);
    expect(
      find.descendant(of: chip(other), matching: find.text('2')),
      findsOneWidget,
    );
    await tap(tester, 'aroma-sheet-done');
    expect(sheetScroll(), findsNothing);
    expect(
      find.byKey(ValueKey('picked:aroma:nose:${often.first}')),
      findsNothing,
    );
    await tap(tester, 'picked:aroma:nose:$other');
    expect(flow.aromas, {often.first});
    expect(find.byKey(ValueKey('picked:aroma:nose:$other')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the palate page and then the finish page each show their '
      'gauges on 결이\'s card and the aromas felt there under it: picks are '
      'kept apart and never hold 다음', (tester) async {
    final flow = flowAt(SensoryPage.palate)..startGaugesInTheMiddle();
    final [first, second] = often.take(2).toList();
    await pump(tester, flow);
    Future<void> pick(String stage, List<String> keys) async {
      await tap(tester, 'find:aroma:$stage:');
      // The sheet starts with the aromas the kind often has.
      expect(find.text('레드 와인에서 자주 나는 향'), findsOneWidget);
      for (final key in keys) {
        await tap(tester, 'aroma:$stage:$key');
      }
      await tap(tester, 'aroma-sheet-done');
      for (final key in keys) {
        expect(
          find.byKey(ValueKey('picked:aroma:$stage:$key')),
          findsOneWidget,
        );
      }
    }

    expect(find.text('맛은 어땠나요?'), findsOneWidget);
    expect(find.text('막대를 밀면 제가 적어 둘게요'), findsOneWidget);
    expect(find.text('입안에서 느낀 향  선택'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('find:aroma:palate:'))).dy,
      greaterThan(tester.getBottomLeft(find.byType(GyeolCard)).dy),
    );
    await pick('palate', [first, second]);
    expect(flow.aromasAt(AromaStage.palate).toList(), [first, second]);
    expect(flow.aromas, isEmpty);
    expect(nextButton(tester).onPressed, isNotNull);

    await tap(tester, 'sensory-next');
    expect(flow.current, SensoryPage.finish);
    expect(find.text('여운은 어땠나요?'), findsOneWidget);
    expect(find.text('삼킨 뒤 남은 느낌도 적어 둘게요'), findsOneWidget);
    expect(find.text('삼킨 뒤에 남은 향  선택'), findsOneWidget);
    expect(find.byKey(const ValueKey('gauge:finish_length:3')), findsOneWidget);
    await pick('finish', [first]);
    expect(flow.aromasAt(AromaStage.finish).toList(), [first]);
    expect(nextButton(tester).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a part asked again on its own asks its gauges alone, with no '
      'aromas', (tester) async {
    final flow = registry.createFlow(redWine, only: SensoryPart.palate);
    await pump(tester, flow);
    expect(find.byKey(const ValueKey('gauge:body:3')), findsOneWidget);
    expect(find.byType(AromaFinder), findsNothing);
  });

  testWidgets('a double tap on 다음 or 건너뛰기 moves one question, not two', (
    tester,
  ) async {
    Future<void> doubleTap(Finder target) async {
      await tester.tap(target);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(target, warnIfMissed: false);
      await tester.pumpAndSettle();
    }

    // 다음 on the finish: the second tap would save the review unread.
    var saved = 0;
    final byNext = flowAt(SensoryPage.finish)..chooseLevel('body', 3);
    await pump(tester, byNext, complete: () => saved++);
    await doubleTap(find.byKey(const ValueKey('sensory-next')));
    expect(byNext.current, SensoryPage.review);
    expect(saved, 0);
    // Once the question has settled, 다음 answers again.
    await tap(tester, 'sensory-next');
    expect(saved, 1);

    // 건너뛰기 on 재음용 의사: the second tap would skip the nose unread.
    final bySkip = registry.createFlow(redWine);
    await pump(tester, bySkip);
    await doubleTap(find.text('건너뛰기'));
    expect(bySkip.current, SensoryPage.nose);
    expect(bySkip.noseSkipped, isFalse);
  });

  /// The middle of a step of a gauge's bar.
  Offset stop(WidgetTester tester, String axis, int step) =>
      tester.getCenter(find.byKey(ValueKey('gauge:$axis:$step')));

  /// The slider a screen reader is given for a gauge, by the gauge's name.
  Semantics sliderOf(WidgetTester tester, String label) =>
      tester.widget<Semantics>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.slider == true &&
              widget.properties.label == label,
        ),
      );

  testWidgets('a gauge: its name over a bar of five steps with the ends '
      'under it; a tap says the step in everyday words and a second keeps '
      'it', (tester) async {
    final flow = flowAt(SensoryPage.palate);
    await pump(tester, flow);
    expect(find.text(description), findsOneWidget);
    String wordOf(String axis) =>
        tester.widget<Text>(find.byKey(ValueKey('gauge-word:$axis'))).data!;

    // A red wine: its tannin, not its bubbles. Each bar has five steps, a
    // tap target high, with no number on them and nothing chosen.
    for (final (axis, label) in [
      ('sweetness', '당도'),
      ('acidity', '산미'),
      ('body', '바디'),
      ('tannin', '탄닌'),
    ]) {
      final name = find.byKey(ValueKey('gauge-name:$axis'));
      expect(tester.widget<Text>(name).data, label);
      for (var step = 1; step <= 5; step++) {
        final column = find.byKey(ValueKey('gauge:$axis:$step'));
        expect(column, findsOneWidget);
        expect(
          tester.getSize(column).height,
          greaterThanOrEqualTo(AppSizes.minimumTapTarget),
        );
        expect(find.text('$step'), findsNothing);
      }
      // The name stands over the bar, and nothing is said of it yet.
      expect(
        tester.getBottomLeft(name).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(ValueKey('gauge:$axis:1'))).dy,
        ),
      );
      expect(wordOf(axis), isEmpty);
      expect(flow.level(axis), isNull);
    }
    // The steps stand evenly apart; under the bar's ends are the words of
    // the two characters it runs between, and nothing under its middle.
    expect(
      stop(tester, 'body', 4).dx - stop(tester, 'body', 3).dx,
      closeTo(stop(tester, 'body', 3).dx - stop(tester, 'body', 2).dx, .01),
    );
    final body = redWine.palate.firstWhere((gauge) => gauge.axis == 'body');
    expect(body.ends, ('라이트', '풀바디'));
    final low = find.text(body.ends!.$1);
    final high = find.text(body.ends!.$2);
    expect(low, findsOneWidget);
    expect(high, findsOneWidget);
    expect(find.text('보통'), findsNothing);
    expect(tester.getCenter(low).dx, lessThan(stop(tester, 'body', 2).dx));
    expect(tester.getCenter(high).dx, greaterThan(stop(tester, 'body', 4).dx));
    expect(
      tester.getTopLeft(low).dy,
      greaterThanOrEqualTo(stop(tester, 'body', 1).dy),
    );
    expect(find.byKey(const ValueKey('gauge:sparkling:1')), findsNothing);
    expect(find.byKey(const ValueKey('gauge:bitterness:1')), findsNothing);

    // A tap chooses its step, and the row says it at the upper right.
    await tap(tester, 'gauge:sweetness:2');
    expect(flow.level('sweetness'), 2);
    expect(wordOf('sweetness'), '살짝 달아요');
    expect(find.textContaining('산뜻한 기본 드라이'), findsNothing);
    expect(flow.level('acidity'), isNull);
    await tap(tester, 'gauge:sweetness:4');
    expect(flow.level('sweetness'), 4);
    expect(wordOf('sweetness'), '꽤 달콤해요');
    await tap(tester, 'gauge:sweetness:4');
    expect(flow.level('sweetness'), 4);

    // To a screen reader the bar is a slider named by its axis: a step up
    // from nothing is the first step, and none goes below it.
    final sweetness = redWine.palate.firstWhere(
      (gauge) => gauge.axis == 'sweetness',
    );
    Semantics slider() => sliderOf(tester, sweetness.label);
    final fresh = flowAt(SensoryPage.palate);
    await pump(tester, fresh);
    expect(slider().properties.value, '선택 안 함');
    expect(slider().properties.onDecrease, isNull);
    slider().properties.onIncrease!();
    await tester.pumpAndSettle();
    expect(fresh.level('sweetness'), 1);
    expect(slider().properties.value, sweetness.levelAt(1).said);
    expect(slider().properties.onDecrease, isNull);
    slider().properties.onIncrease!();
    await tester.pumpAndSettle();
    expect(fresh.level('sweetness'), 2);
    expect(slider().properties.value, sweetness.levelAt(2).said);
    slider().properties.onDecrease!();
    await tester.pumpAndSettle();
    expect(fresh.level('sweetness'), 1);
    // Left empty, the page still moves on.
    expect(nextButton(tester).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a drag along a gauge moves the choice from step to step; it '
      'never clears the gauge, and a drag up or down chooses nothing', (
    tester,
  ) async {
    final flow = flowAt(SensoryPage.palate);
    await pump(tester, flow);
    Future<void> expectAt(int step) async {
      await tester.pumpAndSettle();
      expect(flow.level('acidity'), step);
    }

    // From nothing chosen, the drag chooses the step it starts on.
    final second = stop(tester, 'acidity', 2);
    final drag = await tester.startGesture(second);
    await drag.moveBy(const Offset(24, 0));
    await expectAt(2);
    await drag.moveTo(stop(tester, 'acidity', 4));
    await expectAt(4);
    // Moving within the step it holds does not clear it.
    await drag.moveTo(stop(tester, 'acidity', 4) + const Offset(3, 0));
    await drag.moveTo(stop(tester, 'acidity', 4) - const Offset(3, 0));
    await expectAt(4);
    // Past the end of the bar is its last step.
    await drag.moveBy(const Offset(600, 0));
    await expectAt(5);
    await drag.up();
    await expectAt(5);

    // Up and down belongs to a page that scrolls: nothing is chosen.
    tester.view.physicalSize = const Size(411, 500);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('gauge:body:3')));
    await tester.pumpAndSettle();
    final scroll = await tester.startGesture(stop(tester, 'body', 3));
    await scroll.moveBy(const Offset(0, -60));
    await scroll.up();
    await tester.pumpAndSettle();
    expect(flow.level('body'), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a page too short to scroll, a drag up or down that starts '
      'on a gauge leaves its choice; a sideways one still moves it', (
    tester,
  ) async {
    // The palate asked again on its own: its gauges alone fit the page.
    final flow = registry.createFlow(redWine, only: SensoryPart.palate);
    await pump(tester, flow);
    final scrollables = tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    );
    expect(
      scrollables.every((state) => state.position.maxScrollExtent == 0),
      isTrue,
      reason: 'the page must not scroll for this check',
    );
    await tap(tester, 'gauge:body:2');
    expect(flow.level('body'), 2);

    // Straight down, and down with a little sideways, from another step.
    for (final move in const [Offset(0, 80), Offset(12, -70)]) {
      final drag = await tester.startGesture(stop(tester, 'body', 4));
      for (var part = 1; part <= 4; part++) {
        await drag.moveBy(move / 4);
        await tester.pump();
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(flow.level('body'), 2, reason: 'moved by $move');
    }

    // Sideways, the choice follows the finger.
    final drag = await tester.startGesture(stop(tester, 'body', 2));
    await drag.moveBy(const Offset(24, 4));
    await drag.moveTo(stop(tester, 'body', 5));
    await drag.up();
    await tester.pumpAndSettle();
    expect(flow.level('body'), 5);
    expect(tester.takeException(), isNull);
  });

  for (final (name, category, style, axes) in [
    (
      'a sparkling wine',
      'wine',
      'sparkling_wine',
      ['sweetness', 'acidity', 'body', 'sparkling'],
    ),
    ('a whisky', 'whisky', null, ['sweetness', 'body', 'spice', 'peat']),
    ('a sake', 'sake', 'junmai', ['sweetness', 'acidity', 'umami', 'body']),
    (
      'a distilled soju',
      'korean_traditional',
      'distilled_soju',
      ['sweetness', 'body', 'spice'],
    ),
  ]) {
    testWidgets('$name is shown the gauges of its kind, in its words', (
      tester,
    ) async {
      final gauges = gaugesFor(category, style);
      await pump(tester, flowAt(SensoryPage.palate, gauges));
      final shown = tester
          .widgetList(
            find.byWidgetPredicate((widget) {
              final key = widget.key;
              return key is ValueKey<String> &&
                  key.value.startsWith('gauge-name:');
            }),
          )
          .map(
            (widget) => (widget.key! as ValueKey<String>).value.substring(11),
          );
      expect(shown, axes);
      for (final gauge in gauges.palate) {
        expect(find.text(gauge.label), findsOneWidget);
      }
      // The finish's gauges are asked on the page after.
      await pump(tester, flowAt(SensoryPage.finish, gauges));
      expect(
        find.byWidgetPredicate((widget) {
          final key = widget.key;
          return key is ValueKey<String> && key.value.startsWith('gauge-name:');
        }),
        findsNWidgets(gauges.finish.length),
      );
    });
  }

  SmallChip reviewChip(WidgetTester tester, String id) =>
      tester.widget<SmallChip>(find.byKey(ValueKey('review:$id')));

  testWidgets('the review lists the three groups that hold answers, a tap '
      'turns a chip to the burden look and a second back, and its button '
      'says 저장', (tester) async {
    final first = menu.keys.firstWhere((key) => key != 'oak');
    final flow = registry.createFlow(redWine)
      ..setRevisit(RevisitIntent.wantAgain)
      ..next()
      ..toggleAroma(first)
      ..toggleAroma('oak')
      ..next()
      ..chooseLevel('sweetness', 2)
      ..chooseLevel('tannin', 4)
      ..chooseLevel('finish_length', 4)
      ..chooseLevel('finish_character', 3)
      ..next()
      ..next();
    var completed = 0;
    await pump(tester, flow, complete: () => completed++);

    expect(find.text('아쉬운 점도 있었나요?'), findsOneWidget);
    expect(find.text(description), findsOneWidget);
    expect(find.text('아쉬웠던 부분도 적어 둘게요'), findsOneWidget);
    expect(find.text('건너뛰기'), findsNothing);
    expect(nextButton(tester).label, '저장');

    // The three groups, top to bottom, each with its answers as chips.
    final groups = {
      'nose': ('향', ['aroma:nose:$first', 'aroma:nose:oak']),
      'palate': ('맛과 질감', ['level:sweetness', 'level:tannin']),
      'finish': ('여운', ['level:finish_length', 'level:finish_character']),
    };
    var above = double.negativeInfinity;
    for (final MapEntry(key: name, value: (title, ids)) in groups.entries) {
      final section = find.byKey(ValueKey('review-section:$name'));
      // The finish's heading shares its word with its length gauge.
      expect(
        find.descendant(of: section, matching: find.text(title)).first,
        findsOneWidget,
      );
      expect(
        tester
            .widgetList<SmallChip>(
              find.descendant(of: section, matching: find.byType(SmallChip)),
            )
            .map((chip) => (chip.key! as ValueKey<String>).value),
        [for (final id in ids) 'review:$id'],
      );
      final top = tester.getTopLeft(section).dy;
      expect(top, greaterThan(above));
      above = top;
    }
    // An aroma by its picture and name; a gauge by its name and the words
    // of its step.
    AromaPicture picture(String id) =>
        reviewChip(tester, id).leading! as AromaPicture;
    expect(reviewChip(tester, 'aroma:nose:$first').label, word(first));
    expect(
      picture('aroma:nose:$first').chip.picture,
      OnboardingAromaChip(first).picture,
    );
    for (final (axis, name, term) in [
      ('sweetness', '당도', '살짝 달아요'),
      ('tannin', '탄닌', '꽤 떫고 탄탄해요'),
      ('finish_length', '여운', '꽤 오래 남아요'),
      ('finish_character', '끝맛', '무난하게 어우러져요'),
    ]) {
      expect(reviewChip(tester, 'level:$axis').label, name);
      expect(reviewChip(tester, 'level:$axis').detail, term);
      expect(reviewChip(tester, 'level:$axis').leading, isNull);
    }
    expect(reviewChip(tester, 'aroma:nose:oak').label, word('oak'));
    expect(
      picture('aroma:nose:oak').chip.picture,
      'assets/icons/aromas/oak.webp',
    );

    // Every chip starts plain.
    for (final chip in tester.widgetList<SmallChip>(find.byType(SmallChip))) {
      expect(chip.selected, isFalse);
    }
    const tannin = SensoryAnswerItem.level('tannin');
    const oak = SensoryAnswerItem.aroma('oak');
    await tap(tester, 'review:level:tannin');
    await tap(tester, 'review:aroma:nose:oak');
    expect(flow.isBurden(tannin), isTrue);
    expect(flow.isBurden(oak), isTrue);
    // A marked chip alone looks picked, and says so.
    for (final id in ['level:tannin', 'aroma:nose:oak']) {
      expect(reviewChip(tester, id).selected, isTrue);
    }
    expect(reviewChip(tester, 'level:sweetness').selected, isFalse);
    expect(
      find.bySemanticsLabel('탄닌 · 꽤 떫고 탄탄해요, 아쉬웠던 부분으로 표시됨'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('당도 · 살짝 달아요'), findsOneWidget);
    await tap(tester, 'review:aroma:nose:oak');
    expect(flow.isBurden(oak), isFalse);
    expect(reviewChip(tester, 'aroma:nose:oak').selected, isFalse);

    expect(completed, 0);
    await tap(tester, 'sensory-next');
    expect(completed, 1);
    expect(registry.readAnswers(flow)['sensory_palate_level'], [
      'level:sweetness:2:liked',
      'level:tannin:4:disliked',
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('aroma chips of the review that take a second row stand '
      'under the first without touching it', (tester) async {
    final picked = menu.keys.take(8).toList();
    final flow = registry.createFlow(redWine)
      ..setRevisit(RevisitIntent.wantAgain)
      ..next();
    for (final key in picked) {
      flow.toggleAroma(key);
    }
    flow
      ..next()
      ..next()
      ..next();
    await pump(tester, flow);

    final rects = [
      for (final key in picked)
        tester.getRect(find.byKey(ValueKey('review:aroma:nose:$key'))),
    ];
    final firstRow = rects.where((rect) => rect.top == rects.first.top);
    final secondRow = rects.where((rect) => rect.top > rects.first.top);
    expect(secondRow, isNotEmpty, reason: 'eight chips do not fit one row');
    // The room above and under a chip takes its taps, so the lines meet.
    expect(secondRow.first.top, firstRow.first.bottom);
    expect(
      firstRow.elementAt(1).left - firstRow.first.right,
      closeTo(SmallChip.gap, .01),
    );
  });

  testWidgets('a group with nothing answered is left out of the review, '
      'heading and all', (tester) async {
    final flow = flowAt(SensoryPage.palate)..chooseLevel('body', 5);
    flow
      ..next()
      ..next();
    expect(flow.current, SensoryPage.review);
    await pump(tester, flow);
    expect(find.byKey(const ValueKey('review-section:palate')), findsOneWidget);
    expect(find.text('맛과 질감'), findsOneWidget);
    for (final (name, title) in [('nose', '향'), ('finish', '여운')]) {
      expect(find.byKey(ValueKey('review-section:$name')), findsNothing);
      expect(find.text(title), findsNothing);
    }
    expect(find.byType(SmallChip), findsOneWidget);
    expect(reviewChip(tester, 'level:body').detail, '아주 진하고 무거워요');
  });

  testWidgets('a part asked again ends on the review of that part, with 이전 '
      'under it; left with nothing to review it ends on 완료', (tester) async {
    final flow = registry.createFlow(redWine, only: SensoryPart.palate)
      ..toggleAroma(menu.keys.first);
    var completed = 0;
    await pump(tester, flow, complete: () => completed++);
    expect(find.text('건너뛰기'), findsNothing);
    expect(nextButton(tester).label, '완료');
    expect(find.byKey(const ValueKey('sensory-back')), findsNothing);
    // The palate asks its gauges alone; no aromas.
    expect(find.byType(AromaFinder), findsNothing);

    await tap(tester, 'gauge:acidity:1');
    expect(nextButton(tester).label, '다음');
    await tap(tester, 'sensory-next');
    expect(completed, 0);
    expect(nextButton(tester).label, '저장');
    // The nose's aroma belongs to another part.
    expect(find.byKey(const ValueKey('review-section:nose')), findsNothing);
    expect(reviewChip(tester, 'level:acidity').detail, '거의 안 셔요');
    expect(find.text('이전'), findsOneWidget);
    await tap(tester, 'sensory-back');
    expect(flow.current, SensoryPage.palate);
    await tap(tester, 'sensory-next');
    await tap(tester, 'sensory-next');
    expect(completed, 1);

    // The nose asked again and left empty is kept as skipped.
    final nose = registry.createFlow(redWine, only: SensoryPart.aroma)
      ..chooseLevel('body', 3);
    await pump(tester, nose, complete: () => completed++);
    expect(nextButton(tester).label, '완료');
    expect(find.text(SensoryQuestionCopy.sensationRequired), findsNothing);
    await tap(tester, 'sensory-next');
    expect(nose.noseSkipped, isTrue);
    expect(completed, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last page that takes sensations is not left while the '
      'record holds none, and says so over its button', (tester) async {
    final note = find.text(SensoryQuestionCopy.sensationRequired);
    // The whole flow: the nose skipped and the palate page left empty; the
    // finish page is the last that takes sensations.
    final palate = flowAt(SensoryPage.palate);
    await pump(tester, palate);
    expect(note, findsNothing);
    expect(nextButton(tester).onPressed, isNotNull);
    final flow = flowAt(SensoryPage.finish);
    await pump(tester, flow);
    expect(note, findsOneWidget);
    expect(nextButton(tester).onPressed, isNull);
    await tap(tester, 'gauge:finish_length:3');
    expect(note, findsNothing);
    expect(nextButton(tester).onPressed, isNotNull);
    // A second tap on the chosen stop keeps it, and the page stays open.
    await tap(tester, 'gauge:finish_length:3');
    expect(flow.level('finish_length'), 3);
    expect(note, findsNothing);
    expect(nextButton(tester).onPressed, isNotNull);

    // A part asked again: it is not finished while it holds no answer.
    var completed = 0;
    final part = registry.createFlow(redWine, only: SensoryPart.palate);
    await pump(tester, part, complete: () => completed++);
    expect(part.level('body'), isNull);
    expect(note, findsOneWidget);
    expect(nextButton(tester).label, '완료');
    expect(nextButton(tester).onPressed, isNull);
    await tap(tester, 'gauge:body:3');
    expect(note, findsNothing);
    expect(nextButton(tester).onPressed, isNotNull);
    expect(completed, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the palate and the finish each have a page, the finish\'s '
      'heading over its gauges; a part asked again shows its own alone', (
    tester,
  ) async {
    final heading = find.text('여운은 어땠나요?');
    final lastPalate = redWine.palate.last.axis;
    final firstFinish = redWine.finish.first.axis;
    final flow = flowAt(SensoryPage.palate);
    await pump(tester, flow);
    expect(find.text('맛은 어땠나요?'), findsOneWidget);
    expect(heading, findsNothing);
    expect(find.byKey(ValueKey('gauge:$firstFinish:1')), findsNothing);
    await tap(tester, 'gauge:$lastPalate:2');
    await tap(tester, 'sensory-next');

    expect(flow.current, SensoryPage.finish);
    expect(find.text('맛은 어땠나요?'), findsNothing);
    expect(heading, findsOneWidget);
    expect(find.text(description), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(ValueKey('gauge-name:$firstFinish'))).dy,
      greaterThan(tester.getBottomLeft(find.text(description)).dy),
    );
    await tap(tester, 'gauge:$firstFinish:4');
    expect(flow.level(lastPalate), 2);
    expect(flow.level(firstFinish), 4);
    // 이전 is the app's back: the palate page comes back as it was.
    flow.back();
    await pump(tester, flow);
    expect(find.text('맛은 어땠나요?'), findsOneWidget);

    await pump(tester, registry.createFlow(redWine, only: SensoryPart.palate));
    expect(heading, findsNothing);
    expect(find.byKey(ValueKey('gauge:$firstFinish:1')), findsNothing);
    await pump(tester, registry.createFlow(redWine, only: SensoryPart.finish));
    expect(find.text('맛은 어땠나요?'), findsNothing);
    expect(heading, findsOneWidget);
    expect(find.byType(AromaFinder), findsNothing);
    expect(find.byKey(ValueKey('gauge:$firstFinish:1')), findsOneWidget);
    expect(find.byKey(ValueKey('gauge:$lastPalate:1')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
