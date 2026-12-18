part of '../taste_card_screen.dart';

// The parts a friend's feed card borrows from the 테이스팅 노트: the bottle's
// head with the stars under its line, the facts and 총평.

/// The bottle at the head of a note: its photo when it has one, its name, its
/// name in its own language in grey, the line under it (레드 와인 · 14%) and,
/// under that, the stars when given.
class TasteCardNoteBottle extends StatelessWidget {
  const TasteCardNoteBottle({
    required this.photoUrl,
    required this.name,
    required this.line,
    this.originalName,
    this.rating,
    this.lineKey,
    this.placeLine,
    this.placeLineKey,
    this.ratingKey,
    this.compact = false,
    super.key,
  });

  final String? photoUrl;
  final String name;
  final String? originalName;

  /// The line under the name; empty draws none.
  final String line;
  final double? rating;
  final Key? lineKey;

  /// A small muted line right under [line] (where the drink comes from).
  final String? placeLine;
  final Key? placeLineKey;
  final Key? ratingKey;

  /// The head of a feed card: the photo stands at the top, level with the
  /// first line of the name, and the name is a little smaller and breaks
  /// between its words only, two lines at most.
  final bool compact;

  /// Larger than on the card: the note's head is about the bottle.
  static const _photoSize = 68.0;

  /// How much smaller the name is on a feed card.
  static const _compactNameShrink = 2.0;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: compact
        ? CrossAxisAlignment.start
        : CrossAxisAlignment.center,
    children: <Widget>[
      if (photoUrl != null) ...<Widget>[
        DrinkResultPhoto(url: photoUrl, selected: false, size: _photoSize),
        const SizedBox(width: AppSpacing.md),
      ],
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (compact)
              WordWrappedText(
                name,
                maxLines: 2,
                style: _DrinkHeaderText.name.copyWith(
                  fontSize:
                      _DrinkHeaderText.name.fontSize! - _compactNameShrink,
                ),
              )
            else
              Text(name, style: _DrinkHeaderText.name),
            if (originalName case final original?)
              Text(original, style: _NoteText.muted),
            if (line.isNotEmpty)
              Text(
                line,
                key: lineKey,
                maxLines: compact ? 2 : null,
                overflow: compact ? TextOverflow.ellipsis : null,
                style: _DrinkHeaderText.category,
              ),
            if (placeLine case final place?)
              Text(
                place,
                key: placeLineKey,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _DrinkHeaderText.category,
              ),
            if (rating case final stars?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: KeyedSubtree(
                  key: ratingKey,
                  child: TasteCardNoteStars(
                    rating: stars,
                    size: AppSizes.iconSm,
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

/// Facts as the note's head lists them: a small grey name and its value on
/// one line, two to a line where they fit.
class TasteCardNoteFacts extends StatelessWidget {
  const TasteCardNoteFacts({required this.facts, super.key});

  final List<(String label, String value)> facts;

  @override
  Widget build(BuildContext context) => _NoteFactGrid(
    cells: <_NoteFactCell>[
      for (final (label, value) in facts)
        _NoteFactCell(label: label, value: value),
    ],
  );
}

/// One fact across the line, its name in small grey over its value: how the
/// note writes 총평.
class TasteCardNoteMemo extends StatelessWidget {
  const TasteCardNoteMemo({
    required this.value,
    this.label,
    this.valueMaxLines,
    super.key,
  });

  /// The small grey name over the value; none draws the value alone.
  final String? label;
  final String value;

  /// The lines the value keeps before "…"; null keeps all.
  final int? valueMaxLines;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      if (label case final label?) Text(label, style: _NoteText.muted),
      Text(
        value,
        maxLines: valueMaxLines,
        overflow: valueMaxLines == null ? null : TextOverflow.ellipsis,
        style: _NoteText.value,
      ),
    ],
  );
}
