part of '../taste_card_screen.dart';

// The head of the 테이스팅 노트, 기본 정보: the card's own drink header, then
// what else the catalog knows of the bottle and what the record says of the
// drinking as small cells two to a line, the owner's form, then 총평.

/// The catalog photo when the drink has one, and beside it the drink, its
/// name in its own language in grey, the line the card's header writes
/// (레드 와인 · 14% · 2026.11.15) and the owner's stars. On the owner's
/// note only read, 재음용 의사, the price and where it was bought stand in
/// one line under it, and every entry is drawn, a blank one as "-" and
/// unmarked stars, so the owner sees what is left to write, and 총평 under
/// them. Under a line, the bottle's other facts with the wine's 빈티지;
/// under another, the rest of what the owner wrote: a name and its value on
/// one line, two to a line where they fit, a long value across the line.
///
/// On a sheet the owner writes on, the form's boxes stand where the note
/// reads them (see [_NoteEditForm]); the catalog's facts are not touched.
class _NoteHead extends StatelessWidget {
  const _NoteHead({
    required this.number,
    required this.note,
    required this.product,
    required this.recordedAt,
    required this.recordPrice,
    required this.entries,
    required this.recordMemo,
    required this.draft,
  });

  final String number;
  final TasteCardNoteViewData note;
  final TasteCardProductViewData product;
  final DateTime? recordedAt;
  final RecordPriceEditor? recordPrice;

  /// What the owner entered on the sheet; null on another's card.
  final TastingNoteEditor? entries;

  /// The record's 총평; null on another's card.
  final RecordMemoEditor? recordMemo;

  /// The form in edit mode; null while the note is only read.
  final _NoteDraft? draft;

  /// Larger than on the card: the sheet's head is about the bottle.
  static const _photoSize = 68.0;

  /// What an entry the owner left blank shows.
  static const blank = '-';

  /// Whether the owner's own note is read, with what they wrote at hand:
  /// then every entry is drawn, a blank one as [blank].
  bool get _ownRead =>
      draft == null && entries?.note != null && _readFailure == null;

  /// 재음용 의사, the price and where it was bought, side by side under the
  /// drink on the owner's note.
  List<_NoteFactCell> _quickCells() {
    final price = recordPrice?.price;
    return <_NoteFactCell>[
      _NoteFactCell(
        key: const ValueKey<String>('taste-card-note-revisit'),
        label: '재음용 의사',
        value: _noteRevisitLabel(note) ?? blank,
      ),
      _NoteFactCell(
        key: const ValueKey<String>('taste-card-note-price'),
        label: '구매 가격',
        value: switch (price?.amount) {
          final won? => '${formatWon(won)}원',
          null => blank,
        },
      ),
      _NoteFactCell(
        key: const ValueKey<String>('taste-card-note-place'),
        label: '구매처',
        value: price?.place ?? blank,
      ),
    ];
  }

  /// What else the owner wrote, as cells when the note is read; a blank
  /// one as [blank].
  List<_NoteFactCell> _writtenCells() {
    final entries = this.entries;
    final written = entries?.note;
    if (entries == null || written == null) return const <_NoteFactCell>[];
    _NoteFactCell day(String field, DateTime? day, String label) =>
        _NoteFactCell(
          key: ValueKey<String>('taste-card-note-$field'),
          label: label,
          value: day == null ? blank : dotDay(day),
        );
    _NoteFactCell words(String field, String? text, String label) =>
        _NoteFactCell(
          key: ValueKey<String>('taste-card-note-$field'),
          label: label,
          value: text ?? blank,
        );
    final serving = note.serving;
    final ways = serving == null
        ? ''
        : <String>[
            for (final option in serving.options)
              if (entries.servings.contains(option.key)) option.chosenLabel,
          ].join(' · ');
    return <_NoteFactCell>[
      day('purchased_on', written.purchasedOn, '구매 날짜'),
      if (serving != null)
        _NoteFactCell(
          key: const ValueKey<String>('taste-card-note-serving'),
          label: serving.label,
          value: ways.isEmpty ? blank : ways,
        ),
      words('companion_place', written.companionPlace, '누구와 어디서'),
      words('pairing', written.pairing, '페어링'),
    ];
  }

  /// The wine's 빈티지 the owner wrote, read beside the bottle's facts.
  _NoteFactCell? _vintageCell() {
    final written = entries?.note;
    if (!product.isWine || written == null) return null;
    return _NoteFactCell(
      key: const ValueKey<String>('taste-card-note-vintage'),
      label: '빈티지',
      value: '${written.vintageYear ?? 'NV'}',
    );
  }

  /// What the owner's own entries, price or 총평 failed to be read with;
  /// null once they are read or while they are read.
  Object? get _readFailure =>
      entries?.loadError ?? recordPrice?.loadError ?? recordMemo?.loadError;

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

  _NoteFactCell? _revisitCell() => switch (_noteRevisitLabel(note)) {
    final revisit? => _NoteFactCell(
      key: const ValueKey<String>('taste-card-note-revisit'),
      label: '재음용 의사',
      value: revisit,
    ),
    null => null,
  };

  @override
  Widget build(BuildContext context) => _NoteSection(
    sectionKey: 'head',
    number: number,
    label: '기본 정보',
    children: _parts(context),
  );

