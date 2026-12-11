import 'package:flutter/material.dart';

import '../../../../core/sensory/sensory_question_flow.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_segments.dart';
import '../../adaptive/onboarding_aroma_menu.dart';
import 'aroma_picker.dart';

/// The palate's or the finish's part of the questions as two tabs: its
/// gauges first, then 느낀 향, the aromas felt there, picked with the
/// questionnaire's own aroma picker. The tabs are a pill control, so they
/// never read as the picker's line of family tabs under them. 느낀 향 may be
/// left empty: it says (선택) until something is picked, then the count.
///
/// The aromas are no answers: they are kept on the record's tasting note
/// and nothing reads them into the card.
class StageAromaTabs extends StatefulWidget {
  const StageAromaTabs({
    required this.stage,
    required this.gaugesLabel,
    required this.gauges,
    required this.selected,
    required this.onToggle,
    required this.menu,
    required this.label,
    this.showAll = false,
    super.key,
  }) : assert(stage != AromaStage.nose);

  /// The palate or the finish.
  final AromaStage stage;

  /// The first tab's name: 맛과 질감, 여운.
  final String gaugesLabel;

  /// The page's gauges, shown under the first tab.
  final Widget gauges;

  /// The aromas picked at [stage], in the order picked; a live view.
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final OnboardingAromaMenu menu;
  final String Function(String key) label;

  /// Every chip of a family at once, as the tasting note shows them.
  final bool showAll;

  /// The line under 느낀 향 that says what it asks.
  static String hintOf(AromaStage stage) => switch (stage) {
    AromaStage.finish => '삼킨 뒤에 남은 향이 있다면 골라 주세요.',
    _ => '마실 때 입안에서 느낀 향이 있다면 골라 주세요.',
  };

  @override
  State<StageAromaTabs> createState() => _StageAromaTabsState();
}

class _StageAromaTabsState extends State<StageAromaTabs> {
  var _aromasShown = false;

  String get _name => widget.stage.name;

  @override
  Widget build(BuildContext context) {
    final count = widget.selected.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSegments<bool>(
          key: ValueKey('stage-tabs:$_name'),
          options: const [false, true],
          selected: _aromasShown,
          segmentKey: (aromas) =>
              ValueKey('stage-tab:$_name:${aromas ? 'aromas' : 'gauges'}'),
          label: (aromas) => !aromas
              ? widget.gaugesLabel
              : count == 0
              ? '느낀 향 (선택)'
              : '느낀 향 $count',
          onChanged: (aromas) => setState(() => _aromasShown = aromas),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (!_aromasShown)
          widget.gauges
        else ...[
          Text(
            StageAromaTabs.hintOf(widget.stage),
            key: ValueKey('stage-hint:$_name'),
            style: AppTextStyles.onboardingBody.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          AromaPicker(
            selected: widget.selected,
            onToggle: widget.onToggle,
            keyPrefix: 'aroma:$_name:',
            menu: widget.menu,
            label: widget.label,
            showAll: widget.showAll,
          ),
        ],
      ],
    );
  }
}
