part of '../taste_card_screen.dart';

// 상세 기록 of 노트 수정: a white card for each of 색상, 점성, 향, 맛과 질감 and
// 여운. Closed, a card says what is chosen, whole; touched, it opens on the
// question's own parts and leaves its words out.

class _NoteSensesForm extends StatefulWidget {
  const _NoteSensesForm({
    required this.note,
    required this.draft,
    required this.read,
  });

  final TasteCardNoteViewData note;
  final _NoteDraft draft;

  /// 향, 맛과 질감 and 여운 as the note reads them, shown where the answers
  /// cannot be changed.
  final List<_NoteSenseRow> read;

  @override
  State<_NoteSensesForm> createState() => _NoteSensesFormState();
}

class _NoteSensesFormState extends State<_NoteSensesForm> {
  static const _nose = 'nose';

  /// The glass of what is chosen, on a closed card.
  static const _glassHeight = 30.0;

  /// The cards open, by their keys.
  final _open = <String>{};

  _NoteDraft get _draft => widget.draft;

  /// The aromas this kind of drink often has, shown before the rest.
  static List<String> _oftenOf(SensoryQuestionnaireData questions) =>
      oftenAromas(questions.kind, questions.aromaMenu);

  void _toggle(String key) =>
      setState(() => _open.remove(key) ? null : _open.add(key));

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      if (widget.note.appearance case final appearance?)
        for (final group in appearance.groups)
          _look(
            group,
            lookColour(appearance.groups, <String, String>{
              for (final TasteCardNoteChoiceViewData(:field)
                  in appearance.groups)
                field: ?_draft.lookOf(field),
            }),
          ),
      if ((_draft.flow, _draft.answers?.questions) case (
        final flow?,
        final questions?,
      )) ...<Widget>[
        _noseCard(flow, questions),
        if (questions.gauges.palate.isNotEmpty)
          _stageCard(flow, questions, AromaStage.palate),
        if (questions.gauges.finish.isNotEmpty)
          _stageCard(flow, questions, AromaStage.finish),
      ] else
        for (final row in widget.read)
          _NoteSenseCard(id: row.key, label: row.label, child: row.content),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (index, card) in cards.indexed) ...<Widget>[
          if (index > 0) const SizedBox(height: AppSpacing.s10),
          card,
        ],
      ],
    );
  }

  /// 색상 or 점성, in the glasses the record's first question asks it with; a
  /// texture's hold [liquid], the colour kept.
  Widget _look(TasteCardNoteChoiceViewData group, Color? liquid) {
    final id = 'appearance-${group.field}';
    final chosen = _optionOf(group, _draft.lookOf(group.field));
    return _NoteSenseCard(
      id: id,
      label: group.label,
      words: <String>[?chosen?.label],
      picture: chosen == null
          ? null
          : LookPicker.glassOf(chosen, liquid: liquid, height: _glassHeight),
      open: _open.contains(id),
      onToggle: () => _toggle(id),
      child: LookPicker(
        choice: group,
        chosen: chosen?.key,
        liquid: liquid,
        onChoose: (key) => _draft.setAppearance(group.field, key),
      ),
    );
  }

  Widget _noseCard(
    SensoryQuestionFlow flow,
    SensoryQuestionnaireData questions,
  ) {
    // Nothing sensed is left: 완료 brings the page here, and the card opens
    // on what is missing.
    final wrong = _draft.isWrong(_NoteDraft.senses);
    void toggle(String key) => _draft.answer((flow) => flow.toggleAroma(key));
    String word(String key) => questions.registry.aromaLabel(key) ?? key;
    const prefix = 'aroma:nose:';
    final often = _oftenOf(questions);
    return _NoteSenseCard(
      key: _draft.sensesKey,
      id: _nose,
      label: '향',
      words: flow.aromas.map(word).toList(),
      wrong: wrong,
      open: wrong || _open.contains(_nose),
      onToggle: () => _toggle(_nose),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AromaChips(
            aromas: often,
            selected: flow.aromas,
            onToggle: toggle,
            keyPrefix: prefix,
            label: word,
          ),
          const SizedBox(height: AppSpacing.s10),
          AromaFinder(
            title: '다른 향 찾기',
            menu: questions.aromaMenu,
            often: often,
            selected: flow.aromas,
            onToggle: toggle,
            keyPrefix: prefix,
            label: word,
          ),
        ],
      ),
    );
  }

  /// The gauges of the palate or of the finish, and the aromas felt there
  /// under them.
  Widget _stageCard(
    SensoryQuestionFlow flow,
    SensoryQuestionnaireData questions,
    AromaStage stage,
  ) {
    final (label, finder, gauges) = stage == AromaStage.palate
        ? ('맛과 질감', '입안에서 느낀 향', questions.gauges.palate)
        : ('여운', '삼킨 뒤에 남은 향', questions.gauges.finish);
    return _NoteSenseCard(
      id: stage.name,
      label: label,
      words: <String>[
        for (final gauge in gauges)
          if (flow.level(gauge.axis) case final level?) gauge.wordAt(level),
      ],
      open: _open.contains(stage.name),
      onToggle: () => _toggle(stage.name),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SensoryGaugeList(
            gauges: gauges,
            levelOf: flow.level,
            onChoose: (axis, level) =>
                _draft.answer((flow) => flow.chooseLevel(axis, level)),
          ),
          const SizedBox(height: AppSpacing.s14),
          AromaFinder(
            title: finder,
            note: '선택',
            menu: questions.aromaMenu,
            often: _oftenOf(questions),
            oftenTitle: '${questions.kind.name}에서 자주 나는 향',
            selected: flow.aromasAt(stage),
            onToggle: (key) =>
                _draft.answer((flow) => flow.toggleAromaAt(stage, key)),
            keyPrefix: 'aroma:${stage.name}:',
            label: (key) => questions.registry.aromaLabel(key) ?? key,
          ),
        ],
      ),
    );
  }
}

