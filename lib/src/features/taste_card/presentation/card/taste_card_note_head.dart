part of '../taste_card_screen.dart';

// The head of the 테이스팅 노트: a card for the bottle (its photo, its names,
// the owner's stars and what the catalog knows of it), then one for what the
// owner wrote ([_NoteMine]). Under them the short facts the feed's card
// borrows.

/// The bottle and what the owner wrote of it. On the owner's note every
/// entry is drawn, a blank one as [blank], so they see what is left to
/// write; touching a blank one opens the form.
class _NoteHead extends StatelessWidget {
  const _NoteHead({
    required this.note,
    required this.product,
    required this.recordedAt,
    required this.recordPrice,
    required this.entries,
    required this.recordMemo,
    required this.onWrite,
  });

  final TasteCardNoteViewData note;
  final TasteCardProductViewData product;
  final DateTime? recordedAt;
  final RecordPriceEditor? recordPrice;

  /// What the owner entered on the sheet; null on a card with no record of
  /// the reader's own, as a visitor's.
  final TastingNoteEditor? entries;

  /// The record's 총평; null likewise.
  final RecordMemoEditor? recordMemo;

  /// Opens the form; null where the note cannot be written.
  final VoidCallback? onWrite;

  /// What an entry left blank shows.
  static const blank = '–';

  /// What the owner's own entries, price or 총평 failed to be read with;
  /// null once they are read or while they are read.
  Object? get _readFailure =>
      entries?.loadError ?? recordPrice?.loadError ?? recordMemo?.loadError;

  /// Whether what the owner wrote is at hand.
  bool get _ownRead => entries?.note != null && _readFailure == null;

  /// Reads again whichever of them failed; the price and the 총평 are the
  /// note's own, read with it.
  void _readAgain() {
    if (entries?.loadError != null) {
      entries!.reload();
    } else if (recordPrice?.loadError != null) {
      recordPrice!.reload();
    } else if (recordMemo?.loadError != null) {
      recordMemo!.reload();
    }
  }

  /// The bottle's facts with the wine's 빈티지 the owner wrote.
  List<_NoteFact> _facts() => <_NoteFact>[
    for (final fact in note.facts)
      (key: null, label: fact.label, value: fact.value),
    if ((product.isWine, entries?.note) case (true, final written?))
      (
        key: const ValueKey<String>('taste-card-note-vintage'),
        label: '빈티지',
        value: '${written.vintageYear ?? 'NV'}',
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final facts = _facts();
    return Column(
      key: const ValueKey<String>('taste-card-note-head'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _NoteCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TasteCardNoteBottle(
                photoUrl: _catalogPhotoUrl(product),
                name: product.drinkNameSnapshot,
                originalName: note.originalName,
                line: _drinkFactsLine(product, recordedAt),
                // Unmarked when none were given; none drawn while the
                // owner's are not read.
                rating: entries == null || _ownRead
                    ? entries?.note?.rating?.toDouble() ?? 0
                    : null,
              ),
              if (facts.isNotEmpty) ...<Widget>[
                const _NoteRule(),
                _NoteBottleFacts(facts: facts),
              ],
            ],
          ),
        ),
        if (_readFailure case final failure?) ...<Widget>[
          const SizedBox(height: _NoteLayout.between),
          // What the owner wrote could not be read: said so, not drawn as a
          // record with nothing written.
          _NoteCard(
            child: AppCardError(
              key: const ValueKey<String>('taste-card-note-read-failed'),
              message: '테이스팅 노트를 불러오지 못했어요. 다시 시도해 주세요.',
              error: failure,
              onRetry: _readAgain,
            ),
          ),
        ] else if (entries == null) ...<Widget>[
          const SizedBox(height: _NoteLayout.between),
          TourSpot(
            step: HomeTourStep.note,
            child: _NoteMine.visitor(note: note, price: recordPrice?.price),
          ),
        ] else if (entries!.note case final written?) ...<Widget>[
          const SizedBox(height: _NoteLayout.between),
          TourSpot(
            step: HomeTourStep.note,
            child: _NoteMine(
              note: note,
              written: written,
              servings: entries!.servings,
              memo: recordMemo?.memo,
              price: recordPrice?.price,
              onWrite: onWrite,
            ),
          ),
        ],
      ],
    );
  }
}

/// One fact of the bottle: its name and its value.
typedef _NoteFact = ({Key? key, String label, String value});

/// The bottle's facts under its photo: two to a line where both are short.
/// A value of several (캐스크 둘) too long for its line shows the first and
/// how many more there are, which a touch opens.
class _NoteBottleFacts extends StatelessWidget {
  const _NoteBottleFacts({required this.facts});

