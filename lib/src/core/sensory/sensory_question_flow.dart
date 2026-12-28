import 'dart:collection';

import 'revisit_intent.dart';
import 'sensory_gauges.dart';

/// The pages of the questionnaire. The palate's gauges are asked on
/// [palate] and the finish's on a page of their own, [finish], which a kind
/// of drink asked no finish gauges does not have.
enum SensoryPage { revisit, nose, palate, finish, review, complete }

/// A part of the questionnaire asked again on its own, of a record already
/// answered: 향 (its aromas), 맛과 질감 and 마무리와 여운 (their gauges).
enum SensoryPart {
  aroma,
  palate,
  finish;

  SensoryPage get _page => switch (this) {
    aroma => SensoryPage.nose,
    palate => SensoryPage.palate,
    finish => SensoryPage.finish,
  };
}

/// Where an aroma was felt: on the nose, which the questionnaire asks and
/// the card reads, or on the palate or in the finish, which a member may
/// add. Those two are kept on the record's tasting note and nothing reads
/// them into the card.
enum AromaStage { nose, palate, finish }

/// The headings the review page lists the answers under.
enum SensoryReviewSection {
  nose,
  palate,
  finish;

  bool _belongsTo(SensoryPart part) => switch (this) {
    nose => part == SensoryPart.aroma,
    palate => part == SensoryPart.palate,
    finish => part == SensoryPart.finish,
  };
}

/// One answer the review page lists: an aroma picked on the nose, or the
/// step chosen on a gauge.
class SensoryAnswerItem {
  const SensoryAnswerItem.aroma(this.key) : isAroma = true;
  const SensoryAnswerItem.level(this.key) : isAroma = false;

  /// False for a gauge.
  final bool isAroma;

  /// The aroma's dictionary key, or the gauge's axis.
  final String key;

  /// Names the item among a flow's answers. An aroma's id names the nose,
  /// the one place aromas are picked, as its stored answer always has.
  String get id => isAroma ? 'aroma:nose:$key' : 'level:$key';
}

/// Shared in-memory navigation contract. No DB writes or card interpretation.
///
/// After 재음용 의사 the pages run nose, palate, then finish: aromas picked on the nose, and a step from 1 to 5 on each gauge the
/// drink is asked. Any one
/// page may be left empty, but not all of them: a record says at least one
/// thing that was sensed. The flow ends on the review page, where an answer
/// may be marked as a burden; everything not marked is stored as liked.
class SensoryQuestionFlow {
  SensoryQuestionFlow({
    required Set<String> aromaKeys,
    required this.gauges,
    this.only,
  }) : aromaKeys = Set.unmodifiable(aromaKeys);

  final Set<String> aromaKeys;

  /// The gauges this drink's kind is asked.
  final GaugeSet gauges;

  /// The one part whose page the flow walks; null walks them all.
  final SensoryPart? only;

  RevisitIntent? _revisit;
  RevisitIntent? get revisit => _revisit;

  final _aromas = <String>{};
  final _palateAromas = <String>{};
  final _finishAromas = <String>{};
  final _levels = <String, int>{};
  final _touched = <String, bool>{};

  /// Unknown for answers from clients that did not track gauge input.
  bool? touched(String axis) => _touched[axis];
  final _burdens = <String>{};
  bool _noseSkipped = false;

  late SensoryPage _current = pages.first;
  SensoryPage get current => _current;

  /// The aromas picked on the nose, in the order they were picked. The set
  /// is a live view: it shows later picks too.
  Set<String> get aromas => UnmodifiableSetView(_aromas);

  /// The aromas picked at [stage], in the order they were picked; a live
  /// view. The palate's and the finish's are no answers: they are left out
  /// of [hasSensation], the review page and the burdens.
  Set<String> aromasAt(AromaStage stage) => switch (stage) {
    AromaStage.nose => aromas,
    AromaStage.palate => UnmodifiableSetView(_palateAromas),
    AromaStage.finish => UnmodifiableSetView(_finishAromas),
  };

  /// Picks an aroma at [stage], or unpicks one already picked there; on the
  /// nose as [toggleAroma] does.
  void toggleAromaAt(AromaStage stage, String key) {
    final picked = switch (stage) {
      AromaStage.nose => null,
      AromaStage.palate => _palateAromas,
      AromaStage.finish => _finishAromas,
    };
    if (picked == null) return toggleAroma(key);
    if (!aromaKeys.contains(key)) throw ArgumentError.value(key, 'aroma');
    if (!picked.remove(key)) picked.add(key);
  }

  /// Whether the nose question was passed with SKIP, nothing picked.
  bool get noseSkipped => _noseSkipped;

  /// The step chosen on the gauge of [axis], 1 to 5; null while none is.
  int? level(String axis) => _levels[axis];

  void setRevisit(RevisitIntent value) {
    _revisit = value;
  }

  /// Picks an aroma, or unpicks one already picked, which also takes its
  /// burden mark away.
  void toggleAroma(String key) {
    if (!aromaKeys.contains(key)) throw ArgumentError.value(key, 'aroma');
    _noseSkipped = false;
    if (_aromas.remove(key)) {
      _burdens.remove(SensoryAnswerItem.aroma(key).id);
    } else {
      _aromas.add(key);
    }
  }

  /// Leaves the nose question as skipped, with nothing picked.
  void skipNose() {
    for (final key in _aromas) {
      _burdens.remove(SensoryAnswerItem.aroma(key).id);
    }
    _aromas.clear();
    _noseSkipped = true;
  }

