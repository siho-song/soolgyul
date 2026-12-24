import 'package:flutter/material.dart';

import '../../../core/contract/api.g.dart'
    show Drink, FriendNote, NoteReaction, NoteReactionKind;
import '../../../core/format/abv.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_glass.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_menu.dart' show anchorRectOf;
import '../../taste_card/presentation/widgets/taste_card_note_read.dart'
    show TasteCardNoteBottle, TasteCardNoteFacts, TasteCardNoteMemo;
import '../data/friends_words.dart';

/// What a friend's feed card says of a note: the bottle, the friend's 총평,
/// the pairing and the way it was drunk, the stars and the short place. The
/// rest of the note is the page's, drawn on the tasting note's own sheet.
class NoteView {
  const NoteView({
    required this.drink,
    this.line,
    this.rating,
    this.recordedAt,
    this.pairing,
    this.reactions,
    this.serving = const <String>[],
    this.placeShort,
  });

  factory NoteView.fromFriendNote(FriendNote note) => NoteView(
    drink: note.drink,
    line: _filled(note.note),
    rating: note.rating?.toDouble(),
    recordedAt: note.recordedAt,
    pairing: _filled(note.pairing),
    reactions: note.reactions,
    serving: <String>[for (final way in note.serving ?? const []) way.label],
    placeShort: _filled(note.placeShort),
  );

  final Drink drink;

  /// The friend's one-line note, their 총평.
  final String? line;

  /// Stars, 0.5 to 5.
  final double? rating;
  final DateTime? recordedAt;
  final String? pairing;

  /// The four reactions as they stand; null where the viewer cannot react.
  final List<NoteReaction>? reactions;

  /// How the friend drank it, in words.
  final List<String> serving;

  /// The country and the region one step under it (프랑스 부르고뉴).
  final String? placeShort;

  /// Kind · strength, whichever are known, as the tasting note's head writes
  /// them.
  String get metaLine => <String>[
    ?drink.styleLabel,
    if (drink.abv case final abv?) formatAbv(abv.toDouble()),
  ].join(' · ');

  /// The pairing and the way it was drunk, each under its name as the
  /// tasting note writes them; what is not known is left out.
  List<(String, String)> get doings => <(String, String)>[
    if (pairing case final pairing?) (FriendsWords.sectionPairing, pairing),
    if (serving.isNotEmpty) (FriendsWords.sectionServing, serving.join(' · ')),
  ];
}

String? _filled(String? text) => text == null || text.isEmpty ? null : text;

/// The basic info of a note on the feed card, as the tasting note's head
/// draws it: the bottle (photo at the top, name in two lines at most, kind ·
/// strength, the short place, the stars), the friend's 총평 in full, then
/// the pairing and the way it was drunk. A part with nothing in it is left
/// out. [keySuffix] tells the card's note from the others.
class NoteHead extends StatelessWidget {
  const NoteHead({required this.view, this.keySuffix = '', super.key});

  final NoteView view;
  final String keySuffix;

  /// The room between the bottle, 총평 and the doings.
  static const gap = AppSpacing.xl;

  @override
  Widget build(BuildContext context) {
    final drink = view.drink;
    final line = view.line;
    final doings = view.doings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TasteCardNoteBottle(
          photoUrl: drink.photoUrl,
          name: drink.name,
          line: view.metaLine,
          lineKey: ValueKey<String>('note-meta$keySuffix'),
          placeLine: view.placeShort,
          placeLineKey: ValueKey<String>('note-place$keySuffix'),
          rating: view.rating,
          ratingKey: ValueKey<String>('note-rating$keySuffix'),
          compact: true,
        ),
        if (line != null) ...<Widget>[
          const SizedBox(height: gap),
          TasteCardNoteMemo(
            key: ValueKey<String>('note-line$keySuffix'),
            value: line,
          ),
        ],
        if (doings.isNotEmpty) ...<Widget>[
          const SizedBox(height: gap),
          KeyedSubtree(
            key: ValueKey<String>('note-doings$keySuffix'),
            child: TasteCardNoteFacts(facts: doings),
          ),
        ],
      ],
    );
  }
}

/// The light reactions under a note: one small chip a kind, always all four,
/// its picture and, when anyone set it, its count; the member's own is marked.
/// Null [reactions] (the viewer cannot react) draws no chips; null [onReact]
/// shows them without taking a tap.
class NoteReactions extends StatelessWidget {
  const NoteReactions({
    required this.reactions,
    required this.onReact,
    this.keySuffix = '',
    this.hint,
    this.outlined = false,
    super.key,
  });

  /// The feed's own look: taller chips with a thin edge and no face, the
  /// member's own in soft brown, closer to what is above them.
  final bool outlined;

  final List<NoteReaction>? reactions;
  final ValueChanged<NoteReactionKind>? onReact;
  final String keySuffix;

  /// A small bubble over one reaction, saying who gave it (the example card).
  final ({NoteReactionKind kind, String text})? hint;

  /// The room the [hint] bubble takes over the row.
  static const hintRoom = 40.0;

