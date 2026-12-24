part of '../taste_card_screen.dart';

// What the 테이스팅 노트 sheet is written with: its text, the rows of 맛
// 밸런스 and 여운 밸런스 (words on a card answered on the gauges, the
// bottle's bars on an older one), a memo line, the small arrow of what is touched to
// change it and the line of a part nobody answered.

abstract final class _NoteText {
  /// A fact's name, a group's name, the line of an empty part, the line
  /// that asks for a choice.
  static final muted = _DrinkHeaderText.category.copyWith(color: PaperInk.grey);

  /// The colour a group's name and its chips are written in, by how the
  /// reader took what is in it.
  static Color inkOf(TasteCardNoteFelt felt) => switch (felt) {
    TasteCardNoteFelt.liked => _TasteCardColors.wine,
    TasteCardNoteFelt.noticed => PaperInk.noticed,
    TasteCardNoteFelt.less ||
    TasteCardNoteFelt.more ||
    TasteCardNoteFelt.burden => PaperInk.grey,
  };

  static final value = TasteCardGuideText.caption.copyWith(
    fontWeight: FontWeight.w500,
    color: _TasteCardColors.ink,
  );

  /// The reader's own words about a taste.
  static const said = _DrinkHeaderText.category;

  /// The term of the step the reader chose on a gauge, in the colour of how
  /// it was taken.
  static TextStyle step(TasteCardNoteFelt felt) =>
      said.copyWith(fontWeight: FontWeight.w600, color: inkOf(felt));
}

/// The one line of a part the reader left nothing in, so the sheet keeps
/// its shape.
class _NoteEmpty extends StatelessWidget {
  const _NoteEmpty();

  @override
  Widget build(BuildContext context) =>
      Text('남긴 기록이 없어요', style: _NoteText.muted);
}

/// 맛 밸런스 or 여운 밸런스: one row per gauge, in the server's order. With
/// none the part says so; the header's 수정 is where it is answered.
///
/// A card answered on the gauges ([worded]) lists what the reader chose in
/// words alone, and a gauge they left unanswered is not listed, whatever
/// the catalog knows of the bottle. A card answered before them draws the
/// bottle's level on each row.
class _NoteBalanceRows extends StatelessWidget {
  const _NoteBalanceRows({required this.rows, required this.worded});

  final List<TasteCardNoteBalanceViewData> rows;
  final bool worded;

  @override
  Widget build(BuildContext context) {
    if (worded) {
      final answered = <TasteCardNoteBalanceViewData>[
        for (final row in rows)
          if (row.level != null) row,
      ];
      return answered.isEmpty ? const _NoteEmpty() : _NoteSteps(rows: answered);
    }
    return rows.isEmpty
        ? const _NoteEmpty()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (index, entry) in rows.indexed) ...<Widget>[
                if (index > 0) const SizedBox(height: AppSpacing.md),
                _NoteBalanceRow(entry: entry),
              ],
            ],
          );
  }
}

/// The gauges the reader answered, one a line: its name, the word of its
/// low end, the five steps with the chosen one filled, the word of its high
/// end. The names and the end words of all of them stand in columns, so the
/// bars line up.
class _NoteSteps extends StatelessWidget {
  const _NoteSteps({required this.rows});

  final List<TasteCardNoteBalanceViewData> rows;

  static const _lineHeight = 26.0;

  /// The least a gauge's name takes, and the most a word at an end does
  /// before it goes on a second line.
  static const _leastName = 34.0;
  static const _mostEnd = 62.0;

  /// A line may break after a · as at a space (드라이·/미네랄).
  static String _breakable(String word) => word.replaceAll('·', '·\u200B');

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double widest(Iterable<String> words, TextStyle style) => words.fold(
      0,
      (most, word) => math.max(most, _noteTextWidth(context, word, style)),
    );
    double end(Iterable<String> words) =>
        math.min(widest(words, NoteSheetText.gaugeEnd), scaler.scale(_mostEnd));
    final name = math.max(
      scaler.scale(_leastName),
      widest(rows.map((row) => row.label), NoteSheetText.gauge),
    );
    final low = end(rows.map((row) => row.ends?.$1).nonNulls);
    final high = end(rows.map((row) => row.ends?.$2).nonNulls);
    Widget word(String? text, double width, TextAlign align) => SizedBox(
      width: width,
      child: text == null
          ? null
          : KeptText(
              _breakable(text),
              textAlign: align,
              style: NoteSheetText.gaugeEnd,
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final row in rows)
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: scaler.scale(_lineHeight)),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: name,
                  child: Text(row.label, style: NoteSheetText.gauge),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (low > 0) ...<Widget>[
                  word(row.ends?.$1, low, TextAlign.right),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: NoteStepBar(
                    key: ValueKey<String>('taste-card-note-step-${row.label}'),
                    level: row.level!,
                  ),
                ),
                if (high > 0) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  word(row.ends?.$2, high, TextAlign.left),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Five steps in a line, the [level]th filled, only read.
class NoteStepBar extends StatelessWidget {
  const NoteStepBar({required this.level, super.key});

