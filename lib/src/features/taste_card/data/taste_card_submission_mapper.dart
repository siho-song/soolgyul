import '../../../core/catalog/drink_type.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../../core/sensory/sensory_meanings.dart';
import '../../../core/sensory/sensory_question_flow.dart';
import 'sensory_submission.dart';
import 'taste_card_gateway.dart';

abstract final class TasteCardSubmissionMapper {
  /// Shared submission path for onboarding and subsequent sensory records.
  static CreateTasteCardResultRequest fromSensoryFlow({
    required String idempotencyKey,
    String? anonymousSessionId,
    required DrinkSelection selection,
    required SensoryQuestionFlow flow,
    required SensoryMeaningRegistry registry,
    required String questionnaireVersion,
    Map<String, String> look = const <String, String>{},
  }) {
    if (selection.displayName.trim().isEmpty) {
      throw StateError('a record needs a drink name');
    }
    return CreateTasteCardResultRequest(
      idempotencyKey: idempotencyKey,
      anonymousSessionId: anonymousSessionId,
      questionnaireVersion: questionnaireVersion,
      alcoholIdentification: DrinkIdentification(
        alcoholItemId: selection.catalogId,
        alcoholNameSnapshot: selection.displayName.trim(),
        category: _category(selection.category),
        vintageYear: selection.vintageYear,
      ),
      answers: SensorySubmission.answers(flow: flow, registry: registry),
      look: look.isEmpty
          ? null
          : RecordLook(
              appearance: look['appearance'],
              appearanceTexture: look['appearance_texture'],
            ),
      palateAromas: flow.aromasAt(AromaStage.palate).toList(),
      finishAromas: flow.aromasAt(AromaStage.finish).toList(),
    );
  }
}

TasteCardCategory? _category(DrinkCategory category) => switch (category.type) {
  DrinkType.wine => TasteCardCategory.wine,
  DrinkType.whisky => TasteCardCategory.whisky,
  DrinkType.sake => TasteCardCategory.sake,
  DrinkType.koreanTraditional => TasteCardCategory.koreanTraditional,
  null => null,
};
