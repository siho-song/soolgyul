part of '../taste_card_screen.dart';

// 테이스팅 노트: the drink's tasting sheet (시음 기록). The head names the drink and
// what the catalog knows of the bottle; under it one section holds 향, 맛
// and 여운 as rows of a table, as the questionnaire's three steps ask them:
// the aromas of the nose as chips, the gauges of the palate and of the
// finish as the questionnaire's bars with the chosen step filled. A card
// answered before the gauges holds 질감 under 맛 and no rows of 여운. The
// sections are numbered from the head down. A part nobody answered keeps
// its place and says so. The sheet is only read; the owner's 수정 puts the
// page it is written on ([_NoteEditPage]) in its stead.

class _NoteSheet extends StatelessWidget {
  const _NoteSheet({
    required this.note,
    required this.product,
    required this.recordedAt,
    this.recordPrice,
    this.entries,
    this.recordMemo,
    this.answers,
    this.draft,
  });

  final TasteCardNoteViewData note;
  final TasteCardProductViewData product;
  final DateTime? recordedAt;

  /// The app record's price; null on a card with no app record.
  final RecordPriceEditor? recordPrice;

  /// What the owner entered on this sheet; null leaves the sheet read only.
  final TastingNoteEditor? entries;

  /// The record's one-line memo, written here as 총평.
  final RecordMemoEditor? recordMemo;

  /// The record's answers, corrected from this sheet; null leaves them as
  /// the card has them.
  final TasteCardAnswersEditor? answers;

  /// The form in edit mode; null while the note is only read.
  final _NoteDraft? draft;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Each is read after the card opens and changes as the owner writes.
    listenable: Listenable.merge(<Listenable>[
      ?recordPrice,
      ?entries,
      ?recordMemo,
      ?answers,
      ?draft,
    ]),
    builder: (context, _) {
      if (draft case final draft?) return _editPage(draft);
      return _readPage();
    },
  );

  /// The answers, where they can be changed from this sheet.
  TasteCardAnswersEditor? get _answers => entries == null ? null : answers;

  /// The note as it stands: a part answered again is drawn from its answers
  /// until the card is written again.
  TasteCardNoteViewData get _shownNote => _answers?.redrawn(note) ?? note;

  Widget _editPage(_NoteDraft draft) {
    final note = _shownNote;
    return _NoteEditPage(
      note: note,
      product: product,
      recordedAt: recordedAt,
      draft: draft,
      readSenses: _senses(note),
    );
  }

  Widget _readPage() => SingleChildScrollView(
    key: const ValueKey<String>('taste-card-note-scroll'),
    // On every platform the tab's controller, which the screen scrolls to
    // the top once edit mode ends.
    primary: true,
    physics: const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    ),
    padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.xxxl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _parts(),
    ),
  );

  List<Widget> _parts() {
    final note = _shownNote;
    return <Widget>[
      _NoteHead(
        number: '01',
        note: note,
        product: product,
        recordedAt: recordedAt,
        recordPrice: recordPrice,
        entries: entries,
        recordMemo: entries == null ? null : recordMemo,
      ),
      _NoteSensesSection(
        number: '02',
        rows: <_NoteSenseRow>[..._look(note), ..._senses(note)],
      ),
    ];
  }

  /// The look chosen: the record's own note where the reader may read it (a
  /// member's record), and otherwise what the server sent with the card (a
  /// visitor's card, a card just claimed).
  String? _lookOf(TasteCardNoteChoiceViewData group) => switch (entries?.note) {
    final written? => chosenLook(written, group.field),
    null => group.chosenKey,
  };

  /// The 색상 and 점성 chosen, where the drink's look is noted.
  List<_NoteSenseRow> _look(TasteCardNoteViewData note) => <_NoteSenseRow>[
    if (note.appearance case final appearance?
        when entries == null || entries!.settled)
      for (final group in appearance.groups)
        if (_lookOf(group) case final chosen?)
          (
            key: 'appearance-${group.field}',
            label: group.label,
            content: _NoteChoice(choice: group, chosenKey: chosen),
          ),
  ];

  /// 향, 맛과 질감 and 여운 as they are read.
  List<_NoteSenseRow> _senses(TasteCardNoteViewData note) {
    // A card answered on the gauges holds the finish's as rows; its gauges
    // are written as the words the reader chose.
    final worded = note.finishBalance != null;
    return <_NoteSenseRow>[
      (key: 'nose', label: '향', content: _NoteAromaGrid(groups: note.nose)),
      (
        key: 'palate',
        label: '맛과 질감',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _NoteBalanceRows(rows: note.balance, worded: worded),
            // A card answered before the gauges also holds 질감.
            if (!worded &&
                note.texture.any(
                  (group) => group.marks.isNotEmpty,
                )) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _NoteAromaChips(groups: note.texture),
            ],
            ..._stageAromas(AromaStage.palate, entries, _answers),
          ],
        ),
      ),
      (
        key: 'finish',
        label: '여운',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _NoteBalanceRows(
              rows: note.finishBalance ?? const [],
              worded: worded,
            ),
            ..._stageAromas(AromaStage.finish, entries, _answers),
          ],
        ),
      ),
    ];
  }
}

