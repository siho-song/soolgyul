part of '../taste_card_screen.dart';

// 테이스팅 노트 in edit mode: one form for the whole note, kept at once on
// the header's 완료. The draft holds what the form shows; [_NoteEditPage]
// draws it.

/// The keys of the form's boxes, by which each is found, scrolled to and
/// focused.
abstract final class _DraftBox {
  static const vintage = 'vintage';
  static const rating = 'rating';
  static const purchasedOn = 'purchased_on';
  static const companionPlace = 'companion_place';
  static const pairing = 'pairing';
  static const price = 'price';
  static const place = 'purchase-place';
  static const overall = 'overall';

  /// In the order they stand on the page.
  static const all = <String>[
    rating,
    overall,
    vintage,
    price,
    place,
    purchasedOn,
    pairing,
    companionPlace,
  ];
}

/// What the note's form holds while it is written: the words of each box,
/// the ways it was drunk, the look chosen, and the record's answers (재음용
/// 의사, the aromas, the gauges) in a questionnaire flow. It knows what was stored when
/// it opened, so it can say whether anything changed, and 완료 sends only
/// what did. What it holds apart from that is kept on the phone ([kept])
/// until 완료 keeps it or 그만두기 drops it: the app closed meanwhile, the
/// form opens on it again. [resumed] is what the phone had kept.
class _NoteDraft extends ChangeNotifier {
  _NoteDraft({
    required this.entries,
    required this.opener,
    this.answers,
    SensoryQuestionFlow? flow,
    this.kept,
    Object? resumed,
  }) : flow = _resumedFlow(answers, flow, resumed) {
    final note = entries.note;
    if (flow case final flow?) {
      _openingAnswers = answers!.questions!.registry.readAnswers(flow);
    }
    if (this.flow case final flow?) {
      // The aromas of the palate and the finish are the note's, not the
      // answers': the form starts from the note's unless the phone kept
      // the form's own.
      if (!(resumed is Map && resumed['answers'] is List)) {
        for (final (stage, kept) in [
          (AromaStage.palate, note?.palateAromas),
          (AromaStage.finish, note?.finishAromas),
        ]) {
          for (final key in kept ?? const <String>[]) {
            if (flow.aromaKeys.contains(key)) flow.toggleAromaAt(stage, key);
          }
        }
      }
    }
    final opening = <String, String>{
      _DraftBox.vintage: note?.vintageYear?.toString() ?? '',
      _DraftBox.rating: switch (note?.rating) {
        final stars? => stars.toDouble().toStringAsFixed(1),
        null => '',
      },
      _DraftBox.purchasedOn: switch (note?.purchasedOn) {
        final day? => dotDay(day),
        null => '',
      },
      _DraftBox.companionPlace: note?.companionPlace ?? '',
      _DraftBox.pairing: note?.pairing ?? '',
      _DraftBox.price: switch (note?.priceWon) {
        final won? => groupWon(won),
        null => '',
      },
      _DraftBox.place: note?.purchasePlace ?? '',
      _DraftBox.overall: note?.memo?.trim() ?? '',
    };
    for (final key in _DraftBox.all) {
      final box = _Box(opening[key]!);
      _boxes[key] = box;
      var last = box.text;
      box.controller.addListener(() {
        // Writing in a box marked wrong takes the mark away.
        if (box.text != last && _wrong.remove(key)) notifyListeners();
        last = box.text;
        _changed();
      });
    }
    _opening = opening;
    nonVintage = ValueNotifier<bool>(note?.vintageYear == null)
      ..addListener(_changed);
    servings = List<String>.of(entries.servings);
    appearance = note?.appearance;
    texture = note?.appearanceTexture;
  }

  /// The record's tasting note, the price and the 총평 among its fields.
  final TastingNoteEditor entries;
  final TasteCardNoteOpener opener;

  /// The record's answers, which 완료 corrects; null where they cannot be.
  final TasteCardAnswersEditor? answers;

  /// The answers as the form holds them; null where they cannot be changed.
  final SensoryQuestionFlow? flow;
  Map<String, List<String>>? _openingAnswers;

