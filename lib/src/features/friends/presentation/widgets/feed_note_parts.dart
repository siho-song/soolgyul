import 'package:flutter/material.dart';

import '../../../../core/contract/api.g.dart'
    show Drink, FriendNote, NoteServing;
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_star_rating.dart';
import '../../../../widgets/drink_photo_placeholder.dart';
import '../../../../widgets/serving_picture.dart';
import '../../../../widgets/word_wrapped_text.dart';
import '../../../recording/presentation/widgets/drink_result_photo.dart';
import '../note_view.dart';

/// 총평 at three lines, its words kept whole and its own line breaks kept; a
/// tap shows all of it, another folds it again.
class FeedNoteLine extends StatefulWidget {
  const FeedNoteLine(this.text, {super.key});

  final String text;

  static const foldedLines = 3;

  @override
  State<FeedNoteLine> createState() => _FeedNoteLineState();
}

class _FeedNoteLineState extends State<FeedNoteLine> {
  bool _open = false;

  static const _style = AppTextStyles.feedNoteLine;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const folded = FeedNoteLine.foldedLines;
      final style = DefaultTextStyle.of(context).style.merge(_style);
      final lines = <String>[
        for (final paragraph in widget.text.split('\n'))
          ...wordWrapLines(
            paragraph,
            style,
            constraints.maxWidth,
            direction: Directionality.of(context),
            scaler: MediaQuery.textScalerOf(context),
          ),
      ];
      final long = lines.length > folded;
      final cut = long && !_open;
      return Semantics(
        label: widget.text,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: long ? () => setState(() => _open = !_open) : null,
          child: Text(
            // What is left over runs on in the last line, to end in "…".
            cut
                ? <String>[
                    ...lines.take(folded - 1),
                    lines.skip(folded - 1).join(' '),
                  ].join('\n')
                : lines.join('\n'),
            maxLines: cut ? folded : null,
            overflow: cut ? TextOverflow.ellipsis : null,
            style: _style,
          ),
        ),
      );
    },
  );
}

/// How the friend drank it and with what, each a small picture and its word.
class FeedNoteTags extends StatelessWidget {
  const FeedNoteTags({required this.serving, required this.pairing, super.key});

  final List<NoteServing> serving;

  /// Empty when there was none.
  final String pairing;

  static const _pictureSize = 18.0;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.s14,
    runSpacing: AppSpacing.xs,
    children: <Widget>[
      for (final way in serving)
        _tag(way.label, switch (servingPicture(way.key)) {
          final picture? => Image.asset(
            picture,
            width: _pictureSize,
            height: _pictureSize,
            excludeFromSemantics: true,
          ),
          null => null,
        }),
      if (pairing.isNotEmpty)
        _tag(
          pairing,
          const AppIcon(
            AppIconAsset.pairing,
            size: _pictureSize,
            color: AppColors.actionPrimary,
          ),
        ),
    ],
  );

  Widget _tag(String word, Widget? picture) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      if (picture != null) ...<Widget>[
        Padding(padding: const EdgeInsets.only(top: 1), child: picture),
        const SizedBox(width: AppSpacing.s6),
      ],
      Flexible(child: Text(word, style: AppTextStyles.feedTag)),
    ],
  );
}

/// The bottle of a note on its strip: the photo, the name in two lines at
/// most, what it is, and the friend's stars. A tap opens the drink.
class FeedNoteBottle extends StatelessWidget {
  const FeedNoteBottle({required this.note, required this.onOpen, super.key});

  final FriendNote note;
  final VoidCallback? onOpen;

  static final _radius = BorderRadius.circular(AppRadii.compactCard);
  static const _factStyle = AppTextStyles.feedBottleFact;

  @override
  Widget build(BuildContext context) {
    final view = NoteView.fromFriendNote(note);
    return Semantics(
      button: onOpen != null,
      child: Material(
        color: AppColors.socialBottleStrip,
        borderRadius: _radius,
        child: InkWell(
          key: ValueKey<String>('note-drink-${note.id}'),
          borderRadius: _radius,
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.s14,
              AppSpacing.sm,
            ),
            child: Row(
              children: <Widget>[
                _BottlePhoto(
                  view.drink,
                  key: ValueKey<String>('note-photo-${note.id}'),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      WordWrappedText(
                        view.drink.name,
                        maxLines: 2,
                        style: AppTextStyles.feedBottleName,
                      ),
                      if (view.metaLine.isNotEmpty)
                        Text(
                          view.metaLine,
                          key: ValueKey<String>('note-meta-${note.id}'),
                          style: _factStyle,
                        ),
                      if (view.placeShort case final place?)
                        Text(
                          place,
                          key: ValueKey<String>('note-place-${note.id}'),
                          style: _factStyle,
                        ),
                    ],
                  ),
                ),
                if (view.rating case final rating?) ...<Widget>[
                  const SizedBox(width: AppSpacing.md),
                  _Stars(
                    rating,
                    key: ValueKey<String>('note-rating-${note.id}'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars(this.rating, {super.key});

  final double rating;

  @override
  Widget build(BuildContext context) {
    final label = AppStarRating.ratingLabel(rating);
    return Semantics(
      label: '별점 $label',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const AppStarRating.single(),
          const SizedBox(width: AppSpacing.xs),
          Text(label, style: AppTextStyles.feedBottleStars),
        ],
      ),
    );
  }
}

/// The bottle's photo on white; without one the drawing of its 주종 on that
/// 주종's colour.
class _BottlePhoto extends StatelessWidget {
  const _BottlePhoto(this.drink, {super.key});

  final Drink drink;

  static const _width = 52.0;
  static const _height = 65.0;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadii.md),
    child: SizedBox(
      width: _width,
      height: _height,
      child: switch (drink.photoUrl) {
        final url? => ColoredBox(
          color: AppColors.surfaceCard,
          child: Image(
            image: DrinkResultPhoto.imageFor(
              url,
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
              size: _height,
            ),
            fit: BoxFit.contain,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => _drawing(),
          ),
        ),
        null => _drawing(),
      },
    ),
  );

  Widget _drawing() {
    final (name, color) = switch (drink.categoryKey) {
      'wine' => ('wine', AppColors.lineupWine),
      'whisky' => ('whisky', AppColors.lineupWhisky),
      'sake' => ('sake', AppColors.lineupSake),
      'korean_traditional' => ('traditional', AppColors.lineupTraditional),
      _ => (null, AppColors.surfaceCard),
    };
    return ColoredBox(
      color: color,
      child: name == null
          ? const DrinkPhotoPlaceholder()
          : Center(
              child: Image.asset(
                'assets/icons/drinks/$name.webp',
                width: 34,
                height: 34,
                excludeFromSemantics: true,
              ),
            ),
    );
  }
}
