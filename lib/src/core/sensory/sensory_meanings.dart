import 'revisit_intent.dart';
import 'sensory_gauges.dart';
import 'sensory_question_flow.dart';

/// The questions of the published questionnaire, by the keys their answers
/// are stored under.
abstract final class SensoryQuestionKeys {
  static const revisit = 'sensory_revisit';
  static const noseAroma = 'sensory_nose_aroma';
  static const palateLevel = 'sensory_palate_level';
  static const finishLevel = 'sensory_finish_level';

  static const all = [revisit, noseAroma, palateLevel, finishLevel];

  /// The questions [part] answers when it is asked again on its own.
  static List<String> of(SensoryPart part) => switch (part) {
    SensoryPart.aroma => const [noseAroma],
    SensoryPart.palate => const [palateLevel],
    SensoryPart.finish => const [finishLevel],
  };
}

/// One stored answer option read back: an aroma or a gauge's step, and
/// whether it was marked as a burden.
///
/// The options are `aroma:nose:<key>:<liked|disliked>` and
/// `level:<axis>:<1-5>:<liked|disliked>`.
class SensoryAnswerOption {
  const SensoryAnswerOption._(this.item, this.level, this.burden);

  final SensoryAnswerItem item;

  /// The step chosen, 1 to 5; null for an aroma.
  final int? level;
  final bool burden;

  static const _liked = 'liked';
  static const _disliked = 'disliked';

  /// The one place an aroma is picked, as its option names it.
  static const _nose = 'nose';

  /// Null for an option of another kind (재음용 의사, a skipped nose) and for
  /// one this app cannot read.
  static SensoryAnswerOption? parse(String id) {
    final parts = id.split(':');
    if (parts.length != 4) return null;
    final burden = switch (parts[3]) {
      _liked => false,
      _disliked => true,
      _ => null,
    };
    if (burden == null) return null;
    switch (parts[0]) {
      case 'aroma':
        return parts[1] == _nose
            ? SensoryAnswerOption._(
                SensoryAnswerItem.aroma(parts[2]),
                null,
                burden,
              )
            : null;
      case 'level':
        final level = int.tryParse(parts[2]);
        return level == null || level < 1 || level > SensoryGauge.steps
            ? null
            : SensoryAnswerOption._(
                SensoryAnswerItem.level(parts[1]),
                level,
                burden,
              );
      default:
        return null;
    }
  }

  static String _write(SensoryAnswerItem item, int? level, bool burden) {
    final reaction = burden ? _disliked : _liked;
    return level == null
        ? '${item.id}:$reaction'
        : '${item.id}:$level:$reaction';
  }
}

/// The aromas a reader may pick, and the reading of a flow's answers into
/// the stored option keys and back. What an answer means is the server's to
/// say: product tags, source aliases and free text never become answers
/// here.
class SensoryMeaningRegistry {
  /// [aromaLabels]: the dictionary's word of every aroma a reader may pick,
  /// by key, as the server gives them.
  SensoryMeaningRegistry({required Map<String, String> aromaLabels})
    : _aromaLabels = Map.unmodifiable(aromaLabels);

  static const _noseSkipped = 'nose:unsure';

  final Map<String, String> _aromaLabels;
  Set<String> get aromaKeys => Set.unmodifiable(_aromaLabels.keys);

  /// The dictionary's word for an aroma; null for a key it does not hold.
  String? aromaLabel(String key) => _aromaLabels[key];

  /// A flow of every question for a drink asked [gauges], or with [only] of
  /// that part's alone.
  SensoryQuestionFlow createFlow(GaugeSet gauges, {SensoryPart? only}) =>
      SensoryQuestionFlow(aromaKeys: aromaKeys, gauges: gauges, only: only);

