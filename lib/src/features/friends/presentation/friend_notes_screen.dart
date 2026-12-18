import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_top_bar.dart';
import '../../catalog/data/catalog_drink.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'friends_tab.dart';

/// Opens [friend]'s notes over the page [context] is on.
Future<void> openFriendNotes(
  BuildContext context, {
  required FriendsGateway gateway,
  required Friend friend,
  ValueChanged<CatalogDrink>? onOpenDrink,
  int? tone,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => FriendNotesScreen(
      gateway: gateway,
      onOpenDrink: onOpenDrink,
      friend: friend,
      tone: tone,
    ),
  ),
);

/// One friend's shown notes under their name in the top bar, the notes as the
/// feed draws them, a page at a time.
class FriendNotesScreen extends StatelessWidget {
  const FriendNotesScreen({
    required this.gateway,
    required this.friend,
    this.onOpenDrink,
    this.tone,
    super.key,
  });

  final FriendsGateway gateway;
  final ValueChanged<CatalogDrink>? onOpenDrink;
  final Friend friend;
  final int? tone;

  @override
  Widget build(BuildContext context) {
    final name = friend.name ?? FriendsWords.noName;
    return AppPaperScaffold(
      appBar: AppTopBar.back(
        title: FriendsWords.friendNotesTitle(name),
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          key: const ValueKey<String>('friend-notes'),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.socialX,
            AppSpacing.xs,
            AppSpacing.socialX,
            AppSpacing.massive,
          ),
          children: <Widget>[
            FriendsTab(
              gateway: gateway,
              onOpenDrink: onOpenDrink,
              friendId: friend.id,
            ),
          ],
        ),
      ),
    );
  }
}