/// One card of 상세 기록. With no [onToggle] it is only read, always open.
class _NoteSenseCard extends StatelessWidget {
  const _NoteSenseCard({
    required this.id,
    required this.label,
    required this.child,
    this.words = const <String>[],
    this.picture,
    this.open = true,
    this.wrong = false,
    this.onToggle,
    super.key,
  });

  final String id;
  final String label;

  /// What is chosen, said while the card is closed.
  final List<String> words;

  /// The picture of what is chosen, before its word.
  final Widget? picture;
  final bool open;

  /// Edges the card in red: something is missing here.
  final bool wrong;
  final VoidCallback? onToggle;
  final Widget child;

  static const _labelWidth = 70.0;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey<String>('taste-card-note-$id'),
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
    decoration: BoxDecoration(
      color: AppQuestionColors.card,
      borderRadius: BorderRadius.circular(AppRadii.noteCard),
      border: Border.all(
        color: wrong ? AppColors.statusError : AppQuestionColors.cardEdge,
        width: wrong ? 1.4 : 1,
      ),
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: AppQuestionColors.cardShadow,
          blurRadius: 16,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: onToggle != null,
          expanded: onToggle == null ? null : open,
          child: GestureDetector(
            key: ValueKey<String>('taste-card-note-$id-head'),
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: _head(),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.lg),
            child: child,
          ),
      ],
    ),
  );

  Widget _head() => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 58),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: _labelWidth,
            child: Text(label, style: AppTextStyles.noteEditLabel),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: open ? const SizedBox.shrink() : _chosen()),
          if (onToggle != null) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            AppIcon(
              open ? AppIconAsset.chevronUp : AppIconAsset.expand,
              size: AppSizes.iconMd,
              color: AppColors.actionPrimary,
            ),
          ],
        ],
      ),
    ),
  );

  Widget _chosen() {
    if (words.isEmpty) {
      return Text(
        '선택해 주세요',
        style: AppTextStyles.noteEditValue.copyWith(
          color: AppQuestionColors.fieldHint,
        ),
      );
    }
    return Row(
      children: <Widget>[
        if (picture case final picture?) ...<Widget>[
          picture,
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: KeptText(
            // Each choice stays on one line where it fits.
            words.map((word) => word.replaceAll(' ', '\u00a0')).join(' · '),
            style: AppTextStyles.noteEditValue,
          ),
        ),
      ],
    );
  }
}