  /// The room above the row.
  static const gap = AppSpacing.xl;

  static final _kindCount = NoteReactionKind.values
      .where((kind) => kind != NoteReactionKind.unknown)
      .length;

  @override
  Widget build(BuildContext context) {
    final key = ValueKey<String>('note-reactions$keySuffix');
    // Only the reactions somebody gave are shown; a viewer who can react
    // has a + after them while one of the four is not shown.
    final shown = <NoteReaction>[
      for (final reaction in reactions ?? const <NoteReaction>[])
        if (reaction.count > 0) reaction,
    ];
    // The + goes once all four are shown: nothing is left to add.
    final shownKinds = <NoteReactionKind>{
      for (final reaction in shown)
        if (reaction.kind != NoteReactionKind.unknown) reaction.kind,
    };
    final canReact =
        reactions != null && onReact != null && shownKinds.length < _kindCount;
    final chips = shown.isNotEmpty || canReact;
    if (!chips) return SizedBox(key: key);
    final hint = this.hint;
    return Padding(
      key: key,
      padding: EdgeInsets.only(
        top: (outlined ? AppSpacing.s14 : gap) + (hint == null ? 0 : hintRoom),
      ),
      child: Wrap(
        spacing: outlined ? AppSpacing.s6 : AppSpacing.sm,
        runSpacing: outlined ? AppSpacing.s6 : AppSpacing.sm,
        children: <Widget>[
          for (final reaction in shown)
            _withHint(
              reaction.kind == hint?.kind ? hint?.text : null,
              _ReactionChip(
                reaction: reaction,
                keySuffix: keySuffix,
                outlined: outlined,
                onPressed: onReact == null
                    ? null
                    : () => onReact!(reaction.kind),
              ),
            ),
          if (canReact)
            _AddReactionChip(
              keySuffix: keySuffix,
              outlined: outlined,
              onPicked: onReact!,
            ),
        ],
      ),
    );
  }
}

/// [chip] with a bubble over it, its tail at the chip's middle, its right
/// edge at the chip's right edge; the chip alone without [text].
Widget _withHint(String? text, Widget chip) {
  if (text == null) return chip;
  return Stack(
    clipBehavior: Clip.none,
    children: <Widget>[
      chip,
      Positioned(
        right: 0,
        top: 0,
        child: FractionalTranslation(
          translation: const Offset(0, -1),
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: _HintBubble(text),
          ),
        ),
      ),
    ],
  );
}

class _HintBubble extends StatelessWidget {
  const _HintBubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey<String>('note-reaction-hint'),
    crossAxisAlignment: CrossAxisAlignment.end,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.circular(AppRadii.chip),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            text,
            maxLines: 1,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textOnPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(right: 22),
        child: CustomPaint(
          size: const Size(12, 6),
          painter: _TailPainter(AppColors.textPrimary),
        ),
      ),
    ],
  );
}

class _TailPainter extends CustomPainter {
  const _TailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.color != color;
}

/// The day a note was recorded, small and grey under the reactions, at the
/// left; nothing where there is no day (a shared bottle).
class NoteRecordedDay extends StatelessWidget {
  const NoteRecordedDay({
    required this.recordedAt,
    this.keySuffix = '',
    this.label,
    super.key,
  });

  final DateTime? recordedAt;
  final String keySuffix;

  /// Words in place of the day (the example card's 어젯밤).
  final String? label;

  @override
  Widget build(BuildContext context) {
    final at = recordedAt;
    if (at == null && label == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          label ?? FriendsWords.recordedDay(at!, DateTime.now()),
          key: ValueKey<String>('note-recorded$keySuffix'),
          style: AppTextStyles.caption.copyWith(color: AppColors.textHint),
        ),
      ),
    );
  }
}

/// The small round + after the reactions: opens the four to pick from.
class _AddReactionChip extends StatelessWidget {
  const _AddReactionChip({
    required this.keySuffix,
    required this.outlined,
    required this.onPicked,
  });

