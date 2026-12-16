import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import 'widgets/social_ui.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'friend_note_card.dart';
import 'friend_note_detail_screen.dart';
import 'friends_onboarding.dart';

/// The 친구 part of the feed tab: the friends' notes, the newest first. With
/// no friend, what friends give and the way in: invite a friend.
class FriendsTab extends StatefulWidget {
  const FriendsTab({
    required this.gateway,
    required this.onInvite,
    this.revision = 0,
    super.key,
  });

  final FriendsGateway gateway;
  final VoidCallback onInvite;

  /// Goes up when the member's friends changed elsewhere (an invitation
  /// taken): the part is read again.
  final int revision;

  @override
  State<FriendsTab> createState() => _FriendsTabState();
}

class _FriendsTabState extends State<FriendsTab> {
  List<Friend> _friends = const <Friend>[];

  /// The notes on screen; the page of one note reads them too.
  final _shown = ValueNotifier<List<FriendNote>?>(null);
  List<FriendNote>? get _notes => _shown.value;
  set _notes(List<FriendNote>? notes) => _shown.value = notes;
  bool _hasMore = false;
  bool _loadingMore = false;
  Object? _failure;

  /// The notes whose 나도 궁금해요 the server has not answered yet.
  final _toggling = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(FriendsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final read = await Future.wait<Object>(<Future<Object>>[
        widget.gateway.friends(),
        widget.gateway.feed(),
      ]);
      if (!mounted) return;
      final feed = read[1] as FriendFeed;
      setState(() {
        _friends = read[0] as List<Friend>;
        _notes = feed.notes;
        _hasMore = feed.hasMore;
        _failure = null;
      });
    } catch (error) {
      // What is on screen stays readable when reading it again fails.
      if (mounted && _notes == null) setState(() => _failure = error);
    }
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_load());
  }

  Future<void> _loadMore() async {
    final notes = _notes;
    if (_loadingMore || notes == null || notes.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final feed = await widget.gateway.feed(before: notes.last.recordedAt);
      if (!mounted) return;
      final known = <String>{for (final note in notes) note.id};
      setState(() {
        _notes = <FriendNote>[
          ...notes,
          for (final note in feed.notes)
            if (!known.contains(note.id)) note,
        ];
        _hasMore = feed.hasMore;
      });
    } on FriendsGatewayException catch (error) {
      if (mounted) {
        showAppSnackBar(context, failureLine(error, FriendsWords.feedFailed));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _put(String id, FriendNoteCurious curious) {
    final notes = _notes;
    if (notes == null) return;
    setState(() {
      _notes = <FriendNote>[
        for (final note in notes)
          if (note.id == id)
            FriendNote(
              id: note.id,
              friend: note.friend,
              recordedAt: note.recordedAt,
              drink: note.drink,
              note: note.note,
              revisit: note.revisit,
              badge: note.badge,
              curious: curious,
            )
          else
            note,
      ];
    });
  }

  /// Flips the member's 나도 궁금해요 at once and undoes it when the server
  /// does not take it.
  Future<void> _toggleCurious(FriendNote note) async {
    if (!_toggling.add(note.id)) return;
    final before = note.curious;
    _put(
      note.id,
      FriendNoteCurious(
        count: before.count + (before.mine ? -1 : 1),
        mine: !before.mine,
      ),
    );
    try {
      _put(note.id, await widget.gateway.toggleCurious(note.id));
    } on FriendsGatewayException catch (error) {
      if (!mounted) return;
      _put(note.id, before);
      showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
    } finally {
      _toggling.remove(note.id);
    }
  }

  /// The note's own page, over the feed.
  void _openNote(FriendNote note) {
    final tone = _friends.indexWhere((friend) => friend.id == note.friend.id);
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => FriendNoteDetailScreen(
            notes: _shown,
            opened: note,
            tone: tone < 0 ? null : tone,
            onCurious: (each) => unawaited(_toggleCurious(each)),
          ),
        ),
      ),
    );
  }

  Widget _empty() => _friends.isEmpty
      ? FriendsOnboarding(onInvite: widget.onInvite)
      : const Column(
          children: <Widget>[
            SizedBox(height: AppSpacing.lg),
            Text(
              FriendsWords.emptyTitle,
              textAlign: TextAlign.center,
              style: AppTextStyles.cardTitle,
            ),
            SizedBox(height: AppSpacing.xs),
            Text(
              FriendsWords.emptyBody,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMuted,
            ),
          ],
        );

  Widget _timeline(List<FriendNote> notes) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final (i, note) in notes.indexed) ...<Widget>[
        if (i > 0) const Divider(height: 1, color: AppColors.borderSubtle),
        FriendNoteCard(
          note: note,
          onOpen: () => _openNote(note),
          onCurious: () => unawaited(_toggleCurious(note)),
        ),
      ],
      if (_hasMore) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        SocialButton(
          key: const ValueKey<String>('friends-notes-more'),
          label: FriendsWords.more,
          tone: SocialTone.sand,
          loading: _loadingMore,
          onPressed: () => unawaited(_loadMore()),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final notes = _notes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_failure != null)
          AppCardError(
            message: FriendsWords.feedFailed,
            error: _failure,
            onRetry: _retry,
          )
        else if (notes == null)
          const AppLoadingView(compact: true)
        else if (notes.isEmpty)
          _empty()
        else
          _timeline(notes),
      ],
    );
  }
}