  /// Where the form's changes are kept on the phone.
  final KeptDraft? kept;

  /// The answers the phone kept in place of the stored ones in [stored],
  /// in a flow of their own; [stored] when none were kept.
  static SensoryQuestionFlow? _resumedFlow(
    TasteCardAnswersEditor? answers,
    SensoryQuestionFlow? stored,
    Object? resumed,
  ) {
    final questions = answers?.questions;
    final keptAnswers = resumed is Map ? resumed['answers'] : null;
    if (stored == null || questions == null || keptAnswers is! List) {
      return stored;
    }
    final flow = questions.registry.createFlow(questions.gauges);
    questions.registry.restoreAnswers(flow, keptAnswers.whereType<String>());
    return flow;
  }

  /// Puts back into the boxes and choices what the phone kept of them.
  void resume(Object? resumed) {
    if (resumed is! Map) return;
    final boxes = resumed['boxes'];
    if (boxes is Map) {
      for (final key in _DraftBox.all) {
        if (boxes[key] case final String text when _reads(key, text)) {
          box(key).controller.text = text;
        }
      }
    }
    if (resumed['servings'] case final List ways) {
      servings = <String>[...ways.whereType<String>()];
    }
    if (resumed['appearance'] case final String? key) appearance = key;
    if (resumed['nonVintage'] case final bool nv) nonVintage.value = nv;
    if (resumed['texture'] case final String? key) texture = key;
    _changed();
  }

  /// Whether [text] is something [key] can hold. The stars and the day were
  /// once typed, so the phone may have kept one half written.
  static bool _reads(String key, String text) =>
      text.isEmpty ||
      switch (key) {
        _DraftBox.rating => parseRating(text) != null,
        _DraftBox.purchasedOn => dayOfDot(text) != null,
        _ => true,
      };

  /// What the phone keeps of the form.
  Map<String, Object?> _toJson() => <String, Object?>{
    'boxes': <String, String>{for (final key in _DraftBox.all) key: text(key)},
    'servings': servings,
    'appearance': appearance,
    'texture': texture,
    'nonVintage': nonVintage.value,
    if (_answered case final answered?)
      'answers': <String>[
        for (final chosen in answered.values) ...chosen,
        ...answers!.questions!.registry.keptStageAromas(flow!),
      ],
  };

  /// Where 향 stands, which the page is brought to when nothing sensed is
  /// left.
  final sensesKey = GlobalKey();

  /// The mark of 향, 맛 and 여운 left with nothing sensed.
  static const senses = 'senses';

  final _boxes = <String, _Box>{};
  late final Map<String, String> _opening;
  final _wrong = <String>{};
  late List<String> servings;

  /// Whether the wine is kept as NV; with 빈티지 chosen the year is the
  /// [_DraftBox.vintage] box's.
  late final ValueNotifier<bool> nonVintage;

  String? appearance;
  String? texture;

  _Box box(String key) => _boxes[key]!;
  String text(String key) => _boxes[key]!.text;
  bool isWrong(String key) => _wrong.contains(key);

  Map<String, List<String>>? get _answered => switch (flow) {
    final flow? => answers!.questions!.registry.readAnswers(flow),
    null => null,
  };

  bool get _answersChanged {
    final now = _answered;
    final opening = _openingAnswers;
    if (now == null || opening == null) return false;
    return now.entries.any(
      (entry) => !listEquals(entry.value, opening[entry.key] ?? const []),
    );
  }

  /// A change to the answers: an aroma picked or unpicked, a step chosen,
  /// 재음용 의사 chosen. Something sensed again takes 향's mark away.
  void answer(void Function(SensoryQuestionFlow flow) change) {
    final flow = this.flow;
    if (flow == null) return;
    change(flow);
    if (flow.hasSensation) _wrong.remove(senses);
    _changed();
  }

