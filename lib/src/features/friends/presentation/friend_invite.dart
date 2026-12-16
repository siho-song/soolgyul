import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../config/app_config.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import 'widgets/social_ui.dart';
import '../data/friend_link.dart';
import '../data/friends_gateway.dart';
import '../data/friends_words.dart';

/// The sheet of + 친구: the member's own invitation, a link to send or copy.
/// [myName] is said in the words sent with the link; [share] hands them to
/// the phone's share sheet.
Future<void> showAddFriendSheet(
  BuildContext context, {
  required FriendsGateway gateway,
  required Future<void> Function(String text) share,
  String? myName,
}) => showSocialSheet<void>(
  context: context,
  builder: (_) =>
      _AddFriendSheet(gateway: gateway, share: share, myName: myName),
);

/// Shows whose invitation a link's [token] is and takes it when the member
/// says so. The friend made, or null when they did not.
Future<Friend?> acceptFriendByToken(
  BuildContext context, {
  required FriendsGateway gateway,
  required String token,
}) => showSocialSheet<Friend>(
  context: context,
  builder: (_) => _InvitationSheet(gateway: gateway, token: token),
);

class _AddFriendSheet extends StatefulWidget {
  const _AddFriendSheet({
    required this.gateway,
    required this.share,
    required this.myName,
  });

  final FriendsGateway gateway;
  final Future<void> Function(String text) share;
  final String? myName;

  @override
  State<_AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<_AddFriendSheet> {
  FriendInvite? _invite;
  Object? _failure;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _failure = null);
    try {
      final invite = await widget.gateway.myInvite();
      if (mounted) setState(() => _invite = invite);
    } catch (error) {
      if (mounted) setState(() => _failure = error);
    }
  }

  String _text(FriendInvite invite) =>
      '${FriendsWords.shareText(widget.myName)}\n'
      '${FriendLink.build(AppConfig.claimLinkBaseUrl, invite.token)}';

  Future<void> _copy(FriendInvite invite) async {
    await Clipboard.setData(ClipboardData(text: _text(invite)));
    if (mounted) showAppSnackBar(context, FriendsWords.copied, success: true);
  }

  List<Widget> _mine() {
    final invite = _invite;
    if (_failure != null) {
      return <Widget>[
        AppCardError(
          message: FriendsWords.inviteFailed,
          error: _failure,
          onRetry: () => unawaited(_load()),
        ),
      ];
    }
    if (invite == null) return const <Widget>[AppLoadingView(compact: true)];
    return <Widget>[
      SocialButton(
        key: const ValueKey<String>('friend-invite-share'),
        label: FriendsWords.shareLink,
        tone: SocialTone.sand,
        onPressed: () => unawaited(widget.share(_text(invite))),
      ),
      SocialButton(
        key: const ValueKey<String>('friend-invite-copy'),
        label: FriendsWords.copyLink,
        tone: SocialTone.text,
        onPressed: () => unawaited(_copy(invite)),
      ),
      const Text(
        FriendsWords.inviteLasts,
        textAlign: TextAlign.center,
        style: AppTextStyles.caption,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SocialSheetHeading(title: FriendsWords.addTitle),
        const SizedBox(height: AppSpacing.lg),
        ..._mine(),
      ],
    ),
  );
}

/// A friend invitation as its link shows it, with the button that takes it.
class _InvitationSheet extends StatefulWidget {
  const _InvitationSheet({required this.gateway, required this.token});

  final FriendsGateway gateway;
  final String token;

  @override
  State<_InvitationSheet> createState() => _InvitationSheetState();
}

class _InvitationSheetState extends State<_InvitationSheet> {
  FriendInvitation? _invitation;
  Object? _failure;
  bool _taking = false;
  String? _refusal;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _failure = null);
    try {
      final invitation = await widget.gateway.invitation(widget.token);
      if (mounted) setState(() => _invitation = invitation);
    } catch (error) {
      if (mounted) setState(() => _failure = error);
    }
  }

  Future<void> _take() async {
    if (_taking) return;
    setState(() {
      _taking = true;
      _refusal = null;
    });
    String? refusal;
    Friend? friend;
    try {
      final answer = await widget.gateway.accept(widget.token);
      refusal = FriendsWords.refusal(answer.status);
      friend = answer.friend;
    } on FriendsGatewayException catch (error) {
      refusal = failureLine(error, FriendsWords.acceptFailed);
    }
    if (!mounted) return;
    if (refusal == null) return Navigator.of(context).pop(friend);
    setState(() {
      _taking = false;
      _refusal = refusal;
    });
  }

  @override
  Widget build(BuildContext context) {
    final invitation = _invitation;
    if (_failure != null) {
      return AppCardError(
        message: FriendsWords.acceptFailed,
        error: _failure,
        onRetry: () => unawaited(_load()),
      );
    }
    if (invitation == null) return const AppLoadingView(compact: true);
    if (!invitation.open) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SocialSheetHeading(
            title: FriendsWords.linkGoneTitle,
            body: FriendsWords.linkGone,
          ),
          const SizedBox(height: AppSpacing.xxl),
          SocialButton(
            key: const ValueKey<String>('friend-invitation-ok'),
            label: FriendsWords.ok,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }
    final name = invitation.name ?? FriendsWords.noName;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(child: SocialAvatar(name, size: AppSizes.socialSlot)),
        const SizedBox(height: AppSpacing.md),
        Text(
          FriendsWords.linkTitle(invitation.name),
          textAlign: TextAlign.center,
          style: AppTextStyles.sheetTitle,
        ),
        const SizedBox(height: AppSpacing.s6),
        const Text(
          FriendsWords.linkBody,
          textAlign: TextAlign.center,
          style: AppTextStyles.sheetBody,
        ),
        const SizedBox(height: AppSpacing.xxl),
        if (_refusal case final refusal?) ...<Widget>[
          Text(
            refusal,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.socialDanger,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        SocialButton(
          key: const ValueKey<String>('friend-invitation-take'),
          label: FriendsWords.takeAction,
          loading: _taking,
          onPressed: () => unawaited(_take()),
        ),
      ],
    );
  }
}