/// The aromas the owner noted at [stage] (the palate or the finish), under
/// that row's gauges: a small 느낀 향 over them, each with its picture,
/// named by the questionnaire's words. Nothing until the note and those
/// words are read; the words are asked for once the note holds any.
List<Widget> _stageAromas(
  AromaStage stage,
  TastingNoteEditor? entries,
  TasteCardAnswersEditor? answers,
) {
  final keys = switch (stage) {
    AromaStage.palate => entries?.note?.palateAromas,
    AromaStage.finish => entries?.note?.finishAromas,
    AromaStage.nose => null,
  };
  if (keys == null || keys.isEmpty || answers == null) return const [];
  final registry = answers.questions?.registry;
  if (registry == null) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => answers.readAromaWords(),
    );
    return const [];
  }
  final marks = <TasteCardNoteMarkViewData>[
    for (final key in keys)
      if (registry.aromaLabel(key) case final label?)
        TasteCardNoteMarkViewData(label: label, aromaKey: key),
  ];
  if (marks.isEmpty) return const [];
  return <Widget>[
    const SizedBox(height: AppSpacing.lg),
    Text('느낀 향', style: _NoteText.muted),
    const SizedBox(height: AppSpacing.sm),
    KeyedSubtree(
      key: ValueKey<String>('taste-card-note-${stage.name}-aromas'),
      child: _NoteAromaGrid(
        groups: <TasteCardNoteGroupViewData>[
          TasteCardNoteGroupViewData(label: '느낀 향', marks: marks),
        ],
      ),
    ),
  ];
}

/// One row of the senses section: its name and what the reader answered.
typedef _NoteSenseRow = ({String key, String label, Widget content});

/// 상세 기록: 색상 and 점성, then 향, 맛과 질감 and 여운, in one box, as a two-column table: a small grey name at
/// the left, what the reader answered at the right, a thin rule between
/// rows.
class _NoteSensesSection extends StatelessWidget {
  const _NoteSensesSection({required this.number, required this.rows});

  final String number;
  final List<_NoteSenseRow> rows;

  static const labelWidth = 72.0;

  static Widget rowOf(_NoteSenseRow row, {required bool first}) {
    return DecoratedBox(
      key: ValueKey<String>('taste-card-note-${row.key}'),
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: _TasteCardColors.ticketLine)),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          top: first ? 0 : AppSpacing.xxl,
          bottom: AppSpacing.xxl,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: labelWidth,
              child: Text(row.label, style: _NoteText.muted),
            ),
            Expanded(child: row.content),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _NoteSection(
    sectionKey: 'senses',
    number: number,
    label: '상세 기록',
    children: <Widget>[
      for (final (index, row) in rows.indexed) rowOf(row, first: index == 0),
    ],
  );
}

/// One part of the sheet on the page, a line above every part but the
/// first, under a heading like a reason section's: its number, then its
/// name.
class _NoteSection extends StatelessWidget {
  const _NoteSection({
    required this.sectionKey,
    required this.number,
    required this.label,
    required this.children,
  });

  final String sectionKey;
  final String number;
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return _CardBox(
      key: ValueKey<String>('taste-card-note-$sectionKey'),
      children: <Widget>[
        if (number != '01') const AppSectionRule(),
        _NumberedSectionLabel(number: number, label: label),
        const SizedBox(height: AppSpacing.xl),
        ...children,
      ],
    );
  }
}
