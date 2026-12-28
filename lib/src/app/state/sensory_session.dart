import 'dart:convert';

import '../../core/sensory/sensory_question_flow.dart';
import '../../features/catalog/data/catalog_drink.dart';
import '../../features/onboarding/data/sensory_questionnaire_data.dart';

/// Loaded questionnaire data and the in-progress answer flow for one record.
///
/// Onboarding and repeat records each own a session; they never share one.
class SensorySession {
  SensoryQuestionnaireData? data;
  SensoryQuestionFlow? flow;
  Future<SensoryQuestionnaireData>? load;

  /// The colour and texture a record noted on its first page, by the
  /// tasting note's field, sent with the answers.
  final Map<String, String> look = {};

  /// Last submitted-answer fingerprint, used to detect changed input.
  String? fingerprint;

  bool get isComplete => flow?.current == SensoryPage.complete;

  /// Forgets the answers unless the drink chosen is the one they are
  /// about: going back to the search and choosing [sameDrink] again finds
  /// the questions as they were left. Answers already sent (the flow stands
  /// past its last question) are not kept; the next record starts clean.
  void keepFor({required bool sameDrink}) {
    if (!sameDrink || isComplete) clear();
  }

  void clear() {
    data = null;
    flow = null;
    load = null;
    look.clear();
    fingerprint = null;
    _keptAnswers = null;
    _keptPage = null;
  }

  /// Answers kept on the phone, or in a web visitor's browser, put into
  /// the flow once the questions have loaded, and the page they stood on.
  List<String>? _keptAnswers;
  SensoryPage? _keptPage;

  /// Takes up answers kept on the phone or in the browser, with the colour
  /// and texture chosen with them; the flow made next starts from them, on
  /// [page].
  void resumeWith({
    required List<String> answers,
    required SensoryPage page,
    required Map<String, String> look,
  }) {
    clear();
    _keptAnswers = answers;
    _keptPage = page;
    this.look.addAll(look);
  }

  /// The flow of [data]'s questions, every gauge on its middle step, or on
  /// the answers the phone kept. Kept answers stand as the ones last sent:
  /// sent again unchanged, they go under the same key.
  SensoryQuestionFlow startFlow(SensoryQuestionnaireData data) {
    final flow = data.registry.createFlow(data.gauges)
      ..startGaugesInTheMiddle();
    this.data = data;
    this.flow = flow;
    if (_keptAnswers case final kept?) {
      data.registry.restoreAnswers(flow, kept);
      flow.resumeAt(_keptPage!);
      fingerprint = currentFingerprint();
    }
    _keptAnswers = null;
    _keptPage = null;
    return flow;
  }

  /// Loads the questions of [drink] and starts the flow, if not done yet;
  /// false when they could not be loaded.
  Future<bool> ready(
    SensoryQuestionnaireLoader loader,
    DrinkSelection drink,
  ) async {
    try {
      final loaded = await (load ??= Future.sync(() => loader(drink)));
      if (flow == null) startFlow(loaded);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Whether any answers stand: the questions were shown, or answers were
  /// taken up that wait for them.
  bool get hasAnswers => flow != null || _keptAnswers != null;

  /// The answers as the phone and the browser keep them, with the aromas
  /// of the palate and the finish.
  List<String> get keptAnswers => switch ((data, flow)) {
    (final data?, final flow?) => <String>[
      for (final chosen in data.registry.readAnswers(flow).values) ...chosen,
      ...data.registry.keptStageAromas(flow),
      ...data.registry.keptTouches(flow),
    ],
    _ => <String>[...?_keptAnswers],
  };

  /// The page the answers stand on.
  SensoryPage get keptPage => flow?.current ?? _keptPage ?? SensoryPage.revisit;

  /// Serializes the current answers and what is sent with them (the look,
  /// the aromas of the palate and the finish), for change detection.
  String currentFingerprint() {
    return jsonEncode({
      'answers': data!.registry.readAnswers(flow!),
      'touched': data!.registry.touches(flow!),
      'stage_aromas': data!.registry.keptStageAromas(flow!),
      'look': {
        for (final field in look.keys.toList()..sort()) field: look[field],
      },
    });
  }
}
