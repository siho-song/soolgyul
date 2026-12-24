import '../../../../core/sensory/revisit_intent.dart';
import '../../../../core/sensory/sensory_question_flow.dart';

/// 감각 질문 각 단계의 제목과 설명 문구입니다. 첫 기록과 그 뒤의 기록이
/// 같은 문구를 씁니다.
class SensoryQuestionCopy {
  const SensoryQuestionCopy(this.page);

  final SensoryPage page;

  /// Over the button of the last page that takes sensations, while the
  /// record holds none.
  static const sensationRequired = '향, 맛, 여운 중 하나 이상은 골라 주세요.';

  String get title => switch (page) {
    SensoryPage.revisit => RevisitQuestion.title,
    SensoryPage.nose => '어떤 향이 났나요?',
    SensoryPage.palate => '맛은 어땠나요?',
    SensoryPage.finish => '여운은 어땠나요?',
    SensoryPage.review => '아쉬운 점도 있었나요?',
    // The flow leaves for the card on reaching this step; nothing is shown.
    SensoryPage.complete => '',
  };

  String get description => page == SensoryPage.complete ? '' : '저에게 살짝 알려 주세요';
}
