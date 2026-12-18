import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_top_bar.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'widgets/social_ui.dart';

/// 알림: what happened among friends, the newest first, a page at a time.
/// Opening it marks every notice read (the rows keep their unread mark until
/// the page is left). A friend request is answered in its row; a new friend
/// opens their notes; a saved drink opens the record it was saved from.
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({
    required this.gateway,
    required this.onOpenFriend,
    this.onFriendsChanged,
    this.now,
    super.key,
  });

  final FriendsGateway gateway;

  /// Opens the notes of [Friend], over this page.
  final ValueChanged<Friend> onOpenFriend;

  /// Told when a request was accepted, so the friends' lists read again.
  final VoidCallback? onFriendsChanged;

  /// The time the relative times count from; the clock's by default.
  final DateTime Function()? now;

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  List<FriendNotice>? _notices;
  bool _hasMore = false;
  bool _loadingMore = false;
  Object? _failure;

  /// The requests answered here, by the notice's id: their buttons are gone.
  final _answered = <String>{};
  final _answering = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final page = await widget.gateway.notices();
      if (!mounted) return;
      setState(() {
        _notices = page.notices;
        _hasMore = page.hasMore;
        _failure = null;
      });
      await _markRead();
    } catch (error) {
      if (mounted && _notices == null) setState(() => _failure = error);
    }
  }

  Future<void> _markRead() async {
    try {
      await widget.gateway.readNotices();
    } on FriendsGatewayException {
      // The notices stay unread; the next opening marks them.
    }
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_load());
  }

  Future<void> _loadMore() async {
    final notices = _notices;
    if (_loadingMore || notices == null || notices.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.gateway.notices(before: notices.last.createdAt);
      if (!mounted) return;
      final known = <String>{for (final each in notices) each.id};
      setState(() {
        _notices = <FriendNotice>[
          ...notices,
          for (final each in page.notices)
            if (!known.contains(each.id)) each,
        ];
        _hasMore = page.hasMore;
      });
    } on FriendsGatewayException catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          failureLine(error, FriendsWords.noticesFailed),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _answer(FriendNotice notice, {required bool accept}) async {
    if (!_answering.add(notice.id)) return;
    setState(() {});
    try {
      if (accept) {
        final answer = await widget.gateway.acceptRequest(notice.actor.id);
        if (!mounted) return;
        final gone = answer.status == FriendAcceptStatus.notFound;
        if (gone) showAppSnackBar(context, FriendsWords.requestGone);
        setState(() => _answered.add(notice.id));
        if (!gone) widget.onFriendsChanged?.call();
      } else {
        await widget.gateway.declineRequest(notice.actor.id);
        if (mounted) setState(() => _answered.add(notice.id));
      }
    } on FriendsGatewayException catch (error) {
      if (mounted) {
        showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
      }
    } finally {
      _answering.remove(notice.id);
      if (mounted) setState(() {});
    }
  }

  VoidCallback? _tapOf(FriendNotice notice) => switch (notice.kind) {
    'friend_made' => () => widget.onOpenFriend(notice.actor),
    _ => null,
  };

  Widget _body(List<FriendNotice> notices) {
    if (notices.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpacing.massive),
        child: Text(
          FriendsWords.noticesEmpty,
          key: ValueKey<String>('notices-empty'),
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMuted,
        ),
      );
    }
    final now = (widget.now ?? DateTime.now)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final (index, notice) in notices.indexed) ...<Widget>[
          if (index > 0)
            const Divider(height: 1, color: AppColors.borderSubtle),
          _NoticeRow(
            notice: notice,
            tone: index,
            now: now,
            answered: _answered.contains(notice.id),
            busy: _answering.contains(notice.id),
            onTap: _tapOf(notice),
            onAccept: () => unawaited(_answer(notice, accept: true)),
            onDecline: () => unawaited(_answer(notice, accept: false)),
          ),
        ],
        if (_hasMore) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          SocialButton(
            key: const ValueKey<String>('notices-more'),
            label: FriendsWords.more,
            tone: SocialTone.sand,
            loading: _loadingMore,
            onPressed: () => unawaited(_loadMore()),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final notices = _notices;
    return AppPaperScaffold(
      appBar: AppTopBar.back(
        title: FriendsWords.noticesTitle,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: SafeArea(
        top: false,
        child: switch ((notices, _failure)) {
          (null, final failure?) => AppErrorView(
            title: FriendsWords.noticesFailed,
            error: failure,
            onRetry: _retry,
          ),
          (null, null) => const AppLoadingView(),
          (final notices?, _) => ListView(
            key: const ValueKey<String>('notices'),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.socialX,
              AppSpacing.xs,
              AppSpacing.socialX,
              AppSpacing.massive,
            ),
            children: <Widget>[_body(notices)],
          ),
        },
      ),
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    required this.notice,
    required this.tone,
    required this.now,
    required this.answered,
    required this.busy,
    required this.onTap,
    required this.onAccept,
    required this.onDecline,
  });

  final FriendNotice notice;
  final int tone;
  final DateTime now;

  /// Whether its request was answered here.
  final bool answered;
  final bool busy;
  final VoidCallback? onTap;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final name = notice.actor.name ?? FriendsWords.noName;
    final pending =
        notice.kind == 'friend_request' &&
        notice.requestState == 'pending' &&
        !answered;
    return InkWell(
      key: ValueKey<String>('notice-${notice.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SocialAvatar(name, tone: tone, photoUrl: notice.actor.photoUrl),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    FriendsWords.noticeLine(notice),
                    key: ValueKey<String>('notice-line-${notice.id}'),
                    style: AppTextStyles.body,
                  ),
                  Text(
                    FriendsWords.ago(notice.createdAt, now),
                    style: AppTextStyles.caption,
                  ),
                  if (pending)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: Row(
                        children: <Widget>[
                          AppButton(
                            key: ValueKey<String>('notice-accept-${notice.id}'),
                            label: FriendsWords.accept,
                            size: AppButtonSize.compact,
                            widthMode: AppButtonWidthMode.intrinsic,
                            isDisabled: busy,
                            onPressed: onAccept,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          AppButton(
                            key: ValueKey<String>(
                              'notice-decline-${notice.id}',
                            ),
                            label: FriendsWords.decline,
                            variant: AppButtonVariant.neutral,
                            size: AppButtonSize.compact,
                            widthMode: AppButtonWidthMode.intrinsic,
                            isDisabled: busy,
                            onPressed: onDecline,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (!notice.read)
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.sm,
                  top: AppSpacing.xs,
                ),
                child: DecoratedBox(
                  key: ValueKey<String>('notice-unread-${notice.id}'),
                  decoration: const BoxDecoration(
                    color: AppColors.actionSave,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 8),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
