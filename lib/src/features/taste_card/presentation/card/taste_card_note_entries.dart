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

/// Keep a skipped answer distinct from the explicit middle option.
String? _noteRevisitLabel(TasteCardNoteViewData note) {
  final word = note.revisit;
  if (word == null) {
    return note.words == null ? null : RevisitQuestion.recordLabel(null);
  }
  for (final MapEntry(key: id, value: said)
      in note.words?.revisit.entries ?? const <MapEntry<String, String>>[]) {
    if (said != word || !id.startsWith('revisit:')) continue;
    final intent = RevisitQuestion.fromStoredName(
      id.substring('revisit:'.length),
    );
    if (intent != null) return RevisitQuestion.recordLabel(intent);
  }
  // Older cards sometimes lack the option dictionary.
  return switch (word) {
    '애매해요' ||
    '모르겠음' ||
    'unknown' ||
    'unsure' => RevisitQuestion.recordLabel(RevisitIntent.unsure),
    '무난' => RevisitQuestion.recordLabel(RevisitIntent.wouldAcceptAgain),
    _ => word,
  };
}
