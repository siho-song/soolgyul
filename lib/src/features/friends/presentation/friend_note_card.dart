import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'note_view.dart';
import 'widgets/social_ui.dart';

/// The head of a note, the way the feed and the page both draw it: the
/// friend's photo and name (a touch opens their notes).
class NoteFriendLine extends StatelessWidget {
  const NoteFriendLine({
    required this.note,
    required this.tone,
    this.onOpenFriend,
    super.key,
  });

  final FriendNote note;
  final int? tone;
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
                    size: AppSizes.socialAvatarNote,
                    tone: tone,
                    photoUrl: note.friend.photoUrl,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.socialName,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A friend's note on the paper itself, with no box around it: the friend,
/// then the basic info as the tasting note's head draws it with 총평 in
/// full, and under it the reactions with 찜 at their right end and the day.
/// A tap on the note opens its drink, a tap on the friend their notes.
class FriendNoteCard extends StatelessWidget {
  const FriendNoteCard({
    required this.note,
    this.onOpen,
    this.onReact,
    this.onOpenFriend,
    this.tone,
    super.key,
  }) : own = false,
       dayLabel = null,
       hint = null;

  /// The member's own note in 내 피드: no friend line, the reactions only
  /// counted and nothing in 찜's place.
  const FriendNoteCard.own({required this.note, this.onOpen, super.key})
    : own = true,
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
       own = false,
       onReact = null,
       onOpenFriend = null;

  final FriendNote note;
  final VoidCallback? onOpen;
  final ValueChanged<NoteReactionKind>? onReact;

  /// The member's own note: no friend line, no 찜.
  final bool own;

  /// Opens the friend's notes; null where they are the ones shown.
  final VoidCallback? onOpenFriend;

  /// The friend's place in the feed's row, the tone the avatar wears there.
  final int? tone;

  /// The example's words for the day; null shows the recorded day.
  final String? dayLabel;

  /// The example's bubble over one reaction.
  final ({NoteReactionKind kind, String text})? hint;

  @override
  Widget build(BuildContext context) => Semantics(
    key: ValueKey<String>('note-${note.id}'),
    button: onOpen != null,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (!own) ...<Widget>[
              KeyedSubtree(
                key: ValueKey<String>('note-friend-${note.id}'),
                child: NoteFriendLine(
                  note: note,
                  tone: tone,
                  onOpenFriend: onOpenFriend,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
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
