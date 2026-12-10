import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/sensory/revisit_intent.dart';
import 'package:soolgyul/src/core/sensory/sensory_gauges.dart';
import 'package:soolgyul/src/core/sensory/sensory_question_flow.dart';

import '../support/sensory_fixtures.dart';

void main() {
  final definitions = gaugeDefinitions();

  SensoryQuestionFlow create({
    String? category = 'wine',
    String? style = 'red_wine',
    SensoryPart? only,
  }) => SensoryQuestionFlow(
    aromaKeys: {'cherry', 'oak', 'vanilla', 'smoke'},
    gauges: definitions.forDrink(category, style),
    only: only,
  );

  const cherryOnNose = SensoryAnswerItem.aroma('cherry');
  const tannin = SensoryAnswerItem.level('tannin');

  test('the pages run revisit, nose, palate, finish, review, complete; only '
      'the revisit answer and the nose wait for an answer', () {
    final flow = create();
    expect(flow.current, SensoryPage.revisit);
    expect(flow.onFirstQuestion, isTrue);
    expect(flow.next, throwsStateError);
    flow.setRevisit(RevisitIntent.wantAgain);
    flow.next();

    expect(flow.current, SensoryPage.nose);
    expect(flow.canContinue, isFalse);
    expect(flow.next, throwsStateError);
    flow.toggleAroma('cherry');
    flow.next();

    // The palate and then the finish, each on its page, may be left as
    // they are.
    expect(flow.current, SensoryPage.palate);
    expect(flow.canContinue, isTrue);
    flow.next();
    expect(flow.current, SensoryPage.finish);
    expect(flow.canContinue, isTrue);
    flow.next();

    expect(flow.current, SensoryPage.review);
    expect(flow.onLastQuestion, isTrue);
    flow.next();
    expect(flow.current, SensoryPage.complete);
    expect(flow.pages, [
      SensoryPage.revisit,
      SensoryPage.nose,
      SensoryPage.palate,
      SensoryPage.finish,
      SensoryPage.review,
      SensoryPage.complete,
    ]);

    flow.back();
    expect(flow.current, SensoryPage.review);
    flow.back();
    expect(flow.current, SensoryPage.finish);
    flow.back();
    expect(flow.current, SensoryPage.palate);
    expect(flow.aromas, {'cherry'});
  });

  test('SKIP passes the nose with nothing picked, but the palate page is not '
      'left '
      'while nothing at all is sensed', () {
    final flow = create()..setRevisit(RevisitIntent.unsure);
    flow.next();
    flow.toggleAroma('cherry');
    flow.toggleBurden(cherryOnNose);
    flow.skipNose();
    expect(flow.noseSkipped, isTrue);
    expect(flow.aromas, isEmpty);
    expect(flow.isBurden(cherryOnNose), isFalse);
    expect(flow.canContinue, isTrue);

    // The palate page may be left empty; the finish page is the last that
    // takes a sensation, and the revisit answer alone makes no record.
    flow.next();
    expect(flow.current, SensoryPage.palate);
    expect(flow.waitsForSensation, isFalse);
    expect(flow.canContinue, isTrue);
    flow.next();
    expect(flow.current, SensoryPage.finish);
    expect(flow.hasSensation, isFalse);
    expect(flow.waitsForSensation, isTrue);
    expect(flow.canContinue, isFalse);
    expect(flow.next, throwsStateError);

    // One step on one gauge is enough, the palate's too.
    flow.chooseLevel('body', 4);
    expect(flow.waitsForSensation, isFalse);
    flow.next();
    expect(flow.current, SensoryPage.review);
    final gaugeOnly = create()..setRevisit(RevisitIntent.unsure);
    gaugeOnly
      ..next()
      ..skipNose()
      ..next()
      ..next()
      ..chooseLevel('finish_length', 3);
    expect(gaugeOnly.canContinue, isTrue);

    // A pick after the skip is an answer again.
    flow.back();
    flow.back();
    flow.back();
    flow.toggleAroma('oak');
    expect(flow.noseSkipped, isFalse);
  });

  test('a gauge holds one step, and a second tap on it keeps the step', () {
    final flow = create();
    expect(flow.level('sweetness'), isNull);
    flow.chooseLevel('sweetness', 2);
    expect(flow.level('sweetness'), 2);
    flow.chooseLevel('sweetness', 4);
    expect(flow.level('sweetness'), 4);
    flow.chooseLevel('sweetness', 4);
    expect(flow.level('sweetness'), 4);

    // A new record starts every gauge it asks in the middle.
    final started = create()..startGaugesInTheMiddle();
    expect(started.level('sweetness'), 3);
    expect(started.level('finish_length'), 3);
    expect(started.hasSensation, isTrue);

    // A red wine is not asked its bubbles, and a step is one of five.
    expect(() => flow.chooseLevel('sparkling', 3), throwsArgumentError);
    expect(() => flow.chooseLevel('sweetness', 0), throwsArgumentError);
    expect(() => flow.chooseLevel('sweetness', 6), throwsArgumentError);
  });

  test('the nose holds its aromas in the order picked', () {
    final flow = create();
    flow.toggleAroma('oak');
    flow.toggleAroma('cherry');
    expect(flow.aromas.toList(), ['oak', 'cherry']);

    flow.toggleAroma('oak');
    expect(flow.aromas, {'cherry'});
    expect(() => flow.toggleAroma('invented'), throwsArgumentError);
  });

  test('the review lists what was answered under three headings, every item '
      'liked until it is marked', () {
    final flow = create();
    expect(flow.reviewSections, SensoryReviewSection.values);
    for (final section in SensoryReviewSection.values) {
      expect(flow.reviewItems(section), isEmpty);
    }
    flow.toggleAroma('oak');
    flow.toggleAroma('cherry');
    // Chosen out of the kind's order, listed in it.
    flow.chooseLevel('tannin', 4);
    flow.chooseLevel('sweetness', 2);
    flow.chooseLevel('finish_character', 3);

    List<String> ids(SensoryReviewSection section) => [
      for (final item in flow.reviewItems(section)) item.id,
    ];
    expect(ids(SensoryReviewSection.nose), [
      'aroma:nose:oak',
      'aroma:nose:cherry',
    ]);
    expect(ids(SensoryReviewSection.palate), [
      'level:sweetness',
      'level:tannin',
    ]);
    expect(ids(SensoryReviewSection.finish), ['level:finish_character']);

    expect(flow.isBurden(tannin), isFalse);
    flow.toggleBurden(tannin);
    flow.toggleBurden(cherryOnNose);
    expect(flow.isBurden(tannin), isTrue);
    expect(flow.isBurden(cherryOnNose), isTrue);
    flow.toggleBurden(tannin);
    expect(flow.isBurden(tannin), isFalse);
    // Only an answer can be marked.
    expect(
      () => flow.toggleBurden(const SensoryAnswerItem.level('acidity')),
      throwsArgumentError,
    );
    expect(
      () => flow.toggleBurden(const SensoryAnswerItem.aroma('vanilla')),
      throwsArgumentError,
    );
  });

  test('changing a level or removing an aroma clears that item\'s burden '
      'mark and no other', () {
    final flow = create();
    flow.toggleAroma('cherry');
    flow.toggleAroma('oak');
    flow.chooseLevel('tannin', 5);
    flow.chooseLevel('sweetness', 1);
    const oak = SensoryAnswerItem.aroma('oak');
    const sweetness = SensoryAnswerItem.level('sweetness');
    for (final item in [cherryOnNose, oak, tannin, sweetness]) {
      flow.toggleBurden(item);
    }

    flow.chooseLevel('tannin', 3);
    expect(flow.level('tannin'), 3);
    expect(flow.isBurden(tannin), isFalse);
    flow.toggleAroma('cherry');
    flow.toggleAroma('cherry');
    expect(flow.aromas, {'oak', 'cherry'});
    expect(flow.isBurden(cherryOnNose), isFalse);

    expect(flow.isBurden(oak), isTrue);
    expect(flow.isBurden(sweetness), isTrue);
  });

  test('a part asked again walks its own page, then the review of that part '
      'alone', () {
    final flow = create(only: SensoryPart.palate);
    flow.toggleAroma('cherry');
    expect(flow.pages, [SensoryPage.palate, SensoryPage.complete]);
    expect(flow.onFirstQuestion, isTrue);
    expect(flow.onLastQuestion, isTrue);
    final finish = create(only: SensoryPart.finish);
    expect(finish.pages, [SensoryPage.finish, SensoryPage.complete]);

    flow.chooseLevel('body', 4);
    expect(flow.pages, [
      SensoryPage.palate,
      SensoryPage.review,
      SensoryPage.complete,
    ]);
    expect(flow.reviewSections, [SensoryReviewSection.palate]);

    // Asked again there is no SKIP: the nose may be left empty, as long as
    // the record holds something sensed elsewhere.
    final nose = create(only: SensoryPart.aroma);
    expect(nose.waitsForSensation, isTrue);
    expect(nose.canContinue, isFalse);
    nose.chooseLevel('body', 3);
    expect(nose.canContinue, isTrue);
    expect(create(only: SensoryPart.finish).reviewSections, [
      SensoryReviewSection.finish,
    ]);
  });

  test('a gauge without five steps is refused', () {
    expect(
      () => SensoryGauge(
        axis: 'sweetness',
        label: '당도',
        levels: const [GaugeLevel(term: '드라이')],
      ),
      throwsFormatException,
    );
  });

  test('a kind asked no finish gauges has no finish page: the palate is the '
      'last page that takes a sensation', () {
    final palateOnly = definitions.forDrink('wine', 'red_wine').palate;
    final flow = SensoryQuestionFlow(
      aromaKeys: {'cherry'},
      gauges: GaugeSet(palate: palateOnly, finish: const []),
    )..setRevisit(RevisitIntent.wantAgain);
    flow
      ..next()
      ..skipNose()
      ..next();
    expect(flow.pages, [
      SensoryPage.revisit,
      SensoryPage.nose,
      SensoryPage.palate,
      SensoryPage.complete,
    ]);
    expect(flow.waitsForSensation, isTrue);
    flow.chooseLevel(palateOnly.first.axis, 2);
    flow.next();
    expect(flow.current, SensoryPage.review);
  });
}
