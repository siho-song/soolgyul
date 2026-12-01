import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/contract/api.g.dart';
import '../../../core/sensory/sensory_gauges.dart';
import '../../../core/sensory/sensory_meanings.dart';
import '../../../core/supabase/time_limited_client.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../taste_card/data/taste_card_note_view_data.dart';
import '../adaptive/onboarding_aroma_menu.dart';
import 'aroma_chip_names.dart';
import 'dictionary_views.dart';

typedef SensoryQuestionnaireLoader =
    Future<SensoryQuestionnaireData> Function(DrinkSelection selection);

/// The questions a record of one drink asks, as the server chose them for
/// the drink's category and kind.
class SensoryQuestionnaireData {
  const SensoryQuestionnaireData({
    required this.version,
    required this.registry,
    required this.aromaMenu,
    required this.gauges,
    this.appearance = const [],
  });

  /// [questionnaire] as the questions draw it.
  factory SensoryQuestionnaireData.fromContract(
    Questionnaire questionnaire,
  ) => SensoryQuestionnaireData(
    version: questionnaire.version,
    registry: SensoryMeaningRegistry(
      aromaLabels: {
        for (final aroma in questionnaire.aromas) aroma.key: aroma.label,
      },
    ),
    aromaMenu: OnboardingAromaMenu([
      for (final group in questionnaire.aromaMenu)
        OnboardingAromaGroup(
          title: group.title,
          chips: [for (final key in group.aromaKeys) OnboardingAromaChip(key)],
        ),
    ]),
    gauges: GaugeSet(
      palate: [for (final gauge in questionnaire.gauges.palate) _gauge(gauge)],
      finish: [for (final gauge in questionnaire.gauges.finish) _gauge(gauge)],
    ),
    appearance: [for (final choice in questionnaire.look) _lookChoice(choice)],
  );

  /// The questionnaire's version, which the answers are sent under.
  final String version;

  final SensoryMeaningRegistry registry;

  /// The menu of the drink's category and kind, which the aroma question
  /// shows.
  final OnboardingAromaMenu aromaMenu;

  /// The gauges the drink's category and kind are asked.
  final GaugeSet gauges;

  /// The colour and texture the drink's kind may note, which a record asks
  /// beside 재음용 의사; empty for a kind that notes neither.
  final List<TasteCardNoteChoiceViewData> appearance;
}

SensoryGauge _gauge(QuestionGauge gauge) => SensoryGauge(
  axis: gauge.axis,
  label: gauge.label,
  levels: [
    for (final step in gauge.levels)
      GaugeLevel(term: step.term, hint: step.hint),
  ],
  ends: switch (gauge.ends) {
    [final low, final high] => (low, high),
    _ => null,
  },
);

TasteCardNoteChoiceViewData _lookChoice(LookChoice choice) =>
    TasteCardNoteChoiceViewData(
      field: choice.field.wire,
      label: choice.label,
      prompt: choice.prompt,
      options: [
        for (final option in choice.options)
          TasteCardNoteOptionViewData(
            key: option.key,
            label: option.label,
            swatch: switch (option.swatch) {
              // '#4E1D3B' as an opaque colour value.
              final hex? => 0xFF000000 | int.parse(hex.substring(1), radix: 16),
              null => null,
            },
            icon: option.icon,
          ),
      ],
    );

/// Asks the server for the questionnaire of the drink chosen. A failure
/// reaches the questions' retry.
SensoryQuestionnaireLoader sensoryQuestionnaireFrom(SoolgyulApi api) =>
    (selection) async {
      // The questions' page shows a bare spinner meanwhile, so a read's
      // limit ends the wait.
      final questionnaire = await api
          .getQuestionnaire(drinkId: selection.catalogId)
          .timeout(TimeLimitedClient.defaultReadLimit);
      final data = SensoryQuestionnaireData.fromContract(questionnaire);
      // A card drawn after it finds its aromas' pictures by these words.
      nameAromaChips(data.registry.aromaLabel, data.registry.aromaKeys);
      return data;
    };

/// The loader of an app given none, which has no server to ask.
Future<SensoryQuestionnaireData> noSensoryQuestionnaire(
  DrinkSelection selection,
) => Future.error(StateError('no questionnaire loader'));

/// The bundled gauge sheet, which a drink's page draws the bottle's levels
/// by.
Future<SensoryGaugeDefinitions>? _bundledGauges;

Future<SensoryGaugeDefinitions> bundledGaugeDefinitions() {
  if (_bundledGauges case final loading?) return loading;
  final loading = rootBundle
      .loadString('catalog/sensory/gauge-definitions.json', cache: false)
      .then(
        (text) => SensoryGaugeDefinitions.fromJson(
          Map<String, dynamic>.from(jsonDecode(text) as Map),
        ),
      );
  _bundledGauges = loading;
  // A failed read is tried again by the next drink page.
  loading.then<void>((_) {}, onError: (Object _) => _bundledGauges = null);
  return loading;
}

/// Names the aroma pictures by the bundled dictionary's words, so a card
/// opened before any questionnaire draws its aromas with their pictures. A
/// failed read is left to the first questionnaire, which names them too.
Future<void> readBundledAromaNames() async {
  try {
    final bytes = await rootBundle.load('catalog/dictionary/senses.json');
    final labels = await compute(_aromaLabels, bytes);
    nameAromaChips((key) => labels[key], labels.keys);
  } catch (_) {
    // Named by the first questionnaire.
  }
}

/// The dictionary's word of every aroma a reader may pick, by key.
/// Top-level so it can run on another isolate.
Map<String, String> _aromaLabels(ByteData bytes) => offeredAromaLabels(
  Map<String, dynamic>.from(
    jsonDecode(
          utf8.decode(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          ),
        )
        as Map,
  ),
);
