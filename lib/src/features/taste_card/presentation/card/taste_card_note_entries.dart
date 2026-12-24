part of '../taste_card_screen.dart';

// What was chosen of the drink's look, as the note reads it, and the chip an
// option is drawn as.

/// The option of [choice] whose key is [key]; null for none.
TasteCardNoteOptionViewData? _optionOf(
  TasteCardNoteChoiceViewData choice,
  String? key,
) {
  for (final option in choice.options) {
    if (option.key == key) return option;
  }
  return null;
}

/// How large a chosen colour or texture is drawn on a closed card of the
/// form.
const _readPictureSize = 26.0;

/// The one chosen of 외관: its glass, and beside it the choice's name over
/// the option's.
class _NoteLook extends StatelessWidget {
  const _NoteLook({
    required this.choice,
    required this.chosen,
    required this.liquid,
  });

  final TasteCardNoteChoiceViewData choice;
  final TasteCardNoteOptionViewData chosen;

  /// What a texture's glass holds: the colour chosen, amber with none.
  final Color? liquid;

  static const _glassHeight = 42.0;

  @override
  Widget build(BuildContext context) {
    final glass = LookPicker.glassOf(
      chosen,
      liquid: liquid,
      height: _glassHeight,
    );
    return Row(
      key: _noteOptionKey(choice, chosen),
      children: <Widget>[
        if (glass != null) ...<Widget>[
          glass,
          const SizedBox(width: AppSpacing.s10),
        ],
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(choice.label, style: NoteSheetText.factName),
              KeptText(chosen.label, style: NoteSheetText.lookValue),
            ],
          ),
        ),
      ],
    );
  }
}

/// The key of an option's chip or picture, by which it is found and
/// touched.
Key _noteOptionKey(
  TasteCardNoteChoiceViewData choice,
  TasteCardNoteOptionViewData option,
) => _noteChipKey(choice.field, option.key);

Key _noteChipKey(String field, String option) =>
    ValueKey<String>('taste-card-note-option-$field-$option');

/// An option as a chip: a quiet paper chip, and the chosen one a ticket
/// edged and written in the card's wine. With [onTap] it is touched to choose it.
class _NoteOptionChip extends StatelessWidget {
  const _NoteOptionChip({
    required this.option,
    required this.chosen,
    this.onTap,
    this.inkLabel = false,
    super.key,
  });

  final TasteCardNoteOptionViewData option;
  final bool chosen;
  final VoidCallback? onTap;

  /// Words in the text's own dark, chosen or not, as a question's answers
  /// are: only the ticket and its edge say which is chosen.
  final bool inkLabel;

  static final _plainInk = _DrinkHeaderText.category.copyWith(
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  static final _plain = _DrinkHeaderText.category.copyWith(
    fontWeight: FontWeight.w500,
    color: PaperInk.grey,
  );
  static final _chosen = _DrinkHeaderText.category.copyWith(
    fontWeight: FontWeight.w700,
    color: _TasteCardColors.wine,
  );
  static final _chosenInk = _chosen.copyWith(color: AppColors.textPrimary);

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.s6,
      ),
      decoration: BoxDecoration(
        color: chosen ? TasteCardGuideColors.ticket : PaperInk.chip,
        borderRadius: BorderRadius.circular(AppRadii.chip),
        // The plain chip keeps the edge's room, so choosing moves nothing.
        border: Border.all(
          color: chosen ? _TasteCardColors.wine : PaperInk.chip,
          width: 1.5,
        ),
      ),
      child: Text(
        option.label,
        style: chosen
            ? (inkLabel ? _chosenInk : _chosen)
            : inkLabel
            ? _plainInk
            : _plain,
      ),
    );
    final onTap = this.onTap;
    if (onTap == null) return chip;
    return Semantics(
      button: true,
      selected: chosen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

/// 재음용 의사 in the questionnaire's own words (있음, 애매함, 없음): the
/// card's word for it read back to the answer it was written from, a
/// skipped question as 애매함. A word no answer has stays as the card has
/// it.
String? _noteRevisitLabel(TasteCardNoteViewData note) {
  final word = note.revisit;
  if (word == null) return null;
  for (final MapEntry(key: id, value: said)
      in note.words?.revisit.entries ?? const <MapEntry<String, String>>[]) {
    if (said != word || !id.startsWith('revisit:')) continue;
    final intent = RevisitIntent.values
        .asNameMap()[id.substring('revisit:'.length)];
    if (intent != null) return RevisitQuestion.recordLabel(intent);
  }
  return word;
}
