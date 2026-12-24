import 'dart:convert';
import 'dart:io';

import 'gauge_definitions.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/sensory/sensory_gauges.dart';
import 'package:soolgyul/src/core/sensory/sensory_meanings.dart';
import 'package:soolgyul/src/features/onboarding/adaptive/onboarding_aroma_menu.dart';
import 'package:soolgyul/src/features/onboarding/data/question_kind.dart';
import 'package:soolgyul/src/features/onboarding/data/sensory_questionnaire_data.dart';

/// Reads a bundled JSON asset from the repository, relative to its root.
Map<String, dynamic> readJsonAsset(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// A deep copy, for tests that mutate a config without touching the original.
Map<String, dynamic> deepCopyJson(Map<String, dynamic> source) =>
    jsonDecode(jsonEncode(source)) as Map<String, dynamic>;

/// The questionnaires the server serves, by `category/kind` (an empty kind
/// for none): the shared fixture its own tests hold it to.
final _served = readJsonAsset(
  'supabase/functions/_tests/fixtures/questionnaires.json',
);

/// The questionnaire the server serves a drink of [category] and [kind]
/// (one of the shared fixture's).
Questionnaire servedQuestionnaire(String category, [String? kind]) =>
    Questionnaire.fromJson(
      deepCopyJson(_served['$category/${kind ?? ''}'] as Map<String, dynamic>),
    );

/// [servedQuestionnaire] as the questions draw it.
SensoryQuestionnaireData questionnaireData(String category, [String? kind]) =>
    SensoryQuestionnaireData.fromContract(
      servedQuestionnaire(category, kind),
      kind: QuestionKind(category: category, style: kind),
    );

/// The aroma menu the server gives a drink of [category] and [kind].
OnboardingAromaMenu aromaMenuFor(String category, [String? kind]) =>
    questionnaireData(category, kind).aromaMenu;

/// The questionnaire's gauge sheet, read as the server reads it.
SensoryGaugeDefinitions gaugeDefinitions() => SensoryGaugeDefinitions.fromJson(
  readJsonAsset('catalog/sensory/gauge-definitions.json'),
);

/// The gauges a drink of [category] and [style] is asked.
GaugeSet gaugesFor(String? category, [String? style]) =>
    gaugeDefinitions().forDrink(category, style);

/// The aromas a reader may pick, by their words, as the server offers them.
Map<String, String> offeredAromas() => <String, String>{
  for (final aroma in servedQuestionnaire('wine', 'red_wine').aromas)
    aroma.key: aroma.label,
};

/// The registry of every aroma a reader may pick.
SensoryMeaningRegistry sensoryRegistry() =>
    SensoryMeaningRegistry(aromaLabels: offeredAromas());