  /// The chosen option keys of every question, by the question's key; a
  /// question left unanswered has none. Recomputed from the flow each time,
  /// so removed or changed answers cannot linger, and nothing left empty is
  /// filled in.
  Map<String, List<String>> readAnswers(SensoryQuestionFlow flow) {
    List<String> aromas() => [
      for (final key in flow.aromas)
        if (SensoryAnswerItem.aroma(key) case final item)
          SensoryAnswerOption._write(item, null, flow.isBurden(item)),
    ];
    List<String> levels(List<SensoryGauge> gauges) => [
      for (final gauge in gauges)
        if (flow.level(gauge.axis) case final level?)
          if (SensoryAnswerItem.level(gauge.axis) case final item)
            SensoryAnswerOption._write(item, level, flow.isBurden(item)),
    ];
    return {
      SensoryQuestionKeys.revisit: [
        if (flow.revisit case final revisit?) 'revisit:${revisit.name}',
      ],
      SensoryQuestionKeys.noseAroma: flow.noseSkipped
          ? const [_noseSkipped]
          : aromas(),
      SensoryQuestionKeys.palateLevel: levels(flow.gauges.palate),
      SensoryQuestionKeys.finishLevel: levels(flow.gauges.finish),
    };
  }

  /// Kept locally with a draft. These markers are never option keys.
  List<String> keptTouches(SensoryQuestionFlow flow) => [
    for (final gauge in flow.gauges.palate.followedBy(flow.gauges.finish))
      if (flow.touched(gauge.axis) case final value?)
        'touched:${gauge.axis}:$value',
  ];

  /// Input metadata for the answered axes of each question.
  Map<String, Map<String, bool>> touches(SensoryQuestionFlow flow) {
    Map<String, bool> known(List<SensoryGauge> gauges) => {
      for (final gauge in gauges) gauge.axis: ?flow.touched(gauge.axis),
    };
    return {
      SensoryQuestionKeys.palateLevel: known(flow.gauges.palate),
      SensoryQuestionKeys.finishLevel: known(flow.gauges.finish),
    }..removeWhere((_, values) => values.isEmpty);
  }

  /// The aromas picked on the palate and in the finish as the phone keeps
  /// them beside the answers: `aroma:palate:<key>`, `aroma:finish:<key>`.
  /// They are never sent as answers; [restoreAnswers] reads them back.
  List<String> keptStageAromas(SensoryQuestionFlow flow) => [
    for (final stage in _keptStages)
      for (final key in flow.aromasAt(stage)) 'aroma:${stage.name}:$key',
  ];

  static const _keptStages = [AromaStage.palate, AromaStage.finish];

  /// A kept aroma of the palate or the finish, or null for any other id.
  static (AromaStage, String)? _keptStageAroma(String id) {
    final parts = id.split(':');
    if (parts.length != 3 || parts[0] != 'aroma') return null;
    final stage = AromaStage.values.asNameMap()[parts[1]];
    return stage == null || stage == AromaStage.nose ? null : (stage, parts[2]);
  }

  /// The inverse of [readAnswers]: marks in [flow] the answers stored under
  /// [ids], as the server gives them (an aroma stored under a word since
  /// folded into another comes as that one), and the palate's and the
  /// finish's aromas kept beside them ([keptStageAromas]). An aroma the flow does not
  /// offer, or a gauge the flow's kind of drink is not asked, is left out.
  void restoreAnswers(
    SensoryQuestionFlow flow,
    Iterable<String> ids, {
    Map<String, Map<String, bool>> touched = const {},
  }) {
    final stored = ids.toList();
    final known = <String, bool>{
      for (final values in touched.values) ...values,
      for (final id in stored)
        if (id.split(':') case ['touched', final axis, final value])
          axis: ?bool.tryParse(value),
    };
    if (stored.contains(_noseSkipped)) flow.skipNose();
    for (final id in stored) {
      if (_keptStageAroma(id) case (final stage, final key)) {
        if (flow.aromaKeys.contains(key) &&
            !flow.aromasAt(stage).contains(key)) {
          flow.toggleAromaAt(stage, key);
        }
        continue;
      }
      if (id.startsWith('revisit:')) {
        final intent = RevisitIntent.values.asNameMap()[id.substring(8)];
        if (intent != null) flow.setRevisit(intent);
        continue;
      }
      final option = SensoryAnswerOption.parse(id);
      if (option == null) continue;
      final item = option.item;
      switch (option.level) {
        case null:
          final key = item.key;
          if (!flow.aromaKeys.contains(key)) continue;
          if (!flow.aromas.contains(key)) flow.toggleAroma(key);
        case final level:
          if (flow.gauges.of(item.key) == null) continue;
          flow.restoreLevel(item.key, level, touched: known[item.key]);
      }
      if (option.burden && !flow.isBurden(item)) flow.toggleBurden(item);
    }
  }
}