  final List<_NoteFact> facts;

  static const _between = 7.0;

  /// The left names stand in a column of their own; a right name takes less.
  static const _leftName = 72.0;
  static const _rightName = 52.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final leftName = scaler.scale(_leftName);
      final left = ((constraints.maxWidth - AppSpacing.md) * .53)
          .floorToDouble();
      final right = constraints.maxWidth - AppSpacing.md - left;
      double width(String text, TextStyle style) =>
          _noteTextWidth(context, text, style);
      bool fitsLeft(_NoteFact fact) =>
          width(fact.label, NoteSheetText.factName) <= leftName &&
          width(fact.value, NoteSheetText.factValue) <=
              left - leftName - AppSpacing.sm;
      double rightNameOf(_NoteFact fact) => math.max(
        scaler.scale(_rightName),
        width(fact.label, NoteSheetText.factName),
      );
      bool fitsRight(_NoteFact fact) =>
          width(fact.value, NoteSheetText.factValue) <=
          right - rightNameOf(fact) - AppSpacing.sm;
      final lines = <Widget>[];
      for (var at = 0; at < facts.length; at++) {
        final fact = facts[at];
        final next = at + 1 < facts.length ? facts[at + 1] : null;
        if (next != null && fitsLeft(fact) && fitsRight(next)) {
          lines.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: left,
                  child: _NoteFactLine(fact: fact, nameWidth: leftName),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _NoteFactLine(
                    fact: next,
                    nameWidth: rightNameOf(next),
                  ),
                ),
              ],
            ),
          );
          at++;
        } else {
          lines.add(_NoteFactLine(fact: fact, nameWidth: leftName));
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (index, line) in lines.indexed) ...<Widget>[
            if (index > 0) const SizedBox(height: _between),
            line,
          ],
        ],
      );
    },
  );
}

class _NoteFactLine extends StatefulWidget {
  _NoteFactLine({required this.fact, required this.nameWidth})
    : super(key: fact.key);

  final _NoteFact fact;
  final double nameWidth;

  @override
  State<_NoteFactLine> createState() => _NoteFactLineState();
}

class _NoteFactLineState extends State<_NoteFactLine> {
  var _open = false;

  static const _separator = ' · ';

  Widget _value(String text) => KeptText(text, style: NoteSheetText.factValue);

  /// The first of several and how many more, opened by a touch.
  Widget _folded(List<String> parts) => Semantics(
    button: true,
    label: '${parts.first} 외 ${parts.length - 1}개 더 보기',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _open = true),
      child: Row(
        children: <Widget>[
          Flexible(child: _value(parts.first)),
          const SizedBox(width: AppSpacing.s6),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.socialBrownSoft,
              borderRadius: BorderRadius.circular(AppRadii.chip),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: Text('+${parts.length - 1}', style: NoteSheetText.more),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final fact = widget.fact;
    final parts = fact.value.split(_separator);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        SizedBox(
          width: widget.nameWidth,
          child: Text(fact.label, style: NoteSheetText.factName),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) =>
                !_open &&
                    parts.length > 1 &&
                    _noteTextWidth(
                          context,
                          fact.value,
                          NoteSheetText.factValue,
                        ) >
                        constraints.maxWidth
                ? _folded(parts)
                : _value(fact.value),
          ),
        ),
      ],
    );
  }
}

/// How wide [text] is on one line in [style], a hair over.
double _noteTextWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width.ceilToDouble() + 1;
  painter.dispose();
  return width;
}

/// The cells two to a line. One whose value is too long for half the line
/// takes the whole line, and wraps there if it must.
class _NoteFactGrid extends StatelessWidget {
  const _NoteFactGrid({required this.cells});

  final List<_NoteFactCell> cells;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final whole = constraints.maxWidth;
      final half = ((whole - AppSpacing.lg) / 2).floorToDouble();
      return Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.md,
        children: <Widget>[
          for (final cell in cells)
            SizedBox(
              width:
                  _noteTextWidth(context, cell.value, _NoteText.value) <=
                      half - _NoteFactCell.labelWidth
                  ? half
                  : whole,
              child: cell,
            ),
        ],
      );
    },
  );
}

/// One fact on one line: its name in small grey, then its value, only read.
class _NoteFactCell extends StatelessWidget {
  const _NoteFactCell({required this.label, required this.value});

  final String label;
  final String value;

  /// The width of the name before the value.
  static const labelWidth = 86.0;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: <Widget>[
      SizedBox(
        width: labelWidth,
        child: Text(label, style: _NoteText.muted),
      ),
      Expanded(child: Text(value, style: _NoteText.value)),
    ],
  );
}
