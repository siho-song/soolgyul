import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_top_bar.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'friend_note_card.dart';
import 'widgets/feed_more.dart';
import 'widgets/note_sharing.dart';

/// 내 피드: the member's own notes that friends can see, the newest first, a
/// page at a time, on cards as friends' notes are. A note's reactions are only
/// counted. A note opens its record through [onOpenRecord], where the member
/// can change it; one the server names no card for opens its drink's page.
/// The notes are read again when [changes] fires, the old staying meanwhile.
class MyFeedScreen extends StatefulWidget {
  const MyFeedScreen({
    required this.gateway,
    this.onOpenRecord,
    this.onOpenDrink,
    this.changes,
    super.key,
  });

  final FriendsGateway gateway;

  /// Fires when a record may have changed, such as one opened from here closing.
  final Listenable? changes;

  /// Opens a tapped note's record, given its card.
  final ValueChanged<String>? onOpenRecord;

  /// Opens the drink of a tapped note without a card.
  final ValueChanged<CatalogDrink>? onOpenDrink;

  @override
  State<MyFeedScreen> createState() => _MyFeedScreenState();
}

class _MyFeedScreenState extends State<MyFeedScreen> with LoadMoreOnScroll {
  List<FriendNote>? _shown;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _moreFailed = false;
  final _scroll = ScrollController();

  @override
  ScrollController get listController => _scroll;

  @override
  void dispose() {
    widget.changes?.removeListener(_reload);
    _scroll.dispose();
    super.dispose();
  }

  void _reload() => unawaited(_load());

  Object? _failure;

  @override
  void initState() {
    super.initState();
    widget.changes?.addListener(_reload);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final feed = await widget.gateway.feed(mine: true);
      if (!mounted) return;
      setState(() {
        _shown = feed.notes;
        _hasMore = feed.hasMore;
        _failure = null;
      });
      checkNearEnd();
    } catch (error) {
      if (mounted && _shown == null) setState(() => _failure = error);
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
    final notes = _shown;
    if (_loadingMore || notes == null || notes.isEmpty) return;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final feed = await widget.gateway.feed(
        mine: true,
        before: notes.last.recordedAt,
      );
      if (!mounted) return;
      final known = <String>{for (final note in notes) note.id};
      setState(() {
        _shown = <FriendNote>[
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

  /// The eye of a card: 공개 범위, the sheet the record's own card has. A
  /// note turned to 나만 보기 leaves the list.
  Future<void> _visibility(FriendNote note) async {
    final shown = await showRecordVisibility(
      context,
      widget.gateway,
      recordId: note.id,
    );
    if (shown != false || !mounted) return;
    setState(
      () => _shown = <FriendNote>[
        for (final each in _shown ?? <FriendNote>[])
          if (each.id != note.id) each,
      ],
    );
    showAppSnackBar(context, FriendsWords.myFeedMadePrivate);
  }

  VoidCallback? _opener(FriendNote note) {
    final (cardId, openRecord) = (note.cardId, widget.onOpenRecord);
    if (cardId != null && openRecord != null) return () => openRecord(cardId);
    final openDrink = widget.onOpenDrink;
    if (openDrink == null) return null;
    return () => openDrink(CatalogDrink.fromDrink(note.drink));
  }

  Widget _card(FriendNote note) => FriendNoteCard.own(
    note: note,
    onOpen: _opener(note),
    // The eye's own edge, not its tap target's, is in line with the card's.
    action: Transform.translate(
      offset: const Offset(AppSpacing.s10, 0),
      child: AppIconButton(
        key: ValueKey<String>('my-feed-visibility-${note.id}'),
        icon: AppIconAsset.eye,
        tooltip: FriendsWords.visibilityTitle,
        size: AppIconButtonSize.compact,
        tone: AppIconButtonTone.neutral,
        onPressed: () => unawaited(_visibility(note)),
      ),
    ),
  );

  Widget _list(List<FriendNote> notes) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      for (final (i, note) in notes.indexed) ...<Widget>[
        if (i > 0) const SizedBox(height: AppSpacing.s14),
        _card(note),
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
    final notes = _shown;
    return AppPaperScaffold(
      appBar: AppTopBar.back(
        title: FriendsWords.myFeedTitle,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          controller: _scroll,
          key: const ValueKey<String>('my-feed'),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.socialX,
            AppSpacing.s14,
            AppSpacing.socialX,
            AppSpacing.massive,
          ),
          children: <Widget>[
            if (_failure != null)
              AppCardError(
                message: FriendsWords.myFeedFailed,
                error: _failure,
                onRetry: _retry,
              )
            else if (notes == null)
              const AppLoadingView(compact: true)
            else if (notes.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: AppSpacing.massive),
                child: AppEmptyView(
                  key: ValueKey<String>('my-feed-empty'),
                  message: FriendsWords.myFeedEmpty,
                  showGyeol: true,
                ),
              )
            else
              _list(notes),
          ],
        ),
      ),
    );
  }
}
