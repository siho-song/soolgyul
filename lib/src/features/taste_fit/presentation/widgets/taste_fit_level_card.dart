import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/bottle_page.dart';
import '../../../../widgets/app_card.dart';
import '../../../../widgets/app_knob_gauge.dart';
import '../../../../widgets/gauge_lines.dart';
import '../../data/taste_fit_verdict.dart';

/// The bottle's levels on a white card, one a line: each on the gauge the
/// server gives the drink's kind, under that gauge's name and end words, in
/// the questionnaire's order. The end word a level leans to is darker.
class TasteFitLevelCard extends StatelessWidget {
  const TasteFitLevelCard({required this.gauges, super.key});

  /// The bottle's levels on the gauges a record of its kind is asked, in
  /// the questionnaire's order and words.
  final List<TasteFitGauge> gauges;

  List<GaugeLine> get lines => <GaugeLine>[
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
    final lines = this.lines;
    if (lines.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: AppCard.decoration.copyWith(
        borderRadius: BorderRadius.circular(AppRadii.compactCard),
      ),
      child: GaugeLines(
        lines: lines,
        lineHeight: BottlePage.gaugeLine,
        markEnd: true,
        barOf: (line) => AppKnobBar(
          key: ValueKey<String>('taste-fit-level-${line.label}'),
          level: line.level,
        ),
      ),
    );
  }
}