  /// The aromas of [stage] as the form holds them, when they differ from
  /// the note's; null when they are the same, or cannot be changed.
  List<String>? _changedAromas(AromaStage stage) {
    final flow = this.flow;
    if (flow == null) return null;
    final now = flow.aromasAt(stage).toList();
    final stored = switch (stage) {
      AromaStage.palate => entries.note?.palateAromas,
      AromaStage.finish => entries.note?.finishAromas,
      AromaStage.nose => null,
    };
    return listEquals(now, stored ?? const <String>[]) ? null : now;
  }

  bool get dirty =>
      _answersChanged ||
      _changedAromas(AromaStage.palate) != null ||
      _changedAromas(AromaStage.finish) != null ||
      _DraftBox.all.any((key) => text(key).trim() != _opening[key]) ||
      _vintage() != entries.note?.vintageYear ||
      !listEquals(servings, entries.servings) ||
      appearance != entries.note?.appearance ||
      texture != entries.note?.appearanceTexture;

  void _changed() {
    final dirty = this.dirty;
    opener.markDirty(dirty);
    dirty ? kept?.keep(_toJson()) : kept?.forget();
    notifyListeners();
  }

  void setServings(List<String> ways) {
    servings = ways;
    _changed();
  }

  /// The option kept of 색상 or 점성, by the choice's field.
  String? lookOf(String field) => field == 'appearance' ? appearance : texture;

  void setAppearance(String field, String? key) {
    if (field == 'appearance') {
      appearance = key;
    } else {
      texture = key;
    }
    _changed();
  }

  /// The stars given; 0 for none.
  double get rating => parseRating(text(_DraftBox.rating)) ?? 0;

  void setRating(double? stars) => box(_DraftBox.rating).controller.text =
      stars == null ? '' : stars.toStringAsFixed(1);

  DateTime? get purchasedOn => dayOfDot(text(_DraftBox.purchasedOn));

  void setPurchasedOn(DateTime? day) =>
      box(_DraftBox.purchasedOn).controller.text = day == null
      ? ''
      : dotDay(day);

  /// The year chosen: null for NV, for 빈티지 with nothing typed, or for a
  /// year that cannot be one.
  int? _vintage() {
    if (nonVintage.value) return null;
    final year = int.tryParse(text(_DraftBox.vintage).trim());
    return year != null &&
            year >= TastingNote.vintageYearMin &&
            year <= TastingNote.vintageYearMax
        ? year
        : null;
  }

  /// Whether the 빈티지 box holds a year, or nothing.
  bool _checkVintage() =>
      nonVintage.value ||
      text(_DraftBox.vintage).trim().isEmpty ||
      _vintage() != null;

