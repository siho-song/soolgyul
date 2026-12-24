import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../../widgets/app_state_view.dart';
import 'widgets/feed_more.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'friend_note_card.dart';
import 'friend_notes_screen.dart';
import 'friends_onboarding.dart';

/// The 친구 part of the feed tab: the friends' notes, the newest first. With
/// nothing to read, with friends or without, what friends give and the way
/// in: add a friend.
class FriendsTab extends StatefulWidget {
  const FriendsTab({
    required this.gateway,
    this.onOpenDrink,
    this.friendId,
    this.revision = 0,
    super.key,
  });

  final FriendsGateway gateway;

  /// Opens the drink of a tapped note.
  final ValueChanged<CatalogDrink>? onOpenDrink;

  /// Only this friend's notes; null for every friend's.
  final String? friendId;

  /// Goes up when the member's friends changed elsewhere (an invitation
  /// taken): the part is read again.
  final int revision;

  @override
  State<FriendsTab> createState() => _FriendsTabState();
}

class _FriendsTabState extends State<FriendsTab> with LoadMoreOnScroll {
  /// What was last read of every friend's notes, shown at once (warmed while
  /// the app loaded) and read again under it.
  late final RemembersFriends? _remembered = switch (widget.gateway) {
    final RemembersFriends remembers when widget.friendId == null => remembers,
    _ => null,
  };

  late List<Friend> _friends =
      _remembered?.rememberedFriends ?? const <Friend>[];

  late List<FriendNote>? _notes = _remembered?.rememberedFeed?.notes;
  late bool _hasMore = _remembered?.rememberedFeed?.hasMore ?? false;
  bool _loadingMore = false;
  bool _moreFailed = false;
  Object? _failure;

  /// The notes whose reaction the server has not answered yet.
  final _reacting = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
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
        widget.gateway.feed(friendId: widget.friendId),
      ]);
      if (!mounted) return;
      final feed = read[1] as FriendFeed;
      setState(() {
        _friends = read[0] as List<Friend>;
        _notes = feed.notes;
        _hasMore = feed.hasMore;
        _failure = null;
      });
      checkNearEnd();
    } catch (error) {
      // What is on screen stays readable when reading it again fails.
      if (mounted && _notes == null) setState(() => _failure = error);
    }
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_load());
  }

  @override
  bool get moreWanted => _hasMore && !_loadingMore && !_moreFailed;

  @override
  Future<void> loadMore() async {
    final notes = _notes;
    if (_loadingMore || notes == null || notes.isEmpty) return;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final feed = await widget.gateway.feed(
        before: notes.last.recordedAt,
        friendId: widget.friendId,
      );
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
    } on FriendsGatewayException {
      if (mounted) setState(() => _moreFailed = true);
    } finally {
      if (mounted) {
        setState(() => _loadingMore = false);
        checkNearEnd();
      }
    }
  }

  void _putReactions(String id, List<NoteReaction> reactions) {
    final notes = _notes;
    if (notes == null || !mounted) return;
    setState(() {
      _notes = <FriendNote>[
        for (final note in notes)
          if (note.id == id)
            FriendNote.fromJson(<String, Object?>{
              ...note.toJson(),
              'reactions': <Object?>[for (final r in reactions) r.toJson()],
            })
          else
            note,
      ];
    });
  }

  /// Sets or clears a reaction at once, then takes the server's state; a
  /// refusal puts the reactions back.
  Future<void> _react(FriendNote note, NoteReactionKind kind) async {
    final before = note.reactions;
    if (before == null || !_reacting.add(note.id)) return;
    _putReactions(note.id, <NoteReaction>[
      for (final each in before)
        if (each.kind == kind)
          NoteReaction(
            kind: kind,
            count: each.count + (each.mine ? -1 : 1),
            mine: !each.mine,
          )
        else
          each,
    ]);
    try {
      _putReactions(note.id, await widget.gateway.react(note.id, kind));
    } on FriendsGatewayException catch (error) {
      if (!mounted) return;
      _putReactions(note.id, before);
      showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
    } finally {
      _reacting.remove(note.id);
    }
  }

  /// The friend's place in the row, the tone their avatar wears; null if gone.
  int? _toneOf(FriendNote note) {
    final tone = _friends.indexWhere((friend) => friend.id == note.friend.id);
    return tone < 0 ? null : tone;
  }

  /// The notes of one friend, over the feed.
  void _openFriend(FriendNote note) => unawaited(
    openFriendNotes(
      context,
      gateway: widget.gateway,
      onOpenDrink: widget.onOpenDrink,
      friend: note.friend,
      tone: _toneOf(note),
    ),
  );

  /// Nothing to read: the feed shows what friends give, with friends or
  /// without; one friend's page says their records come here.
  Widget _empty() => widget.friendId == null
      ? const Padding(
          padding: EdgeInsets.only(top: AppSpacing.s14),
          child: FriendsOnboarding(),
        )
      : const Padding(
          padding: EdgeInsets.only(top: AppSpacing.lg),
          child: Text(
            FriendsWords.emptyTitle,
            key: ValueKey<String>('friend-notes-empty'),
            textAlign: TextAlign.center,
            style: AppTextStyles.cardTitle,
          ),
        );

  Widget _timeline(List<FriendNote> notes) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final (i, note) in notes.indexed) ...<Widget>[
        if (i > 0) const SizedBox(height: AppSpacing.s14),
        FriendNoteCard(
          note: note,
          tone: _toneOf(note),
          onOpen: switch (widget.onOpenDrink) {
            final open? => () => open(CatalogDrink.fromDrink(note.drink)),
            null => null,
          },
          onOpenFriend: widget.friendId == null
              ? () => _openFriend(note)
              : null,
          onReact: (kind) => unawaited(_react(note, kind)),
        ),
      ],
      FeedMoreFooter(
        loading: _loadingMore,
        failed: _moreFailed,
        onRetry: () => unawaited(loadMore()),
      ),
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
