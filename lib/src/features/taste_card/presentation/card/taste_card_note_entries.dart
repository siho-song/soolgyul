part of '../taste_card_screen.dart';

// What was chosen of the drink's look, as the note reads it.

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
