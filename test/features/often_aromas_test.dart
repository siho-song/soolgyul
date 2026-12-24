import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/sensory/gauge_step_words.dart';
import 'package:soolgyul/src/features/onboarding/data/often_aromas.dart';
import 'package:soolgyul/src/features/onboarding/data/question_kind.dart';
import 'package:soolgyul/src/features/onboarding/data/sensory_questionnaire_data.dart';

import '../support/sensory_fixtures.dart';

/// Every questionnaire the server serves: its 주종, kind and data.
final _served = <(String, String?, SensoryQuestionnaireData)>[
  for (final key in readJsonAsset(
    'supabase/functions/_tests/fixtures/questionnaires.json',
  ).keys)
    if (key.split('/') case [
      final category,
      final style,
    ] when category.isNotEmpty)
      (
        category,
        style.isEmpty ? null : style,
        questionnaireData(category, style.isEmpty ? null : style),
      ),
];

void main() {
  test('the aromas brought are the commonest of the kind\'s bottles that its '
      'menu offers, twelve of them, in the menu\'s order', () {
    final kinds =
        readJsonAsset('catalog/dictionary/kind_spreads.json')['kinds']
            as Map<String, dynamic>;
    expect(_served, isNotEmpty);
    for (final (category, style, data) in _served) {
      final menu = data.aromaMenu.keys.toList();
      final brought = oftenAromas(data.kind, data.aromaMenu);
      final reason = '$category/$style';
      expect(
        brought,
        hasLength(
          menu.toSet().length < oftenAromaCount
              ? menu.toSet().length
              : oftenAromaCount,
        ),
        reason: reason,
      );
      expect(menu.where(brought.contains).toSet().toList(), brought);
      final counted =
          (kinds[style] ?? kinds[category]) as Map<String, dynamic>?;
      final counts = (counted?['aromas'] as Map<String, dynamic>? ?? const {})
          .cast<String, num>();
      final common = counts.keys.where(menu.contains).toList()
        ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
      final least = common.length < oftenAromaCount
          ? 0
          : counts[common[oftenAromaCount - 1]]!;
      expect(
        brought,
        containsAll(common.where((key) => counts[key]! > least)),
        reason: reason,
      );
    }
  });

  test('every gauge the server asks has everyday words for its five steps', () {
    for (final (category, style, data) in _served) {
      for (final gauge in [...data.gauges.palate, ...data.gauges.finish]) {
        final words = gaugeStepWords(data.kind.words, gauge.axis);
        expect(words, hasLength(5), reason: '$category/$style ${gauge.axis}');
        expect([
          for (var step = 1; step <= 5; step++) gauge.wordAt(step),
        ], words);
      }
    }
  });

  test('the questions name the drink by its kind, or else its 주종', () {
    for (final (category, style, name) in [
      ('wine', 'red_wine', '레드 와인'),
      ('wine', null, '와인'),
      ('whisky', 'single_malt', '위스키'),
      ('korean_traditional', 'takju', '전통주'),
      ('korean_traditional', 'distilled_soju', '소주'),
      (null, null, '이런 술'),
    ]) {
      expect(QuestionKind(category: category, style: style).name, name);
    }
  });
}
