import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_top_bar.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'widgets/social_ui.dart';

/// 알림: what happened among friends, the newest first, a page at a time.
/// Opening it marks every notice read (the rows keep their unread mark until
/// the page is left). A friend request is answered in its row, and the row
/// goes once answered; a new friend opens their notes. A row slid to the left
/// shows a trash button that deletes it.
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

  /// Reads the page after the last row, or after [after] when the page has
  /// no row left.
  Future<void> _loadMore({FriendNotice? after}) async {
    final notices = _notices;
    final last = notices == null || notices.isEmpty ? after : notices.last;
    if (_loadingMore || notices == null || last == null) return;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.gateway.notices(before: last.createdAt);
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
        _drop(notice);
        if (!gone) widget.onFriendsChanged?.call();
      } else {
        await widget.gateway.declineRequest(notice.actor.id);
        if (mounted) _drop(notice);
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

  /// Takes [notice] off the page; answers where it stood, -1 when it was not
  /// there. A page left empty reads the older notices, if any.
  int _drop(FriendNotice notice) {
    final notices = _notices;
    final at = notices?.indexOf(notice) ?? -1;
    if (notices == null || at < 0) return -1;
    final left = <FriendNotice>[...notices]..removeAt(at);
    setState(() => _notices = left);
    if (left.isEmpty && _hasMore) unawaited(_loadMore(after: notice));
    return at;
  }

  /// Deletes [notice] at once and puts it back when the server refuses.
  Future<void> _delete(FriendNotice notice) async {
    final at = _drop(notice);
    if (at < 0) return;
    try {
      await widget.gateway.deleteNotice(notice.id);
    } on FriendsGatewayException catch (error) {
      if (!mounted) return;
      final notices = <FriendNotice>[...?_notices];
      setState(
        () =>
            _notices = notices
              ..insert(at < notices.length ? at : notices.length, notice),
      );
      showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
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
          _SwipeToDelete(
            key: ValueKey<String>('notice-swipe-${notice.id}'),
            deleteKey: ValueKey<String>('notice-delete-${notice.id}'),
            onDelete: () => unawaited(_delete(notice)),
            child: _NoticeRow(
              notice: notice,
              tone: index,
              now: now,
              busy: _answering.contains(notice.id),
              onTap: _tapOf(notice),
              onAccept: () => unawaited(_answer(notice, accept: true)),
              onDecline: () => unawaited(_answer(notice, accept: false)),
            ),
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
    required this.busy,
    required this.onTap,
    required this.onAccept,
    required this.onDecline,
  });

  final FriendNotice notice;
  final int tone;
  final DateTime now;
  final bool busy;
  final VoidCallback? onTap;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final name = notice.actor.name ?? FriendsWords.noName;
    final pending =
        notice.kind == 'friend_request' && notice.requestState == 'pending';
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

/// A row that slides to the left to show a trash button; a tap on the button
/// deletes it, a tap on the slid row closes it again.
class _SwipeToDelete extends StatefulWidget {
  const _SwipeToDelete({
    required this.deleteKey,
    required this.onDelete,
    required this.child,
    super.key,
  });

  final Key deleteKey;
  final VoidCallback onDelete;
  final Widget child;

  @override
  State<_SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<_SwipeToDelete>
    with SingleTickerProviderStateMixin {
  static const _buttonWidth = 72.0;

  /// How far a fling must go (logical pixels a second) to open or close.
  static const _flingSpeed = 300.0;

  late final _slide = AnimationController(
    vsync: this,
    duration: AppDurations.standard,
  );

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails details) {
    _slide.value -= (details.primaryDelta ?? 0) / _buttonWidth;
  }

  void _settle(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    final open =
        speed < -_flingSpeed || (speed <= _flingSpeed && _slide.value > .5);
    unawaited(open ? _slide.forward() : _slide.reverse());
  }

  void _close() => unawaited(_slide.reverse());

  void _delete() {
    _slide.value = 0;
    widget.onDelete();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: _drag,
      onHorizontalDragEnd: _settle,
      child: AnimatedBuilder(
        animation: _slide,
        child: widget.child,
        builder: (context, child) {
          final open = _slide.value > 0;
          return Stack(
            children: <Widget>[
              Transform.translate(
                offset: Offset(-_buttonWidth * _slide.value, 0),
                child: open
                    ? GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _close,
                        child: AbsorbPointer(child: child),
                      )
                    : child,
              ),
              if (open)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  width: _buttonWidth * _slide.value,
                  child: ClipRect(
                    child: Material(
                      color: AppColors.socialDanger,
                      child: InkWell(
                        key: widget.deleteKey,
                        onTap: _delete,
                        child: const Center(
                          child: AppIcon(
                            AppIconAsset.trash,
                            size: 22,
                            color: AppColors.textOnPrimary,
                            semanticLabel: FriendsWords.deleteNotice,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
