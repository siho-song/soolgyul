import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../core/format/abv.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_top_bar.dart';
import '../../catalog/data/catalog_place_names.dart';
import 'widgets/social_ui.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'friend_drink_photo.dart';
import 'friend_note_card.dart';

/// One friend's note read at leisure: the bottle, what the friend wrote and
/// whether they would drink it again, and how it fits the member. Nothing
/// else of the friend's record is here. It reads the feed's own list, so
/// 나도 궁금해요 stays the same here and on the card.
class FriendNoteDetailScreen extends StatelessWidget {
  const FriendNoteDetailScreen({
    required this.notes,
    required this.opened,
    required this.tone,
    required this.onCurious,
    super.key,
  });

  /// The feed's notes as they are now.
  final ValueListenable<List<FriendNote>?> notes;

  /// The note as it was opened, shown if the feed lost it meanwhile.
  final FriendNote opened;

  /// The friend's place in the feed's row, the tone the avatar wears there.
  final int? tone;

  final ValueChanged<FriendNote> onCurious;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<List<FriendNote>?>(
        valueListenable: notes,
        builder: (context, list, _) {
          final note =
              list?.where((each) => each.id == opened.id).firstOrNull ?? opened;
          return AppPaperScaffold(
            appBar: AppTopBar.back(
              onPressed: () => Navigator.of(context).pop(),
            ),
            body: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.socialX,
                  AppSpacing.xs,
                  AppSpacing.socialX,
                  AppSpacing.massive,
                ),
                children: <Widget>[
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppFriendsLayout.noteReadable,
                      ),
                      child: _Body(
                        note: note,
                        tone: tone,
                        onCurious: () => onCurious(note),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

class _Body extends StatelessWidget {
  const _Body({
    required this.note,
    required this.tone,
    required this.onCurious,
  });

  final FriendNote note;
  final int? tone;
  final VoidCallback onCurious;

  /// Style, strength and place, whichever are known.
  String _catalogLine() => <String>[
    ?note.drink.styleLabel,
    if (note.drink.abv case final abv?) formatAbv(abv.toDouble()),
    ?CatalogPlaceNames.place(
      countryCode: note.drink.countryCode,
      regionPath: note.drink.region,
    ),
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final name = note.friend.name ?? FriendsWords.noName;
    final line = note.note;
    final revisit = FriendsWords.revisit(note.revisit);
    final fit = FriendsWords.badge(note.badge);
    final facts = _catalogLine();
    return Column(
      key: ValueKey<String>('note-detail-${note.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: FriendDrinkPhoto(
            drink: note.drink,
            size: AppFriendsLayout.notePhoto,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        Text(note.drink.name, style: AppTextStyles.screenTitle),
        if (facts.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(facts, style: AppTextStyles.bodyMuted),
        ],
        const SizedBox(height: AppSpacing.xxl),
        Row(
          children: <Widget>[
            SocialAvatar(
              name,
              size: AppSizes.socialAvatarSm,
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
            const SizedBox(width: AppSpacing.s6),
            Text(
              FriendsWords.noteDay(note.recordedAt.toLocal()),
              style: AppTextStyles.caption,
            ),
          ],
        ),
        if (line != null && line.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Text(
            '“$line”',
            key: const ValueKey<String>('note-detail-line'),
            style: AppTextStyles.socialTitle,
          ),
        ],
        if (revisit != null) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          Text(revisit, style: AppTextStyles.bodyMuted),
        ],
        if (fit != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xxxl),
          Row(
            children: <Widget>[
              const Text(
                FriendsWords.noteFitLead,
                style: AppTextStyles.bodyMuted,
              ),
              const SizedBox(width: AppSpacing.sm),
              FriendFitTag(badge: note.badge, label: fit),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.xxl),
        Align(
          alignment: Alignment.centerLeft,
          child: SocialChoiceChip(
            key: const ValueKey<String>('note-detail-curious'),
            label: FriendsWords.curious(note.curious.count),
            selected: note.curious.mine,
            onPressed: onCurious,
          ),
        ),
      ],
    );
  }
}
