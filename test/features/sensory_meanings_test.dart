import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/sensory/revisit_intent.dart';
import 'package:soolgyul/src/core/sensory/sensory_meanings.dart';
import 'package:soolgyul/src/core/sensory/sensory_question_flow.dart';

import '../support/sensory_fixtures.dart';

void main() {
  final offered = offeredAromas();
  final registry = SensoryMeaningRegistry(aromaLabels: offered);
  final redWine = gaugesFor('wine', 'red_wine');

  test('the aromas offered are the ones given, each under its own word', () {
    expect(registry.aromaKeys, offered.keys.toSet());
    // A fruit, a wood note, a smoke note, a flower and a Korean term.
    for (final key in ['cherry', 'vanilla', 'smoke', 'jasmine', 'nuruk']) {
      expect(registry.aromaLabel(key), offered[key]);
    }
    expect(registry.aromaLabel('invented'), isNull);
  });

  test('a flow reads into the stored option keys by question, and nothing '
      'left empty is filled in', () {
    final flow = registry.createFlow(redWine);
    expect(registry.readAnswers(flow), {
      for (final key in SensoryQuestionKeys.all) key: isEmpty,
    });

    flow.setRevisit(RevisitIntent.wouldAcceptAgain);
    flow.toggleAroma('cherry');
    flow.chooseLevel('tannin', 5);
    flow.toggleBurden(const SensoryAnswerItem.level('tannin'));
    flow.toggleAroma('smoke');
    flow.toggleBurden(const SensoryAnswerItem.aroma('smoke'));
    expect(registry.readAnswers(flow), {
      'sensory_revisit': ['revisit:wouldAcceptAgain'],
      'sensory_nose_aroma': [
        'aroma:nose:cherry:liked',
        'aroma:nose:smoke:disliked',
      ],
      'sensory_palate_level': ['level:tannin:5:disliked'],
      'sensory_finish_level': isEmpty,
    });

    // A changed answer leaves nothing of the old one behind.
    flow.chooseLevel('tannin', 2);
    flow.skipNose();
    final changed = registry.readAnswers(flow);
    expect(changed['sensory_nose_aroma'], ['nose:unsure']);
    expect(changed['sensory_palate_level'], ['level:tannin:2:liked']);
  });

  test('stored answers are marked in a flow again; an aroma no longer '
      'offered and a gauge the kind is not asked are left out', () {
    final stored = [
      'revisit:doNotWantAgain',
      'aroma:nose:cherry:disliked',
      'level:sweetness:2:liked',
      'level:tannin:4:disliked',
      'level:finish_length:5:liked',
      // What this app cannot place: the aroma pickers of the mouth and
      // after swallowing are asked no more.
      'aroma:palate:vanilla:liked',
      'aroma:finish:smoke:disliked',
      'aroma:nose:retired_aroma:liked',
      'level:peat:4:liked',
      'level:sweetness:9:liked',
      'reaction:taste:sweetness:liked',
    ];
    final flow = registry.createFlow(redWine, only: SensoryPart.palate);
    registry.restoreAnswers(flow, stored);
    expect(flow.revisit, RevisitIntent.doNotWantAgain);
    expect(registry.readAnswers(flow), {
      'sensory_revisit': ['revisit:doNotWantAgain'],
      'sensory_nose_aroma': ['aroma:nose:cherry:disliked'],
      'sensory_palate_level': [
        'level:sweetness:2:liked',
        'level:tannin:4:disliked',
      ],
      'sensory_finish_level': ['level:finish_length:5:liked'],
    });

    // An aroma no longer offered (the server gives a folded one as the word
    // it is shown as) is left out.
    final folded = registry.createFlow(redWine);
    registry.restoreAnswers(folded, [
      'aroma:nose:red_cherry:disliked',
      'aroma:nose:cherry:disliked',
    ]);
    expect(folded.aromas, {'cherry'});
    expect(registry.aromaLabel('cherry'), '체리');
    expect(registry.aromaLabel('red_cherry'), isNull);
    final reread = registry.readAnswers(folded);
    expect(reread['sensory_nose_aroma'], ['aroma:nose:cherry:disliked']);

    final skipped = registry.createFlow(redWine);
    registry.restoreAnswers(skipped, ['nose:unsure']);
    expect(skipped.noseSkipped, isTrue);
    expect(SensoryQuestionKeys.of(SensoryPart.palate), [
      'sensory_palate_level',
    ]);
  });

  test('the aromas of the palate and the finish are kept beside the answers '
      'and read back, never sent as answers or counted as sensed', () {
    final flow = registry.createFlow(redWine)
      ..setRevisit(RevisitIntent.wantAgain)
      ..toggleAromaAt(AromaStage.palate, 'vanilla')
      ..toggleAromaAt(AromaStage.palate, 'cherry')
      ..toggleAromaAt(AromaStage.finish, 'smoke');
    expect(flow.hasSensation, isFalse);
    expect(flow.aromas, isEmpty);
    expect(registry.readAnswers(flow)['sensory_nose_aroma'], isEmpty);
    expect(
      flow.reviewItems(SensoryReviewSection.nose),
      isEmpty,
      reason: 'no burden is asked of them',
    );
    final kept = registry.keptStageAromas(flow);
    expect(kept, [
      'aroma:palate:vanilla',
      'aroma:palate:cherry',
      'aroma:finish:smoke',
    ]);

    final back = registry.createFlow(redWine);
    registry.restoreAnswers(back, [
      ...kept,
      'aroma:nose:jasmine:liked',
      // An aroma not offered, or a stage unknown, is left out.
      'aroma:palate:invented',
      'aroma:mouth:cherry',
    ]);
    expect(back.aromasAt(AromaStage.palate), ['vanilla', 'cherry']);
    expect(back.aromasAt(AromaStage.finish), ['smoke']);
    expect(back.aromas, ['jasmine']);

    // A second tap unpicks, at its own stage only.
    back.toggleAromaAt(AromaStage.palate, 'vanilla');
    expect(back.aromasAt(AromaStage.palate), ['cherry']);
    expect(back.aromasAt(AromaStage.finish), ['smoke']);
    expect(
      () => back.toggleAromaAt(AromaStage.finish, 'invented'),
      throwsArgumentError,
    );
  });
}
