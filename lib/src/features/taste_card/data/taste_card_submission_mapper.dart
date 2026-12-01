import '../../catalog/data/catalog_drink.dart';
import '../../../core/sensory/sensory_meanings.dart';
import '../../../core/sensory/sensory_question_flow.dart';
import 'sensory_submission.dart';
import 'taste_card_wire_requests.dart';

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
      alcoholIdentification: AlcoholIdentificationInput.catalogMatch(
        alcoholItemId: selection.catalogId,
        alcoholNameSnapshot: selection.displayName.trim(),
        category: _category(selection.category),
      ),
      answers: SensorySubmission.answers(flow: flow, registry: registry),
      // The note and the photo are added to the record after the card.
      q7FreeText: null,
      photoAssetId: null,
      look: look,
    );
  }
}

String? _category(DrinkCategory category) => category.type?.key;
