import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_menu.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_top_bar.dart';
import '../../catalog/data/catalog_drink.dart';
import 'widgets/social_ui.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'friend_notes_screen.dart';

/// 내 친구 관리: the requests others made, each to accept or decline, then the
/// friends (the newest friendship first), with a way to let one go.
class FriendsManageScreen extends StatefulWidget {
  const FriendsManageScreen({
    required this.gateway,
    required this.onAddFriend,
    this.onOpenDrink,
    this.revision = 0,
    super.key,
  });

  final FriendsGateway gateway;
  final VoidCallback onAddFriend;

  /// Opens the drink of a note on a friend's page.
  final ValueChanged<CatalogDrink>? onOpenDrink;

  /// Goes up when the member's friends changed elsewhere: read again.
  final int revision;

  @override
  State<FriendsManageScreen> createState() => _FriendsManageScreenState();
}

class _FriendsManageScreenState extends State<FriendsManageScreen> {
  List<Friend>? _friends;

  /// The requests others made; none shown when they could not be read.
  List<FriendRequest> _requests = const <FriendRequest>[];

  /// The requests being answered, held so a press is not taken twice.
  final _answering = <String>{};

  Object? _failure;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(FriendsManageScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final friends = await widget.gateway.friends();
      final requests = await _readRequests();
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _requests = requests;
        _failure = null;
      });
    } catch (error) {
      if (mounted && _friends == null) setState(() => _failure = error);
    }
  }

  Future<List<FriendRequest>> _readRequests() async {
    try {
      return await widget.gateway.requests();
    } on FriendsGatewayException {
      return _requests;
    }
  }

  /// Accepts or declines the request [request] made, then reads again.
  Future<void> _answer(FriendRequest request, {required bool accept}) async {
    if (!_answering.add(request.id)) return;
    setState(() {});
    try {
      if (accept) {
        final answer = await widget.gateway.acceptRequest(request.id);
        if (mounted) {
          showAppSnackBar(
            context,
            answer.status == FriendAcceptStatus.notFound
                ? FriendsWords.requestGone
                : FriendsWords.made(request.name),
            success: answer.status != FriendAcceptStatus.notFound,
          );
        }
      } else {
        await widget.gateway.declineRequest(request.id);
      }
      await _load();
    } on FriendsGatewayException catch (error) {
      if (mounted) {
        showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
      }
    } finally {
      _answering.remove(request.id);
      if (mounted) setState(() {});
    }
  }

  Widget _requestsCard() => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xl),
    child: Column(
      key: const ValueKey<String>('friend-requests'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _ListLabel(FriendsWords.requestsTitle(_requests.length)),
        AppCard(
          children: <Widget>[
            for (final (index, request) in _requests.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppCard.inset,
                  vertical: AppSpacing.sm,
                ),
                child: KeyedSubtree(
                  key: ValueKey<String>('request-${request.id}'),
                  child: SocialPersonRow(
                    name: request.name ?? FriendsWords.noName,
                    photoUrl: request.photoUrl,
                    avatarSize: AppSizes.socialAvatarList,
                    tone: index,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        AppButton(
                          key: ValueKey<String>('request-accept-${request.id}'),
                          label: FriendsWords.accept,
                          size: AppButtonSize.compact,
                          widthMode: AppButtonWidthMode.intrinsic,
                          isDisabled: _answering.contains(request.id),
                          onPressed: () =>
                              unawaited(_answer(request, accept: true)),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        AppButton(
                          key: ValueKey<String>(
                            'request-decline-${request.id}',
                          ),
                          label: FriendsWords.decline,
                          variant: AppButtonVariant.neutral,
                          size: AppButtonSize.compact,
                          widthMode: AppButtonWidthMode.intrinsic,
                          isDisabled: _answering.contains(request.id),
                          onPressed: () =>
                              unawaited(_answer(request, accept: false)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  void _retry() {
    setState(() => _failure = null);
    unawaited(_load());
  }

  /// What can be done about [friend], in a menu under [anchor]: let go.
  Future<void> _openFriend(Friend friend, BuildContext anchor) async {
    final name = friend.name ?? FriendsWords.noName;
    final remove = await showSocialPersonMenu<bool>(
      anchor,
      anchor: anchorRectOf(anchor),
      rows: const <({bool value, String label, bool danger})>[
        (value: true, label: FriendsWords.remove, danger: false),
      ],
    );
    if (remove == null || !mounted) return;
    final agreed = await askSocialConfirm(
      context,
      title: FriendsWords.removeAsk(name),
      actionLabel: FriendsWords.remove,
      danger: true,
    );
    if (!agreed || !mounted) return;
    try {
      await widget.gateway.remove(friend.id);
      if (mounted) unawaited(_load());
    } on FriendsGatewayException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
    }
  }

  Widget _list(List<Friend> friends) {
    if (friends.isEmpty) {
      return SocialCard(
        color: AppColors.socialSand,
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              FriendsWords.manageEmpty,
              textAlign: TextAlign.center,
              style: AppTextStyles.cardTitle,
            ),
            const SizedBox(height: AppSpacing.lg),
            SocialButton(
              key: const ValueKey<String>('manage-add-friend'),
              label: FriendsWords.addFriend,
              onPressed: widget.onAddFriend,
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _ListLabel(FriendsWords.listTitle(friends.length)),
        AppCard(
          children: <Widget>[
            for (final (index, friend) in friends.indexed)
              _FriendRow(
                friend: friend,
                tone: index,
                onOpen: () => unawaited(
                  openFriendNotes(
                    context,
                    gateway: widget.gateway,
                    onOpenDrink: widget.onOpenDrink,
                    friend: friend,
                    tone: index,
                  ),
                ),
                onMore: (anchor) => unawaited(_openFriend(friend, anchor)),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final friends = _friends;
    return AppPaperScaffold(
      appBar: AppTopBar.back(
        title: FriendsWords.manageTitle,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: SafeArea(
        top: false,
        child: switch ((friends, _failure)) {
          (null, final failure?) => AppErrorView(
            title: FriendsWords.listFailed,
            error: failure,
            onRetry: _retry,
          ),
          (null, null) => const AppLoadingView(),
          (final friends?, _) => ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.socialX,
              AppSpacing.xs,
              AppSpacing.socialX,
              AppSpacing.massive,
            ),
            children: <Widget>[
              if (_requests.isNotEmpty) _requestsCard(),
              _list(friends),
            ],
          ),
        },
      ),
    );
  }
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({
    required this.friend,
    required this.tone,
    required this.onOpen,
    required this.onMore,
  });

  final Friend friend;

  /// The friend's place in the list, which picks their tone.
  final int tone;
  final VoidCallback onOpen;
  final ValueChanged<BuildContext> onMore;

  @override
  Widget build(BuildContext context) {
    final name = friend.name ?? FriendsWords.noName;
    return InkWell(
      key: ValueKey<String>('friend-${friend.id}'),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppCard.inset,
          AppSpacing.xs,
          AppSpacing.xxs,
          AppSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            SocialAvatar(
              name,
              size: AppSizes.socialAvatarList,
              tone: tone,
              photoUrl: friend.photoUrl,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name, style: AppTextStyles.feedFriendName),
                ],
              ),
            ),
            SocialMoreButton(
              key: ValueKey<String>('friend-more-${friend.id}'),
              tooltip: FriendsWords.noteMenu,
              onPressed: onMore,
            ),
          ],
        ),
      ),
    );
  }
}

/// What a card holds and how many, small over it.
class _ListLabel extends StatelessWidget {
  const _ListLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: AppSpacing.xs, bottom: AppSpacing.s10),
    child: Text(text, style: AppTextStyles.listCount),
  );
}
