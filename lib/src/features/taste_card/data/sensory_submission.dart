import '../../../core/sensory/sensory_meanings.dart';
import '../../../core/sensory/sensory_question_flow.dart';
import '../../../core/contract/api.g.dart' show QuestionAnswer;

/// Raw answer keys for the published sensory questionnaire. Interpretation
/// remains on the server: no client-computed meaning, intensity or preference is
/// added to the answer wire format.
abstract final class SensorySubmission {
  static const questionKeys = SensoryQuestionKeys.all;

  /// The questions answered, each with its chosen option keys. 재음용 의사
  /// is always among them; a question left empty is not sent.
  static List<QuestionAnswer> answers({
    required SensoryQuestionFlow flow,
    required SensoryMeaningRegistry registry,
  }) {
    if (flow.revisit == null) {
      throw StateError('the revisit answer is missing');
    }
    final grouped = registry.readAnswers(flow);
    final touched = registry.touches(flow);
    return List.unmodifiable([
      for (final key in questionKeys)
        if (grouped[key]!.isNotEmpty)
          QuestionAnswer(
            questionKey: key,
            touched: touched[key],
            selectedOptionKeys: List.unmodifiable(grouped[key]!),
          ),
    ]);
  }
}
