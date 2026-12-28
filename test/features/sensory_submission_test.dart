import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/core/sensory/revisit_intent.dart';
import 'package:soolgyul/src/core/sensory/sensory_meanings.dart';
import 'package:soolgyul/src/core/sensory/sensory_question_flow.dart';
import 'package:soolgyul/src/features/taste_card/data/sensory_submission.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_submission_mapper.dart';

import '../support/sensory_fixtures.dart';

const _namedDrink = DrinkSelection.catalogMatch(
  CatalogDrink(
    id: '30000000-0000-4000-8000-000000000001',
    displayName: '테스트 술',
    category: DrinkCategory.other,
  ),
);

void main() {
  late SensoryMeaningRegistry registry;
  late SensoryQuestionFlow flow;

  // A drink of no known kind is asked the three gauges of a wine.
  SensoryQuestionFlow newFlow() => registry.createFlow(gaugesFor(null));

  setUp(() {
    registry = sensoryRegistry();
    flow = newFlow()..setRevisit(RevisitIntent.wantAgain);
  });

  CreateTasteCardResultRequest submit({
    DrinkSelection selection = _namedDrink,
    String? anonymousSessionId,
    SensoryQuestionFlow? selectedFlow,
  }) => TasteCardSubmissionMapper.fromSensoryFlow(
    idempotencyKey: 'same-attempt-id',
    anonymousSessionId: anonymousSessionId,
    selection: selection,
    flow: selectedFlow ?? flow,
    registry: registry,
    questionnaireVersion: 'sensory-questionnaire-v2',
  );

  QuestionAnswer answer(String key) =>
      submit().answers.singleWhere((answer) => answer.questionKey == key);

  /// The body [request] goes out with, as createTasteCard sends it.
  Future<Map<String, Object?>> sent(
    CreateTasteCardResultRequest request,
  ) async {
    late Map<String, Object?> body;
    final api = SoolgyulApi((route, sending, {query = const {}}) async {
      body = sending;
      throw const ApiFailure(null);
    }, server: Uri.parse('https://example.test'));
    await expectLater(request.sendTo(api), throwsA(isA<ApiFailure>()));
    return jsonDecode(jsonEncode(body)) as Map<String, Object?>;
  }

  test('the app\'s submission is the wire the server is tested with', () async {
    for (final key in ['apple', 'pear']) {
      flow.toggleAroma(key);
    }
    flow.chooseLevel('sweetness', 2);
    flow.chooseLevel('acidity', 4);
    flow.chooseLevel('finish_length', 4);
    flow.chooseLevel('finish_character', 3);
    // What the review page marks as a burden.
    flow.toggleBurden(const SensoryAnswerItem.level('acidity'));

    final payload = await sent(
      TasteCardSubmissionMapper.fromSensoryFlow(
        idempotencyKey: '10000000-0000-4000-8000-000000000001',
        anonymousSessionId: 'sensory-test',
        selection: _namedDrink,
        flow: flow,
        registry: registry,
        questionnaireVersion: 'sensory-questionnaire-v2',
      ),
    );
    expect(payload['questionnaire_version'], 'sensory-questionnaire-v2');
    expect(
      (payload['answers'] as List).map((row) => row['question_key']),
      SensorySubmission.questionKeys,
    );
    // The Deno suite checks that the server accepts this same file.
    final sharedFixture = jsonDecode(
      File(
        'supabase/functions/_tests/fixtures/sensory_flutter_wire_v2.json',
      ).readAsStringSync(),
    );
    expect(payload, sharedFixture);
  });

  test('a wine\'s typed year goes with the drink; none, and the key is left '
      'out', () async {
    final plain = await sent(submit());
    expect(
      (plain['alcohol_identification']! as Map).containsKey('vintage_year'),
      isFalse,
    );
    final dated = await sent(submit(selection: _namedDrink.withVintage(2018)));
    expect((dated['alcohol_identification']! as Map)['vintage_year'], 2018);
  });

  test('the aromas of the palate and the finish go beside the answers, in '
      'the order picked, and never among them', () async {
    flow
      ..toggleAroma('cherry')
      ..toggleAromaAt(AromaStage.palate, 'vanilla')
      ..toggleAromaAt(AromaStage.palate, 'smoke')
      ..toggleAromaAt(AromaStage.finish, 'cherry');
    final body = await sent(submit());
    expect(body['palate_aromas'], ['vanilla', 'smoke']);
    expect(body['finish_aromas'], ['cherry']);
    expect(
      (body['answers']! as List)
          .expand((answer) => (answer as Map)['selected_option_keys'] as List)
          .where((key) => (key as String).startsWith('aroma:')),
      ['aroma:nose:cherry:liked'],
    );
    final plain = await sent(
      submit(
        selectedFlow: newFlow()
          ..setRevisit(RevisitIntent.wantAgain)
          ..toggleAroma('cherry'),
      ),
    );
    expect(plain.containsKey('palate_aromas'), isFalse);
    expect(plain.containsKey('finish_aromas'), isFalse);
  });

  test('only answered questions are sent: nothing left empty becomes '
      'unknown, absence, neutral or dislike', () {
    final request = submit();
    expect(request.answers, hasLength(1));
    expect(request.answers.single.questionKey, 'sensory_revisit');
    expect(request.answers.single.selectedOptionKeys, ['revisit:wantAgain']);

    flow.chooseLevel('body', 3);
    expect(submit().answers.map((answer) => answer.toJson()), [
      {
        'question_key': 'sensory_revisit',
        'selected_option_keys': ['revisit:wantAgain'],
      },
      {
        'question_key': 'sensory_palate_level',
        'selected_option_keys': ['level:body:3:liked'],
        'touched': {'body': true},
      },
    ]);
  });

  test('a skipped nose is sent as its own answer, and a pick replaces it', () {
    flow.skipNose();
    expect(answer('sensory_nose_aroma').selectedOptionKeys, ['nose:unsure']);
    flow.toggleAroma('apple');
    expect(answer('sensory_nose_aroma').selectedOptionKeys, [
      'aroma:nose:apple:liked',
    ]);
  });

  test(
    'request snapshots are detached from later answer edits and immutable',
    () {
      flow.toggleAroma('vanilla');
      final request = submit();
      String answers() =>
          jsonEncode([for (final answer in request.answers) answer.toJson()]);
      final before = answers();
      flow.skipNose();
      expect(answers(), before);
      expect(() => request.answers.clear(), throwsUnsupportedError);
      expect(
        () => request.answers.last.selectedOptionKeys.clear(),
        throwsUnsupportedError,
      );
      expect(answer('sensory_nose_aroma').selectedOptionKeys, ['nose:unsure']);
    },
  );

  test(
    'anonymous and authenticated paths use the same raw answers and identification',
    () {
      const selection = DrinkSelection.catalogMatch(
        CatalogDrink(
          id: 'catalog-item-id',
          displayName: '카탈로그 술',
          category: DrinkCategory.whiteWine,
        ),
      );
      final anonymous = submit(
        selection: selection,
        anonymousSessionId: 'session',
      );
      final authenticated = submit(selection: selection);
      expect(
        anonymous.answers.map((a) => a.toJson()),
        authenticated.answers.map((a) => a.toJson()),
      );
      expect(anonymous.anonymousSessionId, 'session');
      expect(authenticated.anonymousSessionId, isNull);
      expect(
        authenticated.alcoholIdentification.toJson(),
        anonymous.alcoholIdentification.toJson(),
      );
      expect(
        authenticated.alcoholIdentification.toJson()['alcohol_item_id'],
        'catalog-item-id',
      );
      expect(authenticated.alcoholIdentification.toJson()['category'], 'wine');
    },
  );

  test('required answers and drink name fail closed before submission', () {
    expect(() => submit(selectedFlow: newFlow()), throwsStateError);
    expect(
      () => submit(
        selection: const DrinkSelection.catalogMatch(
          CatalogDrink(
            id: 'blank',
            displayName: '  ',
            category: DrinkCategory.other,
          ),
        ),
      ),
      throwsStateError,
    );
  });
}