  final String keySuffix;
  final bool outlined;
  final ValueChanged<NoteReactionKind> onPicked;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: FriendsWords.reactionAdd,
    excludeSemantics: true,
    child: Material(
      color: outlined ? Colors.transparent : AppColors.socialSand,
      shape: CircleBorder(side: outlined ? _edge : BorderSide.none),
      child: Builder(
        builder: (anchor) => InkWell(
          key: ValueKey<String>('note-reaction-add$keySuffix'),
          customBorder: const CircleBorder(),
          onTap: () async {
            final kind = await _showReactionPicker(
              anchor,
              anchorRectOf(anchor),
            );
            if (kind != null) onPicked(kind);
          },
          child: SizedBox.square(
            dimension: outlined
                ? _ReactionChip.outlinedHeight
                : _ReactionChip.height,
            child: Center(
              child: AppIcon(
                AppIconAsset.plus,
                size: outlined ? 15 : AppSizes.iconSm,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The thin edge of the feed's reactions.
const _edge = BorderSide(color: AppColors.socialReactionEdge);

const _pickerWidth = 220.0;
const _pickerRowHeight = 48.0;
const _pickerGap = 6.0;
const _pickerEdge = 8.0;

/// A small white card at [anchor] (left edges together) listing the four
/// reactions, each with its picture and name; the one tapped, or null.
Future<NoteReactionKind?> _showReactionPicker(
  BuildContext context,
  Rect anchor,
) {
  final screen = MediaQuery.sizeOf(context);
  final kinds = NoteReactionKind.known;
  final below =
      anchor.bottom + _pickerGap + kinds.length * _pickerRowHeight <
      screen.height - _pickerEdge;
  final left = anchor.left.clamp(
    _pickerEdge,
    screen.width - _pickerWidth - _pickerEdge,
  );
  return showGeneralDialog<NoteReactionKind>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '닫기',
    barrierColor: Colors.transparent,
    transitionDuration: AppMenu.duration,
    pageBuilder: (context, animation, _) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: below ? anchor.bottom + _pickerGap : null,
            bottom: below ? null : screen.height - anchor.top + _pickerGap,
            width: _pickerWidth,
            child: FadeTransition(
              opacity: curved,
              child: ScaleTransition(
                alignment: below ? Alignment.topLeft : Alignment.bottomLeft,
                scale: Tween<double>(
                  begin: AppMenu.scaleFrom,
                  end: 1,
                ).animate(curved),
                child: Material(
                  type: MaterialType.transparency,
                  child: AppGlass(
                    drawn: true,
                    radius: AppMenu.radius,
                    tint: AppColors.surfacePrimary,
                    shadow: const <BoxShadow>[
                      BoxShadow(
                        color: AppChoicePopup.shadow,
                        blurRadius: AppChoicePopup.shadowBlur,
                        offset: Offset(0, 8),
                      ),
                    ],
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (final kind in kinds) _PickerRow(kind: kind),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (context, animation, _, child) => child,
  );
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({required this.kind});

  final NoteReactionKind kind;

  @override
  Widget build(BuildContext context) {
    final picture = FriendsWords.reactionPicture(kind);
    return InkWell(
      key: ValueKey<String>('note-reaction-pick-${kind.wire}'),
      onTap: () => Navigator.of(context).pop(kind),
      child: SizedBox(
        height: _pickerRowHeight,
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Row(
            children: <Widget>[
              if (picture != null)
                Image.asset(
                  picture,
                  width: _ReactionChip.pictureSize,
                  height: _ReactionChip.pictureSize,
                  excludeFromSemantics: true,
                ),
              const SizedBox(width: AppSpacing.md),
              Text(
                FriendsWords.reactionLabel(kind),
                style: AppTextStyles.socialName,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  /// The picture of a reaction is drawn at this size.
  static const pictureSize = 20.0;

  /// The chip's height: the picture and the padding around it.
  static const height = pictureSize + 2 * AppSpacing.xs;
  static const outlinedHeight = 34.0;

  const _ReactionChip({
    required this.reaction,
    required this.keySuffix,
    required this.outlined,
    required this.onPressed,
  });

  final NoteReaction reaction;
  final String keySuffix;
  final bool outlined;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final wire = reaction.kind.wire;
    final label = FriendsWords.reactionLabel(reaction.kind);
    final mine = reaction.mine;
    final radius = BorderRadius.circular(AppRadii.chip);
    final (face, ink) = switch ((outlined, mine)) {
      (true, true) => (AppColors.socialBrownSoft, AppColors.actionPrimary),
      (true, false) => (Colors.transparent, AppColors.textSecondary),
      (false, true) => (AppColors.actionPrimary, AppColors.textOnPrimary),
      (false, false) => (AppColors.socialSand, AppColors.textSecondary),
    };
    return Semantics(
      button: true,
      selected: mine,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: face,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: !outlined
              ? BorderSide.none
              : mine
              ? const BorderSide(color: AppColors.actionPrimary, width: 1.5)
              : _edge,
        ),
        child: InkWell(
          key: ValueKey<String>('note-reaction-$wire$keySuffix'),
          borderRadius: radius,
          onTap: onPressed,
          child: Padding(
            padding: outlined
                ? const EdgeInsets.fromLTRB(
                    9,
                    (outlinedHeight - pictureSize) / 2,
                    AppSpacing.md,
                    (outlinedHeight - pictureSize) / 2,
                  )
                : const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (FriendsWords.reactionPicture(reaction.kind)
                    case final path?)
                  Image.asset(
                    path,
                    key: ValueKey<String>(
                      'note-reaction-picture-$wire$keySuffix',
                    ),
                    width: pictureSize,
                    height: pictureSize,
                    excludeFromSemantics: true,
                  ),
                if (reaction.count > 0) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '${reaction.count}',
                    key: ValueKey<String>(
                      'note-reaction-count-$wire$keySuffix',
                    ),
                    style: AppTextStyles.caption.copyWith(
                      fontSize: outlined ? 13 : null,
                      color: ink,
                      fontWeight: FontWeight.w700,
                    ),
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
