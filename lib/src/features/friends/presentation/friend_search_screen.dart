import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/app_top_bar.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';
import 'widgets/social_ui.dart';

/// 친구 추가: the member types a friend's nickname (the whole of it), and the
/// one who has it shows with what can be done by how the two stand: ask,
/// take the ask back, accept theirs, or nothing when they are friends
/// already or it is the member's own. [onChanged] is told when the two
/// became friends.
class FriendSearchScreen extends StatefulWidget {
  const FriendSearchScreen({required this.gateway, this.onChanged, super.key});

  final FriendsGateway gateway;
  final VoidCallback? onChanged;

  @override
  State<FriendSearchScreen> createState() => _FriendSearchScreenState();
}

class _FriendSearchScreenState extends State<FriendSearchScreen> {
  final _controller = TextEditingController();

  /// The member found; null when nobody was, or before the first search.
  FriendSearchPerson? _person;

  /// How the member and [_person] stand now (the search's own status, moved
  /// on by what the member did on this page).
  String _status = 'none';
  bool _searched = false;
  bool _searching = false;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final nickname = _controller.text.trim();
    if (nickname.isEmpty || _searching) return;
    setState(() => _searching = true);
    try {
      final person = await widget.gateway.search(nickname);
      if (!mounted) return;
      setState(() {
        _person = person;
        _status = person?.status ?? 'none';
        _searched = true;
      });
    } on FriendsGatewayException catch (error) {
      if (mounted) {
        showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  /// Runs [act] on the found member with the buttons held, and tells a
  /// failure.
  Future<void> _act(
    Future<void> Function(FriendSearchPerson person) act,
  ) async {
    final person = _person;
    if (person == null || _busy) return;
    setState(() => _busy = true);
    try {
      await act(person);
    } on FriendsGatewayException catch (error) {
      if (mounted) {
        showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() => _act((person) async {
    final status = await widget.gateway.request(person.id);
    if (!mounted) return;
    switch (status) {
      case 'requested':
        setState(() => _status = 'requested');
        showAppSnackBar(context, FriendsWords.requestSent, success: true);
      case 'friends':
        _madeFriends(person);
      case 'already':
        setState(() => _status = 'friends');
      case 'self':
        setState(() => _status = 'self');
      default:
        setState(() {
          _person = null;
          _status = 'none';
        });
    }
  });

  Future<void> _cancel() => _act((person) async {
    await widget.gateway.cancelRequest(person.id);
    if (mounted) setState(() => _status = 'none');
  });

  Future<void> _accept() => _act((person) async {
    final answer = await widget.gateway.acceptRequest(person.id);
    if (!mounted) return;
    switch (answer.status) {
      case FriendAcceptStatus.friends:
        _madeFriends(person);
      case FriendAcceptStatus.already:
        setState(() => _status = 'friends');
      case FriendAcceptStatus.self:
        setState(() => _status = 'self');
      case FriendAcceptStatus.notFound:
        setState(() => _status = 'none');
        showAppSnackBar(context, FriendsWords.requestGone);
    }
  });

  void _madeFriends(FriendSearchPerson person) {
    setState(() => _status = 'friends');
    showAppSnackBar(context, FriendsWords.made(person.name), success: true);
    widget.onChanged?.call();
  }

  /// What the found member's row ends with, by how the two stand.
  Widget _action() => switch (_status) {
    'requested' => AppButton(
      key: const ValueKey<String>('friend-search-cancel'),
      label: FriendsWords.cancel,
      variant: AppButtonVariant.neutral,
      size: AppButtonSize.compact,
      widthMode: AppButtonWidthMode.intrinsic,
      isDisabled: _busy,
      onPressed: () => unawaited(_cancel()),
    ),
    'incoming' => AppButton(
      key: const ValueKey<String>('friend-search-accept'),
      label: FriendsWords.accept,
      size: AppButtonSize.compact,
      widthMode: AppButtonWidthMode.intrinsic,
      isLoading: _busy,
      onPressed: () => unawaited(_accept()),
    ),
    'friends' => const Text(
      FriendsWords.alreadyFriends,
      key: ValueKey<String>('friend-search-friends'),
      style: AppTextStyles.bodyMuted,
    ),
    'self' => const Text(
      FriendsWords.itsMe,
      key: ValueKey<String>('friend-search-self'),
      style: AppTextStyles.bodyMuted,
    ),
    _ => AppButton(
      key: const ValueKey<String>('friend-search-add'),
      label: FriendsWords.addFriend,
      size: AppButtonSize.compact,
      widthMode: AppButtonWidthMode.intrinsic,
      isLoading: _busy,
      onPressed: () => unawaited(_add()),
    ),
  };

  Widget _result() {
    final person = _person;
    if (_searching) return const AppLoadingView(compact: true);
    if (!_searched) return const SizedBox.shrink();
    if (person == null) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xl),
        child: Text(
          FriendsWords.searchNone,
          key: ValueKey<String>('friend-search-none'),
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMuted,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: KeyedSubtree(
        key: const ValueKey<String>('friend-search-result'),
        child: SocialPersonRow(
          name: person.name ?? FriendsWords.noName,
          photoUrl: person.photoUrl,
          trailing: _action(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppPaperScaffold(
    appBar: AppTopBar.back(
      title: FriendsWords.searchTitle,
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
          AppTextField(
            key: const ValueKey<String>('friend-search-field'),
            controller: _controller,
            autofocus: true,
            hintText: FriendsWords.searchHint,
            variant: AppTextFieldVariant.search,
            size: AppTextFieldSize.compact,
            textInputAction: TextInputAction.search,
            onFieldSubmitted: (_) => unawaited(_search()),
            // A name typed again is a new search: the old answer goes.
            onChanged: (_) {
              if (_searched) {
                setState(() {
                  _searched = false;
                  _person = null;
                });
              }
            },
          ),
          _result(),
        ],
      ),
    ),
  );
}
