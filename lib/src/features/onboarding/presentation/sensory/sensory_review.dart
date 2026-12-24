import 'package:flutter/material.dart';

import '../../../../core/sensory/sensory_question_flow.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../widgets/aroma_chips.dart';
import '../widgets/aroma_picture.dart';

/// The review page: every answer of the pages before it as a small chip,
/// under the heading of where it was answered: an aroma by its picture and
/// name, a gauge by its name and the words of its step. A heading with
/// nothing answered is left out. Each chip starts plain; a tap marks it as a
/// burden and a second tap takes the mark away. Any number may be marked.
class SensoryReview extends StatelessWidget {
  const SensoryReview({
    required this.flow,
    required this.aromaLabel,
    required this.onChanged,
    super.key,
  });

  final SensoryQuestionFlow flow;

  /// The dictionary word for an aroma.
  final String Function(String key) aromaLabel;

  /// Runs the flow change and redraws the question around it.
  final void Function(VoidCallback update) onChanged;

  static const _titles = {
    SensoryReviewSection.nose: '향',
    SensoryReviewSection.palate: '맛과 질감',
    SensoryReviewSection.finish: '여운',
  };

  static final _heading = AppTextStyles.sectionAction.copyWith(
    fontWeight: FontWeight.w600,
    color: AppQuestionColors.quietText,
  );

  Widget _chip(SensoryAnswerItem item) {
    final gauge = item.isAroma ? null : flow.gauges.of(item.key)!;
    final level = item.isAroma ? null : flow.level(item.key)!;
    final spoken = gauge?.chipLabel(level!) ?? aromaLabel(item.key);
    final burden = flow.isBurden(item);
    return SmallChip(
      key: ValueKey('review:${item.id}'),
      label: gauge?.label ?? aromaLabel(item.key),
      detail: gauge?.wordAt(level!),
      leading: item.isAroma
          ? AromaPicture.ofKey(item.key, size: aromaChipPictureSize)
          : null,
      selected: burden,
      semanticLabel: burden ? '$spoken, 아쉬웠던 부분으로 표시됨' : spoken,
      onPressed: () => onChanged(() => flow.toggleBurden(item)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = [
      for (final section in flow.reviewSections)
        if (flow.reviewItems(section) case final items when items.isNotEmpty)
          (section, items),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, (section, items)) in sections.indexed)
          Padding(
            key: ValueKey('review-section:${section.name}'),
            padding: EdgeInsets.only(
              top: index == 0 ? AppSpacing.xs : AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(_titles[section]!, style: _heading),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: SmallChip.gap,
                  children: items.map(_chip).toList(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
