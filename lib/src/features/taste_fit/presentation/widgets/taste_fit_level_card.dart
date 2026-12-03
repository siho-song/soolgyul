import 'package:flutter/material.dart';

import '../../data/taste_fit_verdict.dart';

import '../../../../widgets/app_surface.dart';
import '../../../../widgets/step_scale.dart';

/// The bottle's levels on the page with no box, drawn as the 테이스팅 노트
/// draws a record's: each on the gauge the server gives the drink's kind,
/// under that gauge's name and end words, in the questionnaire's order.
class TasteFitLevelCard extends StatelessWidget {
  const TasteFitLevelCard({required this.gauges, super.key});

  /// The bottle's levels on the gauges a record of its kind is asked, in
  /// the questionnaire's order and words.
  final List<TasteFitGauge> gauges;

  List<StepGaugeRow> get rows => <StepGaugeRow>[
    for (final gauge in gauges)
      (
        label: gauge.label,
        level: gauge.level.clamp(1, 5),
        ends: switch (gauge.ends) {
          [final low, final high] => (low, high),
          _ => null,
        },
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final rows = this.rows;
    if (rows.isEmpty) return const SizedBox.shrink();
    return AppSection(
      child: StepGaugeRows(keyPrefix: 'taste-fit-level-', rows: rows),
    );
  }
}
