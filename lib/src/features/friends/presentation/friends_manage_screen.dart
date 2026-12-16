import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_switch.dart';
import '../../../widgets/app_top_bar.dart';
import 'widgets/social_ui.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';

/// 내 친구 관리: whether new records are shown to friends, and the friends
/// with a way to let one go.
class FriendsManageScreen extends StatefulWidget {
  const FriendsManageScreen({
    required this.gateway,
    required this.onInvite,
    this.revision = 0,
    super.key,
  });

  final FriendsGateway gateway;
  final VoidCallback onInvite;

  /// Goes up when the member's friends changed elsewhere: read again.
  final int revision;

  @override
  State<FriendsManageScreen> createState() => _FriendsManageScreenState();
}

class _FriendsManageScreenState extends State<FriendsManageScreen> {
  List<Friend>? _friends;

  /// Null until the member was asked: shown as off.
  bool? _shareNew;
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
      final sharing = await widget.gateway.sharing();
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _shareNew = sharing.shareNew;
        _failure = null;
      });
    } catch (error) {
      if (mounted && _friends == null) setState(() => _failure = error);
    }
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_load());
  }

  Future<void> _setShareNew(bool value) async {
    final before = _shareNew;
    setState(() => _shareNew = value);
    try {
      await widget.gateway.setSharing(shareNew: value);
    } on FriendsGatewayException catch (error) {
      if (!mounted) return;
      setState(() => _shareNew = before);
      showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
    }
  }

  /// What can be done about [friend]: let go.
  Future<void> _openFriend(Friend friend) async {
    final name = friend.name ?? FriendsWords.noName;
    final remove = await showSocialPersonSheet<bool>(
      context,
      name: name,
      rows: const <({bool value, String label, bool danger})>[
        (value: true, label: FriendsWords.remove, danger: false),
      ],
    );
    if (remove == null || !mounted) return;
    final agreed = await askSocialConfirm(
      context,
      title: FriendsWords.removeAsk(name),
      body: FriendsWords.removeBody,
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
              key: const ValueKey<String>('manage-invite'),
              label: FriendsWords.manageInvite,
              onPressed: widget.onInvite,
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SocialSectionLabel(FriendsWords.listTitle(friends.length)),
        SocialCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            children: <Widget>[
              for (final (index, friend) in friends.indexed) ...<Widget>[
                if (index > 0)
                  const Divider(
                    height: 1,
                    indent: AppSpacing.lg,
                    endIndent: AppSpacing.lg,
                    color: AppColors.socialCardEdge,
                  ),
                _FriendRow(
                  friend: friend,
                  tone: index,
                  onPressed: () => unawaited(_openFriend(friend)),
                ),
              ],
            ],
          ),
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
              SocialCard(
                child: Row(
                  children: <Widget>[
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            FriendsWords.shareNew,
                            style: AppTextStyles.socialName,
                          ),
                          SizedBox(height: AppSpacing.xxs),
                          Text(
                            FriendsWords.shareNewHint,
                            style: AppTextStyles.caption,
                          ),
                        ],
                      ),
                    ),
                    AppSwitch(
                      key: const ValueKey<String>('manage-share-new'),
                      value: _shareNew ?? false,
                      semanticLabel: FriendsWords.shareNew,
                      onChanged: (value) => unawaited(_setShareNew(value)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.socialSection),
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
    required this.onPressed,
  });

  final Friend friend;

  /// The friend's place in the list, which picks their tone.
  final int tone;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final name = friend.name ?? FriendsWords.noName;
    return InkWell(
      key: ValueKey<String>('friend-${friend.id}'),
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.lg,
          top: AppSpacing.md,
          bottom: AppSpacing.md,
        ),
        child: Row(
          children: <Widget>[
            SocialAvatar(name, tone: tone, photoUrl: friend.photoUrl),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name, style: AppTextStyles.socialName),
                  Text(FriendsWords.together, style: AppTextStyles.caption),
                ],
              ),
            ),
            SocialMoreButton(
              key: ValueKey<String>('friend-more-${friend.id}'),
              tooltip: FriendsWords.noteMenu,
              onPressed: onPressed,
            ),
          ],
        ),
      ),
    );
  }
}