  List<Widget> _parts(BuildContext context) {
    final photoUrl = _catalogPhotoUrl(product);
    final line = _drinkFactsLine(product, recordedAt);
    final draft = this.draft;
    final memo = recordMemo?.memo;
    // The bottle's facts with the wine's 빈티지, then under a line of their
    // own the rest of what the member wrote.
    final facts = <_NoteFactCell>[
      for (final fact in note.facts)
        _NoteFactCell(label: fact.label, value: fact.value),
      if (draft == null) ?_vintageCell(),
    ];
    Widget form(_NoteFormPart part, {String? key}) => _NoteEditForm(
      key: key == null ? null : ValueKey<String>(key),
      part: part,
      draft: draft!,
      serving: note.serving,
      revisit: _noteRevisitLabel(note),
      isWine: product.isWine,
    );
    final written = <_NoteFactCell>[
      if (draft == null) ...<_NoteFactCell>[
        // Another's card shows the price as the card has it.
        if (entries == null) ...<_NoteFactCell>[
          if (recordPrice?.price?.amount case final won?)
            _NoteFactCell(label: '구매 가격', value: '${formatWon(won)}원'),
          ?_revisitCell(),
        ] else
          ..._writtenCells(),
      ],
    ];
    return <Widget>[
      Row(
        children: <Widget>[
          if (photoUrl != null) ...<Widget>[
            DrinkResultPhoto(url: photoUrl, selected: false, size: _photoSize),
            const SizedBox(width: AppSpacing.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(product.drinkNameSnapshot, style: _DrinkHeaderText.name),
                if (note.originalName case final original?)
                  Text(original, style: _NoteText.muted),
                if (line.isNotEmpty)
                  Text(line, style: _DrinkHeaderText.category),
                // The member's stars when the note is read: unmarked on
                // their own note when none were given.
                if (draft == null)
                  if (entries?.note?.rating?.toDouble() ??
                          (_ownRead ? 0.0 : null)
                      case final stars?)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xxs),
                      child: _NoteStars(rating: stars, size: AppSizes.iconSm),
                    ),
              ],
            ),
          ),
        ],
      ),
      if (_ownRead) ...<Widget>[
        const SizedBox(height: AppSpacing.lg),
        Row(
          key: const ValueKey<String>('taste-card-note-quick'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (final (index, cell) in _quickCells().indexed) ...<Widget>[
              if (index > 0) const SizedBox(width: AppSpacing.md),
              Expanded(child: _NoteQuickCell(cell)),
            ],
          ],
        ),
      ],
      // 총평 under them, across the line.
      if (draft == null &&
          _readFailure == null &&
          (memo != null && memo.isNotEmpty || _ownRead)) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        _NoteQuickCell(
          _NoteFactCell(
            key: const ValueKey<String>('taste-card-note-memo-overall'),
            label: '총평',
            value: memo != null && memo.isNotEmpty ? memo : blank,
          ),
        ),
      ],
      // In edit mode the form stands where the note reads its parts.
      if (draft != null) ...<Widget>[
        const SizedBox(height: AppSpacing.lg),
        form(_NoteFormPart.top, key: 'taste-card-note-form'),
      ],
      if (facts.isNotEmpty || draft != null && product.isWine) ...<Widget>[
        const _ParagraphRule(),
        if (facts.isNotEmpty) _NoteFactGrid(cells: facts),
        if (draft != null && product.isWine) ...<Widget>[
          if (facts.isNotEmpty) const SizedBox(height: AppSpacing.md),
          form(_NoteFormPart.bottle),
        ],
      ],
      if (written.isNotEmpty) ...<Widget>[
        const _ParagraphRule(),
        _NoteFactGrid(cells: written),
      ],
      // What the owner wrote could not be read: said so, not drawn as a
      // record with nothing written.
      if (draft == null && entries != null && _readFailure != null) ...<Widget>[
        const _ParagraphRule(),
        AppCardError(
          key: const ValueKey<String>('taste-card-note-read-failed'),
          message: '테이스팅 노트를 불러오지 못했어요. 다시 시도해 주세요.',
          error: _readFailure,
          onRetry: _readAgain,
        ),
      ] else if (draft != null) ...<Widget>[
        const _ParagraphRule(),
        form(_NoteFormPart.rest),
      ],
    ];
  }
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
                  _fitsOneLine(
                    context,
                    cell.shown,
                    half - _NoteFactCell.labelWidth,
                  )
                  ? half
                  : whole,
              child: cell,
            ),
        ],
      );
    },
  );

  /// Whether [text] in a value's style stays on one line of [width].
  static bool _fitsOneLine(BuildContext context, String text, double width) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(_NoteText.value),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final fits = painter.width <= width;
    painter.dispose();
    return fits;
  }
}

/// One fact on one line: its name in small grey, then its value, only read.
class _NoteFactCell extends StatelessWidget {
  const _NoteFactCell({required this.label, required this.value, super.key});

  final String label;
  final String value;

  /// What the cell writes under its name.
  String get shown => value;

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

/// One of the three facts at the top: its name in small grey over its
/// value.
class _NoteQuickCell extends StatelessWidget {
  const _NoteQuickCell(this.cell);

  final _NoteFactCell cell;

  @override
  Widget build(BuildContext context) => Column(
    key: cell.key,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(cell.label, style: _NoteText.muted),
      Text(cell.value, style: _NoteText.value),
    ],
  );
}
