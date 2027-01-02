import 'package:flutter/material.dart';

import '../../../../core/sensory/sensory_gauges.dart';
import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_knob_gauge.dart';

/// The gauges of a page, one under another, in the order the kind is asked
/// them.
class SensoryGaugeList extends StatelessWidget {
  const SensoryGaugeList({
    required this.gauges,
    required this.levelOf,
    required this.onChoose,
    super.key,
  });

  final List<SensoryGauge> gauges;

  /// The step chosen on an axis; null while none is.
  final int? Function(String axis) levelOf;

  /// A tap on the selected step clears it. Dragging always selects.
  final void Function(String axis, int? level) onChoose;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, gauge) in gauges.indexed)
        Padding(
          padding: EdgeInsets.only(top: index == 0 ? 0 : AppSpacing.lg),
          child: SensoryGaugeRow(
            gauge: gauge,
            level: levelOf(gauge.axis),
            onChoose: (level) => onChoose(gauge.axis, level),
          ),
        ),
    ],
  );
}

/// One gauge of the drink on the app's knob gauge, saying the chosen step in
/// everyday words.
class SensoryGaugeRow extends StatelessWidget {
  const SensoryGaugeRow({
    required this.gauge,
    required this.level,
    required this.onChoose,
    super.key,
  });

  final SensoryGauge gauge;

  /// The step chosen, 1 to 5; null while none is.
  final int? level;

  /// The chosen step, or null to clear the answer.
  final ValueChanged<int?> onChoose;

  @override
  Widget build(BuildContext context) => AppKnobGauge(
    id: gauge.axis,
    label: gauge.label,
    level: level,
    ends:
        gauge.ends ??
        (gauge.levelAt(1).term, gauge.levelAt(SensoryGauge.steps).term),
    wordAt: gauge.wordAt,
    onChoose: onChoose,
  );
}