  /// Chooses [level] on the gauge of [axis]; choosing the step already
  /// chosen keeps it. A different step takes the axis's burden mark away:
  /// the mark was about the step that has just changed.
  void chooseLevel(String axis, int level) =>
      restoreLevel(axis, level, touched: true);

  void restoreLevel(String axis, int level, {required bool? touched}) {
    if (gauges.of(axis) == null) throw ArgumentError.value(axis, 'axis');
    if (level < 1 || level > SensoryGauge.steps) {
      throw ArgumentError.value(level, 'level');
    }
    if (touched == null) {
      _touched.remove(axis);
    } else {
      _touched[axis] = touched;
    }
    if (_levels[axis] == level) return;
    _burdens.remove(SensoryAnswerItem.level(axis).id);
    _levels[axis] = level;
  }

  /// The default remains a score, even when the gauge was never touched.
  static const startingLevel = 3;

  /// Sets every gauge this drink is asked on [startingLevel], as a new
  /// record begins.
  void startGaugesInTheMiddle() {
    for (final gauge in gauges.palate.followedBy(gauges.finish)) {
      if (!_levels.containsKey(gauge.axis)) {
        restoreLevel(gauge.axis, startingLevel, touched: false);
      }
    }
  }

  bool _answered(SensoryAnswerItem item) =>
      item.isAroma ? _aromas.contains(item.key) : _levels.containsKey(item.key);

  /// Whether [item] is marked as a burden.
  bool isBurden(SensoryAnswerItem item) => _burdens.contains(item.id);

  /// Marks an answer as a burden, or takes the mark away.
  void toggleBurden(SensoryAnswerItem item) {
    if (!_answered(item)) throw ArgumentError.value(item.id, 'item');
    if (!_burdens.remove(item.id)) _burdens.add(item.id);
  }

  /// The headings of the review page, those of [only]'s part when the flow
  /// walks one part.
  List<SensoryReviewSection> get reviewSections {
    final part = only;
    return [
      for (final section in SensoryReviewSection.values)
        if (part == null || section._belongsTo(part)) section,
    ];
  }

  /// The answers the review page lists under [section], as their pages show
  /// them: gauges in the kind's order, aromas in the order picked.
  List<SensoryAnswerItem> reviewItems(SensoryReviewSection section) {
    List<SensoryAnswerItem> levels(List<SensoryGauge> asked) => [
      for (final gauge in asked)
        if (_levels.containsKey(gauge.axis))
          SensoryAnswerItem.level(gauge.axis),
    ];
    return switch (section) {
      SensoryReviewSection.nose => [
        for (final key in _aromas) SensoryAnswerItem.aroma(key),
      ],
      SensoryReviewSection.palate => levels(gauges.palate),
      SensoryReviewSection.finish => levels(gauges.finish),
    };
  }

  /// The review page is asked only with something to review.
  bool get _asksReview =>
      reviewSections.any((section) => reviewItems(section).isNotEmpty);

  List<SensoryPage> get pages => List.unmodifiable([
    ...switch (only) {
      final part? => [part._page],
      null => [
        SensoryPage.revisit,
        SensoryPage.nose,
        SensoryPage.palate,
        if (gauges.finish.isNotEmpty) SensoryPage.finish,
      ],
    },
    if (_asksReview) SensoryPage.review,
    SensoryPage.complete,
  ]);

  /// Whether the page shown is the first one the flow asks.
  bool get onFirstQuestion => pages.first == _current;

  /// Whether the page shown is the last one the flow asks.
  bool get onLastQuestion {
    final path = pages;
    return path.indexOf(_current) == path.length - 2;
  }

  /// Whether anything sensed is answered: an aroma, or a step on any gauge.
  /// The revisit answer and a skipped nose are not.
  bool get hasSensation => _levels.isNotEmpty || _aromas.isNotEmpty;

  /// Whether the page shown is the last that takes sensations and the record
  /// still holds none. The page is not left so: the revisit answer alone
  /// makes no record.
  bool get waitsForSensation =>
      _current == (only?._page ?? _lastSensedPage) && !hasSensation;

  /// The last page of the whole flow that takes sensations: the finish, or
  /// the palate for a kind asked no finish gauges.
  SensoryPage get _lastSensedPage =>
      gauges.finish.isEmpty ? SensoryPage.palate : SensoryPage.finish;

  bool get canContinue => switch (_current) {
    _ when waitsForSensation => false,
    SensoryPage.revisit => _revisit != null,
    // The nose question waits for a pick; SKIP is the way past it, and a
    // page already skipped may be left again. Asked again on its own there
    // is no SKIP, so the page may be left empty.
    SensoryPage.nose => only != null || _noseSkipped || _aromas.isNotEmpty,
    SensoryPage.complete => false,
    // The gauges and the review may all be left as they are.
    _ => true,
  };

  void next() {
    if (!canContinue) throw StateError('the current question is not answered');
    final path = pages;
    _current = path[path.indexOf(_current) + 1];
  }

  /// Stands the flow on [page], where answers kept on the phone or in the
  /// browser were left; a page the flow does not ask leaves it where it is.
  void resumeAt(SensoryPage page) {
    if (pages.contains(page)) _current = page;
  }

  void back() {
    final path = pages;
    final index = path.indexOf(_current);
    if (index > 0) _current = path[index - 1];
  }
}
