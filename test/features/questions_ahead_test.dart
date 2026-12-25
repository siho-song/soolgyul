import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/onboarding/data/questions_ahead.dart';
import 'package:soolgyul/src/features/onboarding/data/sensory_questionnaire_data.dart';

import '../support/app_test_harness.dart';

void main() {
  DrinkSelection drink(String id) => DrinkSelection.catalogMatch(
    CatalogDrink(id: id, displayName: id, category: DrinkCategory.redWine),
  );

  test('questions asked ahead are the ones the page takes, once', () async {
    final asked = <String>[];
    final ahead = QuestionsAhead((selection) {
      asked.add(selection.catalogId);
      return loadTestSensoryQuestionnaire(selection);
    });
    ahead
      ..ask(drink('a'))
      ..ask(drink('a'));
    expect(asked, ['a']);
    await ahead.take(drink('a'));
    expect(asked, ['a']);
    // The next record of the same drink asks the server again.
    await ahead.take(drink('a'));
    expect(asked, ['a', 'a']);
    ahead.ask(drink('b'));
    await ahead.take(drink('c'));
    expect(asked, ['a', 'a', 'b', 'c']);
  });

  test(
    'a failure waits for the page that takes it, and a retry asks anew',
    () async {
      var asked = 0;
      final ahead = QuestionsAhead(
        (selection) => asked++ == 0
            ? Future<SensoryQuestionnaireData>.error(TimeoutException('slow'))
            : loadTestSensoryQuestionnaire(selection),
      );
      ahead.ask(drink('a'));
      await pumpEventQueue();
      await expectLater(
        ahead.take(drink('a')),
        throwsA(isA<TimeoutException>()),
      );
      await ahead.take(drink('a'));
      expect(asked, 2);
    },
  );
}
