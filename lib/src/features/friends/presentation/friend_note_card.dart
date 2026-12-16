import 'package:flutter/material.dart';

import '../../../core/contract/api.g.dart' show Drink;
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import 'widgets/social_ui.dart';
import '../../taste_fit/presentation/widgets/taste_fit_badge.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'friend_drink_photo.dart';

/// A friend's note on the paper itself, with no card around it: who and
/// when, the bottle with the one line and whether they would drink it
/// again, how it fits the member, and the one-tap 나도 궁금해요. A tap on
/// the note opens its page.
class FriendNoteCard extends StatelessWidget {
  const FriendNoteCard({
    required this.note,
    required this.onCurious,
    required this.onOpen,
    super.key,
  });

  final FriendNote note;
  final VoidCallback onOpen;
  final VoidCallback onCurious;

  @override
  Widget build(BuildContext context) {
    final name = note.friend.name ?? FriendsWords.noName;
    return Semantics(
      key: ValueKey<String>('note-${note.id}'),
      button: true,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  key: ValueKey<String>('note-friend-${note.id}'),
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.socialName,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s6),
                    Text(
                      FriendsWords.noteDay(note.recordedAt.toLocal()),
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              FriendNoteBody(
                drink: note.drink,
                line: note.note,
                revisit: FriendsWords.revisit(note.revisit),
                badge: note.badge,
                reaction: _CuriousChip(
                  key: ValueKey<String>('note-curious-${note.id}'),
                  curious: note.curious,
                  onPressed: onCurious,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a note says, without the card around it: the bottle, the line, the
/// wish to drink it again, the fit and a [reaction] under them.
class FriendNoteBody extends StatelessWidget {
  const FriendNoteBody({
    required this.drink,
    required this.line,
    required this.revisit,
    required this.badge,
    this.reaction,
    super.key,
  });

  final Drink drink;
  final String? line;
  final String? revisit;
  final TasteFitBadge badge;
  final Widget? reaction;

  static const _bottle = 72.0;

  @override
  Widget build(BuildContext context) {
    final fit = FriendsWords.badge(badge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            FriendDrinkPhoto(drink: drink, size: _bottle),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    drink.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.itemTitle,
                  ),
                  if (line case final line? when line.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    Text(line, style: AppTextStyles.body),
                  ],
                  if (revisit case final revisit?) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    Text(revisit, style: AppTextStyles.caption),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: <Widget>[
            if (fit != null) ...<Widget>[
              FriendFitTag(badge: badge, label: fit),
              const SizedBox(width: AppSpacing.sm),
            ],
            ?reaction,
          ],
        ),
      ],
    );
  }
}

/// How a bottle fits the member: the badge's face and its word on sand.
class FriendFitTag extends StatelessWidget {
  const FriendFitTag({required this.badge, required this.label, super.key});

  final TasteFitBadge badge;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '나에게 $label',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.socialSand,
        borderRadius: BorderRadius.circular(AppRadii.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TasteFitBadgeIcon(badge, size: AppSizes.iconSm),
          const SizedBox(width: AppSpacing.xs),
          Text(label, style: AppTextStyles.socialChip),
        ],
      ),
    ),
  );
}

class _CuriousChip extends StatelessWidget {
  const _CuriousChip({
    required this.curious,
    required this.onPressed,
    super.key,
  });

  final FriendNoteCurious curious;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SocialChoiceChip(
    label: FriendsWords.curious(curious.count),
    selected: curious.mine,
    dense: true,
    onPressed: onPressed,
  );
}
