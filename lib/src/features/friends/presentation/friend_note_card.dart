import 'package:flutter/material.dart';

import '../../../core/contract/api.g.dart' show NoteServing;
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'note_view.dart';
import 'widgets/feed_note_parts.dart';
import 'widgets/social_ui.dart';

/// The head of a note, the way the feed and the page both draw it: the
/// friend's photo and name (a touch opens their notes), a step smaller with
/// the [day] at the right end where one is given.
class NoteFriendLine extends StatelessWidget {
  const NoteFriendLine({
    required this.note,
    required this.tone,
    this.onOpenFriend,
    this.day,
    super.key,
  });

  final FriendNote note;
  final int? tone;
  final String? day;
  final VoidCallback? onOpenFriend;

  @override
  Widget build(BuildContext context) {
    final name = note.friend.name ?? FriendsWords.noName;
    return Row(
      children: <Widget>[
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              key: ValueKey<String>('note-friend-open-${note.id}'),
              onTap: onOpenFriend,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SocialAvatar(
                    name,
                    size: day == null ? AppSizes.socialAvatarNote : 36,
                    tone: tone,
                    photoUrl: note.friend.photoUrl,
                  ),
                  SizedBox(width: day == null ? AppSpacing.sm : AppSpacing.s10),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: day == null
                          ? AppTextStyles.socialName
                          : AppTextStyles.feedFriendName,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (day case final day?) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          Text(
            day,
            key: ValueKey<String>('note-recorded-${note.id}'),
            style: AppTextStyles.feedDay,
          ),
        ],
      ],
    );
  }
}

/// A friend's note on a white card: the friend and the day, 총평 at three
/// lines, how it was drunk and with what, the bottle and the reactions. A tap
/// on the bottle opens its drink, on 총평 the whole of it, on the friend their
/// notes. The member's own note opens as one. The example is drawn on the
/// paper itself, with no box around it.
class FriendNoteCard extends StatelessWidget {
  const FriendNoteCard({
    required this.note,
    this.onOpen,
    this.onReact,
    this.onOpenFriend,
    this.tone,
    super.key,
  }) : own = false,
       action = null,
       onPaper = false,
       dayLabel = null,
       hint = null;

  /// The member's own note in 내 피드: the day and [action] in the friend
  /// line's place, the reactions only counted. The whole card opens it.
  const FriendNoteCard.own({
    required this.note,
    this.onOpen,
    this.action,
    super.key,
  }) : own = true,
       onPaper = false,
       onReact = null,
       onOpenFriend = null,
       tone = null,
       dayLabel = null,
       hint = null;

  /// A card to look at only: the same drawing, but no touch opens anything
  /// and there is no 찜 and no reaction. [dayLabel] stands for the day and
  /// [hint] is a bubble over one reaction.
  const FriendNoteCard.example({
    required this.note,
    this.tone,
    this.dayLabel,
    this.hint,
    super.key,
  }) : onOpen = null,
       action = null,
       own = false,
       onPaper = true,
       onReact = null,
       onOpenFriend = null;

  final FriendNote note;
  final VoidCallback? onOpen;
  final ValueChanged<NoteReactionKind>? onReact;

  /// The member's own note: no friend line, no 찜.
  final bool own;

  /// At the right of the own note's day.
  final Widget? action;

  /// Drawn on the paper itself instead of a white card.
  final bool onPaper;

  /// Opens the friend's notes; null where they are the ones shown.
  final VoidCallback? onOpenFriend;

  /// The friend's place in the feed's row, the tone the avatar wears there.
  final int? tone;

  /// The example's words for the day; null shows the recorded day.
  final String? dayLabel;

  /// The example's bubble over one reaction.
  final ({NoteReactionKind kind, String text})? hint;

  @override
  Widget build(BuildContext context) => onPaper ? _onPaper() : _onCard();

  Widget _onCard() {
    final line = note.note?.trim() ?? '';
    final serving = note.serving ?? const <NoteServing>[];
    final pairing = note.pairing?.trim() ?? '';
    final day = FriendsWords.recordedDay(note.recordedAt, DateTime.now());
    final card = DecoratedBox(
      key: ValueKey<String>('note-${note.id}'),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(AppRadii.largeCard),
        boxShadow: AppShadows.card,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, AppSpacing.lg, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (own)
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      day,
                      key: ValueKey<String>('note-recorded-${note.id}'),
                      style: AppTextStyles.drinkListFacts,
                    ),
                  ),
                  ?action,
                ],
              )
            else
              KeyedSubtree(
                key: ValueKey<String>('note-friend-${note.id}'),
                child: NoteFriendLine(
                  note: note,
                  tone: tone,
                  onOpenFriend: onOpenFriend,
                  day: day,
                ),
              ),
            if (line.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              FeedNoteLine(line, key: ValueKey<String>('note-line-${note.id}')),
            ],
            if (serving.isNotEmpty || pairing.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              FeedNoteTags(
                key: ValueKey<String>('note-doings-${note.id}'),
                serving: serving,
                pairing: pairing,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FeedNoteBottle(note: note, onOpen: onOpen),
            NoteReactions(
              reactions: note.reactions,
              onReact: onReact,
              keySuffix: '-${note.id}',
              outlined: true,
            ),
          ],
        ),
      ),
    );
    if (!own || onOpen == null) return card;
    return Semantics(
      button: true,
      child: GestureDetector(onTap: onOpen, child: card),
    );
  }

  Widget _onPaper() => Semantics(
    key: ValueKey<String>('note-${note.id}'),
    button: onOpen != null,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            KeyedSubtree(
              key: ValueKey<String>('note-friend-${note.id}'),
              child: NoteFriendLine(
                note: note,
                tone: tone,
                onOpenFriend: onOpenFriend,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            NoteHead(
              view: NoteView.fromFriendNote(note),
              keySuffix: '-${note.id}',
            ),
            NoteReactions(
              reactions: note.reactions,
              onReact: onReact,
              keySuffix: '-${note.id}',
              hint: hint,
            ),
            NoteRecordedDay(
              recordedAt: note.recordedAt,
              keySuffix: '-${note.id}',
              label: dayLabel,
            ),
          ],
        ),
      ),
    ),
  );
}
