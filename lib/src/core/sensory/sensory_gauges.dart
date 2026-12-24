/// One step of a gauge: the term for it and, where the gauge has one, the
/// plain words that explain the term.
class GaugeLevel {
  const GaugeLevel({required this.term, this.hint, this.said});

  final String term;
  final String? hint;

  /// The step in everyday words (`살짝 달아요`), as the questions say it;
  /// null where only the term is known.
  final String? said;

  /// What the gauge's row says once the step is chosen: `드라이 · 산뜻한
  /// 기본 드라이`, or the term alone on a gauge without hints.
  String get label => hint == null ? term : '$term · $hint';
}

/// One axis asked on five steps, worded for a kind of drink: 당도 for wine,
/// 단맛 for whisky. The stored answer names the axis and the step,
/// never the words.
class SensoryGauge {
  SensoryGauge({
    required this.axis,
    required this.label,
    required List<GaugeLevel> levels,
    this.ends,
  }) : levels = List.unmodifiable(levels) {
    if (levels.length != steps) {
      throw FormatException('A gauge has $steps steps: $axis');
    }
  }

  static const steps = 5;

  final String axis;
  final String label;

  /// The five steps, from 1 to 5.
  final List<GaugeLevel> levels;

  /// The words under the bar's two ends, on an axis that runs between two
  /// characters and not from little to much.
  final (String low, String high)? ends;

  GaugeLevel levelAt(int level) => levels[level - 1];

  /// What the gauge says of a chosen step: its everyday words, or its term.
  String wordAt(int level) => levelAt(level).said ?? levelAt(level).term;

  /// What a chosen step is called away from its bar, on the review page:
  /// `당도 · 살짝 달아요`.
  String chipLabel(int level) => '$label · ${wordAt(level)}';
}

/// The gauges one drink is asked: those of 맛 (Step 2) and those of 여운
/// (Step 3).
class GaugeSet {
  GaugeSet({
    required List<SensoryGauge> palate,
    required List<SensoryGauge> finish,
  }) : palate = List.unmodifiable(palate),
       finish = List.unmodifiable(finish);

  final List<SensoryGauge> palate;
  final List<SensoryGauge> finish;

  /// The gauge of [axis]; null for an axis this drink is not asked.
  SensoryGauge? of(String axis) {
    for (final gauge in palate.followedBy(finish)) {
      if (gauge.axis == axis) return gauge;
    }
    return null;
  }
}
