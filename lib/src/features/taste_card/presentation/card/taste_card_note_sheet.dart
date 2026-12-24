part of '../taste_card_screen.dart';

// 테이스팅 노트: the drink's tasting sheet, on white cards. The bottle, then
// what its owner wrote of it, then 상세 기록: the look, the aromas of the
// nose, and the gauges of the palate and of the finish with the chosen step
// filled. A card answered before the gauges holds 질감 under 맛 and no rows
// of 여운. The sheet is only read; the owner's 수정, or a touch on an entry
// left blank, puts the page it is written on ([_NoteEditPage]) in its stead.

/// The room of the sheet: the page's sides and what lies between its cards.
abstract final class _NoteLayout {
  static const side = 20.0;
  static const between = AppSpacing.s10;
}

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
    this.onWrite,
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

  /// Opens the form; null where the note cannot be written.
  final VoidCallback? onWrite;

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
    padding: const EdgeInsets.fromLTRB(
      _NoteLayout.side,
      AppSpacing.xs,
      _NoteLayout.side,
      36,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _parts(),
    ),
  );

  List<Widget> _parts() {
    final note = _shownNote;
    return <Widget>[
      _NoteHead(
        note: note,
        product: product,
        recordedAt: recordedAt,
        recordPrice: recordPrice,
        entries: entries,
        recordMemo: entries == null ? null : recordMemo,
        onWrite: entries == null ? null : onWrite,
      ),
      const SizedBox(height: AppSpacing.xl),
      const KeptText('상세 기록', style: AppTextStyles.noteEditSection),
      const SizedBox(height: AppSpacing.sm),
      _NoteSenses(looks: _looks(note), rows: _senses(note)),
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
  List<_NoteLook> _looks(TasteCardNoteViewData note) {
    final appearance = note.appearance;
    if (appearance == null || (entries != null && !entries!.settled)) {
      return const <_NoteLook>[];
    }
    final chosen = <(TasteCardNoteChoiceViewData, TasteCardNoteOptionViewData)>[
      for (final group in appearance.groups)
        if (_optionOf(group, _lookOf(group)) case final option?)
          (group, option),
    ];
    final colour = lookColour(appearance.groups, <String, String>{
      for (final (group, option) in chosen) group.field: option.key,
    });
    return <_NoteLook>[
      for (final (group, option) in chosen)
        _NoteLook(choice: group, chosen: option, liquid: colour),
    ];
  }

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
/// that row's gauges: a small 느낀 향 before them, each with its picture,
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
    const SizedBox(height: AppSpacing.sm),
    _NoteNamedRow(
      name: Text('느낀 향', style: NoteSheetText.factName),
      child: KeyedSubtree(
        key: ValueKey<String>('taste-card-note-${stage.name}-aromas'),
        child: _NoteAromaGrid(
          groups: <TasteCardNoteGroupViewData>[
            TasteCardNoteGroupViewData(label: '느낀 향', marks: marks),
          ],
        ),
      ),
    ),
  ];
}

/// One row of the senses section: its name and what the reader answered.
typedef _NoteSenseRow = ({String key, String label, Widget content});

/// 상세 기록 in one card: the look side by side, the aromas beside their
/// name, then each stage's gauges under its name, a thin line between.
class _NoteSenses extends StatelessWidget {
  const _NoteSenses({required this.looks, required this.rows});

  final List<_NoteLook> looks;
  final List<_NoteSenseRow> rows;

  Widget _part(_NoteSenseRow row) {
    final name = Text(row.label, style: NoteSheetText.sense);
    return KeyedSubtree(
      key: ValueKey<String>('taste-card-note-${row.key}'),
      child: row.key == 'nose'
          ? _NoteNamedRow(name: name, child: row.content)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                name,
                const SizedBox(height: AppSpacing.s6),
                row.content,
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) => _NoteCard(
    key: const ValueKey<String>('taste-card-note-senses'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (looks.isNotEmpty) ...<Widget>[
          Row(
            children: <Widget>[
              for (final (index, look) in looks.indexed) ...<Widget>[
                if (index > 0) const SizedBox(width: AppSpacing.s10),
                // A texture's words are longer than a colour's.
                Expanded(flex: index == 0 ? 20 : 27, child: look),
              ],
            ],
          ),
          const _NoteRule(),
        ],
        for (final (index, row) in rows.indexed) ...<Widget>[
          if (index > 0) const _NoteRule(),
          _part(row),
        ],
      ],
    ),
  );
}

/// A name at the left of what it names, level with its first line.
class _NoteNamedRow extends StatelessWidget {
  const _NoteNamedRow({required this.name, required this.child});

  final Widget name;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.textScalerOf(context).scale(_notePictureSize),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: name,
        ),
      ),
      const SizedBox(width: AppSpacing.md),
      Expanded(child: child),
    ],
  );
}

/// A white card of the note.
class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.child,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.s14,
    ),
    super.key,
  });

  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppQuestionColors.card,
      borderRadius: BorderRadius.circular(AppRadii.noteCard),
      boxShadow: AppShadows.card,
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.noteCard),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// The thin line between two parts of a card.
class _NoteRule extends StatelessWidget {
  const _NoteRule();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
    child: SizedBox(
      height: 1,
      child: ColoredBox(color: AppColors.borderSubtle),
    ),
  );
}
