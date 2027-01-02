import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/state/sensory_session.dart';
import 'package:soolgyul/src/core/sensory/revisit_intent.dart';
import 'package:soolgyul/src/core/sensory/sensory_question_flow.dart';

import '../support/sensory_fixtures.dart';

void main() {
  test('a chosen three survives drafts, omitted axes stay empty on resume', () {
    final data = questionnaireData('wine', 'red_wine');
    final session = SensorySession();
    final flow = session.startFlow(data);
    final before = session.currentFingerprint();
    expect(flow.hasSensation, isFalse);
    flow.chooseLevel('body', 3);
    expect(session.currentFingerprint(), isNot(before));
    final again = SensorySession()
      ..resumeWith(
        answers: session.keptAnswers,
        page: SensoryPage.nose,
        look: const {},
      );
    final back = again.startFlow(data);
    expect(back.level('body'), 3);
    expect(back.level('acidity'), isNull);
    expect(again.currentFingerprint(), session.currentFingerprint());
    final legacy = SensorySession()
      ..resumeWith(
        answers: ['level:body:3:liked'],
        page: SensoryPage.nose,
        look: const {},
      );
    final old = legacy.startFlow(data);
    expect(old.level('body'), 3);
    expect(old.level('finish_length'), isNull);
  });

  test('the aromas of the palate and the finish are kept on the phone with '
      'the answers, come back with them, and change what is sent', () {
    final data = questionnaireData('wine', 'red_wine');
    final session = SensorySession();
    final flow = session.startFlow(data)
      ..setRevisit(RevisitIntent.wantAgain)
      ..toggleAroma('cherry');
    final before = session.currentFingerprint();
    flow.toggleAromaAt(AromaStage.palate, 'vanilla');
    flow.toggleAromaAt(AromaStage.finish, 'smoke');
    // Sent with the card, so a change is another request.
    expect(session.currentFingerprint(), isNot(before));
    final kept = session.keptAnswers;
    expect(kept, containsAll(['aroma:palate:vanilla', 'aroma:finish:smoke']));

    final again = SensorySession()
      ..resumeWith(answers: kept, page: SensoryPage.nose, look: const {});
    final back = again.startFlow(data);
    expect(back.aromas, ['cherry']);
    expect(back.aromasAt(AromaStage.palate), ['vanilla']);
    expect(back.aromasAt(AromaStage.finish), ['smoke']);
    expect(back.current, SensoryPage.nose);
  });
}
