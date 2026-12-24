part of '../taste_card_screen.dart';

// 노트 수정: the 테이스팅 노트 as a page of its own to write on. One line for
// the bottle, a white card with what was thought of it (평점, 총평, 재음용
// 의사), one with how it was bought and drunk, then 상세 기록, a card for each
// part sensed. What it shows is the draft's ([_NoteDraft]).

/// The brown edge of what is chosen.
const _chosenBorder = BorderSide(color: AppColors.actionPrimary, width: 2);

/// The page the note is written on.
class _NoteEditPage extends StatelessWidget {
  const _NoteEditPage({
    required this.note,
    required this.product,
    required this.recordedAt,
    required this.draft,
    required this.readSenses,
  });

  final TasteCardNoteViewData note;
  final TasteCardProductViewData product;
  final DateTime? recordedAt;
  final _NoteDraft draft;

  /// 향, 맛과 질감 and 여운 as the note reads them, shown where the answers
  /// cannot be changed.
  final List<_NoteSenseRow> readSenses;

  static const _between = 18.0;
  static const _gap = SizedBox(height: _between);

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey<String>('taste-card-note-scroll'),
    primary: true,
    physics: const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    ),
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.xs,
      AppSpacing.lg,
      AppSpacing.xxxl,
    ),
    child: ListenableBuilder(
      listenable: draft,
      builder: (context, _) => Column(
        key: const ValueKey<String>('taste-card-note-form'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _bottle(),
          const SizedBox(height: AppSpacing.md),
          _NoteEditCard(children: _thoughts()),
          const SizedBox(height: AppSpacing.s10),
          _NoteEditCard(children: _occasion(context)),
          const SizedBox(height: AppSpacing.xl),
          Text('상세 기록', style: AppTextStyles.noteEditSection),
          const SizedBox(height: AppSpacing.sm),
          _NoteSensesForm(note: note, draft: draft, read: readSenses),
        ],
      ),
    ),
  );

  /// The bottle in one line: its photo, its name and what kind it is.
  Widget _bottle() {
    final photoUrl = _catalogPhotoUrl(product);
    final facts = _drinkFactsLine(product, recordedAt);
    return Row(
      children: <Widget>[
        if (photoUrl != null) ...<Widget>[
          DrinkResultPhoto(url: photoUrl, selected: false, size: 48),
          const SizedBox(width: AppSpacing.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              KeptText(
                product.drinkNameSnapshot,
                style: AppTextStyles.noteEditField.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (facts.isNotEmpty)
                Text(facts, style: AppTextStyles.noteEditFacts),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _thoughts() => <Widget>[
    _NoteFormField(
      key: draft.box(_DraftBox.rating).key,
      label: '평점',
      child: _NoteStarsInput(rating: draft.rating, onChanged: draft.setRating),
    ),
    _gap,
    _text(
      _DraftBox.overall,
      '총평',
      '이 술을 한 줄로 남겨 보세요',
      maxLength: TastingNote.memoMaxLength,
      maxLines: 5,
    ),
    _gap,
    _NoteFormField(label: '재음용 의사', child: _revisit()),
  ];

  /// The three answers, or, where the answers cannot be changed, the card's
  /// own word for it.
  Widget _revisit() {
    const key = ValueKey<String>('taste-card-note-revisit');
    final flow = draft.flow;
    if (flow == null) {
      return DecoratedBox(
        key: key,
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s14),
          child: Text(
            _noteRevisitLabel(note) ?? _NoteHead.blank,
            style: AppTextStyles.noteEditField,
          ),
        ),
      );
    }
    final shown = switch (flow.revisit) {
      final intent? => RevisitQuestion.recordAnswer(intent),
      null => null,
    };
    return _NoteRevisitInput(
      key: key,
      shown: shown,
      onChoose: (intent) {
        // The answer shown, touched: nothing was answered again, and a
        // skipped question stays the skipped one it is stored as.
        if (intent == shown) return;
        draft.answer((flow) => flow.setRevisit(intent));
      },
    );
  }

  List<Widget> _occasion(BuildContext context) => <Widget>[
    if (product.isWine) ...<Widget>[
      _NoteFormField(
        key: draft.box(_DraftBox.vintage).key,
        label: '빈티지',
        child: Align(
          alignment: Alignment.centerLeft,
          child: VintageField(
            controller: draft.box(_DraftBox.vintage).controller,
            focusNode: draft.box(_DraftBox.vintage).focus,
            nonVintage: draft.nonVintage,
            keyPrefix: 'taste-card-note',
            hasError: draft.isWrong(_DraftBox.vintage),
          ),
        ),
      ),
      _gap,
    ],
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: _text(
            _DraftBox.price,
            '구매 가격(원)',
            '50,000',
            keyboard: TextInputType.number,
            formatters: const <TextInputFormatter>[_WonFormatter()],
            maxLength: 10,
          ),
        ),
        const SizedBox(width: AppSpacing.s10),
        Expanded(
          child: _text(
            _DraftBox.place,
            '구매처',
            '와인샵',
            maxLength: TastingNote.purchasePlaceMaxLength,
          ),
        ),
      ],
    ),
    _gap,
    _NoteFormField(
      label: '구매 날짜',
      child: _NoteDayField(
        day: draft.purchasedOn,
        onTap: () => _chooseDay(context),
      ),
    ),
    if (note.serving case final serving?) ...<Widget>[
      _gap,
      _NoteFormField(
        label: serving.label,
        child: _NoteServingInput(
          key: const ValueKey<String>('taste-card-note-serving'),
          serving: serving,
          chosen: draft.servings,
          onChanged: draft.setServings,
        ),
      ),
    ],
    _gap,
    _text(
      _DraftBox.pairing,
      '페어링',
      '스테이크, 치즈',
      maxLength: TastingNote.pairingMaxLength,
    ),
    _gap,
    _text(
      _DraftBox.companionPlace,
      '누구와 어디서',
      '친구와 집에서',
      maxLength: TastingNote.companionPlaceMaxLength,
    ),
  ];

  Future<void> _chooseDay(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await _showNoteDayPopup(context, draft.purchasedOn);
    if (chosen != null) draft.setPurchasedOn(chosen.day);
  }

  Widget _text(
    String key,
    String label,
    String hint, {
    TextInputType keyboard = TextInputType.text,
    List<TextInputFormatter>? formatters,
    required int maxLength,
    int maxLines = 1,
  }) {
    final box = draft.box(key);
    final prose = maxLines > 1;
    return _NoteFormField(
      key: box.key,
      label: label,
      child: AppTextField(
        key: ValueKey<String>('taste-card-note-$key'),
        controller: box.controller,
        focusNode: box.focus,
        hintText: hint,
        size: AppTextFieldSize.compact,
        textStyle: prose
            ? AppTextStyles.noteEditProse
            : AppTextStyles.noteEditField,
        hintStyle: AppTextStyles.noteEditHint,
        borderColor: AppQuestionColors.fieldLine,
        horizontalPadding: AppSpacing.s14,
        maxLength: maxLength,
        maxLines: maxLines,
        minLines: prose ? 3 : null,
        keyboardType: prose ? TextInputType.multiline : keyboard,
        // Counted as the server counts it, which a flag or ❤️ fills more.
        inputFormatters: <TextInputFormatter>[
          ...?formatters,
          ServerLengthFormatter(maxLength),
        ],
        textInputAction: prose ? TextInputAction.newline : TextInputAction.done,
        onFieldSubmitted: (_) => box.focus.unfocus(),
      ),
    );
  }
}

/// A white card of the form.
class _NoteEditCard extends StatelessWidget {
  const _NoteEditCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppQuestionColors.card,
      borderRadius: BorderRadius.circular(AppRadii.noteCard),
      boxShadow: AppShadows.card,
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        18,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// A box's name over the box.
class _NoteFormField extends StatelessWidget {
  const _NoteFormField({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  static const _gap = 7.0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text(label, style: AppTextStyles.noteEditLabel),
      const SizedBox(height: _gap),
      child,
    ],
  );
}