  static String? _words(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 완료: checks every box, then keeps every change at once. With any box
  /// wrong nothing is kept: each wrong one is edged in red, the page brings
  /// the topmost to its top and focuses it, and one notice says so. Says
  /// what was kept or what went wrong.
  Future<bool> commit(BuildContext context) async {
    // What is typed from here on would not be kept: the box lets go.
    FocusManager.instance.primaryFocus?.unfocus();
    _wrong
      ..clear()
      ..addAll([
        if (!_checkVintage()) _DraftBox.vintage,
        // The questionnaire keeps no record without something sensed.
        if (flow?.hasSensation == false) senses,
      ]);
    if (_wrong.isNotEmpty) {
      notifyListeners();
      if (context.mounted) showAppSnackBar(context, '정보를 올바르게 입력해 주세요.');
      // The boxes stand in [_DraftBox.all]'s order on the page, and 향
      // under them all.
      final firstBox = _DraftBox.all.where(_wrong.contains).firstOrNull;
      final first = firstBox == null ? null : box(firstBox);
      first?.focus.requestFocus();
      if ((first?.key ?? sensesKey).currentContext case final target?) {
        await Scrollable.ensureVisible(target, duration: AppDurations.standard);
      }
      return false;
    }
    bool changed(String key) => text(key).trim() != _opening[key];
    final patch = TastingNotePatch(
      vintageYear: _vintage() != entries.note?.vintageYear
          ? ToSet(_vintage())
          : null,
      purchasedOn: changed(_DraftBox.purchasedOn) ? ToSet(purchasedOn) : null,
      companionPlace: changed(_DraftBox.companionPlace)
          ? ToSet(_words(text(_DraftBox.companionPlace)))
          : null,
      pairing: changed(_DraftBox.pairing)
          ? ToSet(_words(text(_DraftBox.pairing)))
          : null,
      rating: changed(_DraftBox.rating)
          ? ToSet(parseRating(text(_DraftBox.rating)))
          : null,
      serving: listEquals(servings, entries.servings)
          ? null
          : ToSet(servings.isEmpty ? null : servings),
      appearance: appearance != entries.note?.appearance
          ? ToSet(appearance)
          : null,
      appearanceTexture: texture != entries.note?.appearanceTexture
          ? ToSet(texture)
          : null,
      // The price and where it was bought are kept together.
      priceWon: changed(_DraftBox.price) || changed(_DraftBox.place)
          ? ToSet(parseWon(text(_DraftBox.price)))
          : null,
      purchasePlace: changed(_DraftBox.price) || changed(_DraftBox.place)
          ? ToSet(_words(text(_DraftBox.place)))
          : null,
      memo: changed(_DraftBox.overall)
          ? ToSet(_words(text(_DraftBox.overall)))
          : null,
      palateAromas: switch (_changedAromas(AromaStage.palate)) {
        final aromas? => ToSet(aromas.isEmpty ? null : aromas),
        null => null,
      },
      finishAromas: switch (_changedAromas(AromaStage.finish)) {
        final aromas? => ToSet(aromas.isEmpty ? null : aromas),
        null => null,
      },
    );
    final failure = await entries.save(patch);
    // The answers are kept as corrections, which the card is written again
    // from when it is shown or left.
    if (failure == null && _answersChanged) answers!.keep(_answered!);
    if (failure == null) kept?.forget();
    if (context.mounted) {
      failure == null
          ? showAppSnackBar(context, '수정한 내용을 저장했어요.', success: true)
          : showAppSnackBar(context, failure);
    }
    return failure == null;
  }

  @override
  void dispose() {
    for (final box in _boxes.values) {
      box.dispose();
    }
    nonVintage.dispose();
    super.dispose();
  }
}

/// A box's text, focus and place on the page.
class _Box {
  _Box(String text) : controller = TextEditingController(text: text);

  final TextEditingController controller;
  final focus = FocusNode();
  final key = GlobalKey();

  String get text => controller.text;

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

/// Keeps the digits of a price and writes them with commas as they are
/// typed: 80000 shows as 80,000, the cursor kept after the same digit.
class _WonFormatter extends TextInputFormatter {
  const _WonFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp('[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final won = int.parse(digits);
    if (won > TastingNote.priceWonMax) return oldValue;
    final text = groupWon(won);
    // The digits before the cursor stay before it.
    final cursor = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    final before = newValue.text
        .substring(0, cursor)
        .replaceAll(RegExp('[^0-9]'), '')
        .length;
    var offset = 0;
    for (var seen = 0; offset < text.length && seen < before; offset++) {
      if (text[offset] != ',') seen++;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}

/// The member's stars, only read: [rating] of five filled in the card's
/// wine, a half star for a half, the rest as light grey outlines.
class TasteCardNoteStars extends StatelessWidget {
  const TasteCardNoteStars({
    required this.rating,
    required this.size,
    super.key,
  });

  final double rating;
  final double size;

  static const _count = 5;

  /// 4.0 as 4, a half as 4.5: as the note keeps it.
  static String wordOf(double stars) =>
      stars % 1 == 0 ? '${stars.toInt()}' : '$stars';

  AppIconAsset _iconOf(int star) {
    if (rating >= star) return AppIconAsset.starFill;
    if (rating >= star - .5) return AppIconAsset.starHalf;
    return AppIconAsset.star;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: rating == 0 ? '평점 없음' : '평점 ${wordOf(rating)}점',
    child: Row(
      key: const ValueKey<String>('taste-card-note-rating'),
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var star = 1; star <= _count; star++)
          AppIcon(
            _iconOf(star),
            size: size,
            color: _iconOf(star) == AppIconAsset.star
                ? AppColors.borderStrong
                : _TasteCardColors.wine,
          ),
      ],
    ),
  );
}