  static const _steps = 5;
  static const _gap = 3.0;
  static const _height = 8.0;

  final int level;

  static BorderRadius _corners(int step, {required bool chosen}) {
    const round = Radius.circular(_height / 2);
    if (chosen) return const BorderRadius.all(round);
    return BorderRadius.horizontal(
      left: step == 1 ? round : Radius.zero,
      right: step == _steps ? round : Radius.zero,
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$_steps단계 중 $level',
    child: Row(
      children: <Widget>[
        for (var step = 1; step <= _steps; step++) ...<Widget>[
          if (step > 1) const SizedBox(width: _gap),
          Expanded(
            child: Container(
              height: _height,
              decoration: BoxDecoration(
                color: step == level
                    ? AppColors.actionPrimary
                    : AppQuestionColors.gaugeTrack,
                borderRadius: _corners(step, chosen: step == level),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// One gauge of 맛 밸런스 or 여운 밸런스: the bottle's own level on the app's
/// gauge with its word, and under it what the reader said of it, or the
/// step they chose for it. A gauge whose level is not known has no bar: its
/// name, then the remark where the other rows' bars start. A gauge that
/// runs between two characters names them under the remark.
class _NoteBalanceRow extends StatelessWidget {
  const _NoteBalanceRow({required this.entry});

  final TasteCardNoteBalanceViewData entry;

  @override
  Widget build(BuildContext context) {
    final mark = entry.mark;
    final labelWidth = LevelGauge.labelWidthOf(entry.label);
    final remark = _NoteRemark.of(entry);
    final said = switch (entry.ends) {
      null => remark,
      (final low, final high) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ?remark,
          Text('$low ↔ $high', style: _NoteText.muted),
        ],
      ),
    };
    if (mark == null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: <Widget>[
          // A name wider than the gauges' room for one keeps its line and
          // starts its remark a little later.
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: labelWidth),
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: Text(entry.label, style: LevelGauge.nameStyle),
            ),
          ),
          if (said != null) Expanded(child: said),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LevelGauge.worded(label: entry.label, mark: mark, word: entry.word),
        if (said != null)
          Padding(
            padding: EdgeInsets.only(left: labelWidth, top: AppSpacing.xxs),
            child: said,
          ),
      ],
    );
  }
}

/// What the reader said of a taste: a heart before one they liked, then
/// their words. A step chosen on a gauge is written in the colour of how
/// it was taken, as a mark's chip is, with the step in grey after it (드라이
/// 2/5); one that was a burden has that colour alone, no icon.
class _NoteRemark extends StatelessWidget {
  const _NoteRemark({
    required this.felt,
    required this.said,
    required this.level,
  });

  final TasteCardNoteFelt? felt;
  final String? said;

  /// The step chosen on the gauge, 1 to 5; null on a row without one.
  final int? level;

  /// Null when the reader said nothing of the taste.
  static _NoteRemark? of(TasteCardNoteBalanceViewData entry) =>
      entry.felt != TasteCardNoteFelt.liked &&
          entry.said == null &&
          entry.level == null
      ? null
      : _NoteRemark(felt: entry.felt, said: entry.said, level: entry.level);

  @override
  Widget build(BuildContext context) => KeptText.rich(
    TextSpan(
      style: _NoteText.said,
      children: <InlineSpan>[
        if (felt == TasteCardNoteFelt.liked)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: SvgPicture.asset(
                tasteCardTagIcons[TasteCardTagKind.liked]!,
                width: AppSizes.iconXs,
                height: AppSizes.iconXs,
                colorFilter: ColorFilter.mode(
                  _tagIconColor(TasteCardTagKind.liked),
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
        if (said != null)
          TextSpan(
            text: said,
            // The words of a card answered before the gauges stay plain.
            style: switch ((level, felt)) {
              (_?, final felt?) => _NoteText.step(felt),
              _ => null,
            },
          ),
        if (level case final level?)
          TextSpan(
            text: said == null ? '$level/5' : ' $level/5',
            style: _NoteText.muted,
          ),
      ],
    ),
  );
}
