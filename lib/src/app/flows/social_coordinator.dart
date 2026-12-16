import 'dart:async';

import 'package:flutter/material.dart' show MaterialPageRoute, Navigator;
import 'package:flutter/widgets.dart';

import '../../config/app_config.dart';
import '../../features/friends/data/friend_link.dart';
import '../../features/friends/data/friends_words.dart';
import '../../features/friends/data/share_through_phone.dart';
import '../../features/friends/presentation/friend_invite.dart';
import '../../features/friends/presentation/friends_manage_screen.dart';
import '../../features/friends/presentation/widgets/note_sharing.dart';
import '../../navigation/app_route.dart';
import 'app_gateways.dart';
import 'flow_host.dart';

/// 친구 over the app's pages: the member's friend invitation, 내 친구 관리,
/// and the links that lead to them. An invitation that arrives before the
/// account is signed in and landed waits for that.
class SocialCoordinator {
  SocialCoordinator(
    this._host,
    this._gateways, {
    required this.overPages,
    required this.myName,
    this.share = shareThroughPhone,
  });

  final FlowHost _host;
  final AppGateways _gateways;

  /// Where a screen opened over the pages goes.
  final BuildContext Function() overPages;

  /// The member's nickname, said in the words sent with their invitation.
  final String Function() myName;

  final Future<void> Function(String text) share;

  /// Goes up when the member's friends changed: the feed's
  /// lists read again.
  int revision = 0;

  String? _waiting;

  void resetAfterSignOut() {
    _waiting = null;
  }

  /// Whether [uri] was a friend invitation link, which then opens or waits.
  bool receiveLink(Uri uri) =>
      _receive(FriendLink.parse(uri, baseUrl: AppConfig.claimLinkBaseUrl));

  /// Whether the Play install [referrer] carried a friend invitation.
  bool receiveReferrer(String referrer) =>
      _receive(FriendLink.parseInstallReferrer(referrer));

  bool _receive(String? token) {
    if (token == null) return false;
    _waiting = token;
    unawaited(openWaiting());
    return true;
  }

  bool get _landed {
    if (!_host.mounted) return false;
    if (!(_gateways.tasteCard?.isAuthenticated ?? false)) return false;
    return switch (_host.router.currentRoute) {
      AppRoute.appLoading ||
      AppRoute.appLogin ||
      AppRoute.profileSetup => false,
      final route => !route.isOnboarding,
    };
  }

  /// Opens what waits, once the account is signed in and on its pages.
  Future<void> openWaiting() async {
    final waiting = _waiting;
    if (waiting == null || !_landed) return;
    _waiting = null;
    // Landing has just swapped the pages: what opens over them waits for
    // the new ones, or it would leave with the old.
    await WidgetsBinding.instance.endOfFrame;
    if (!_host.mounted) return;
    final gateway = _gateways.friends;
    if (gateway == null) return;
    final friend = await acceptFriendByToken(
      overPages(),
      gateway: gateway,
      token: waiting,
    );
    if (friend == null) return;
    _changed();
    _host.showFeedback(FriendsWords.made(friend.name), success: true);
  }

  void _changed() {
    if (_host.mounted) _host.refresh(() => revision += 1);
  }

  /// The lists were pulled down.
  void reread() => _changed();

  /// + 친구: the member's invitation, to send or copy as a link.
  Future<void> addFriend() async {
    final gateway = _gateways.friends;
    if (gateway == null) return;
    final name = myName().trim();
    await showAddFriendSheet(
      overPages(),
      gateway: gateway,
      share: share,
      myName: name.isEmpty ? null : name,
    );
  }

  /// 내 친구 관리.
  Future<void> openFriendsManage() async {
    final gateway = _gateways.friends;
    if (gateway == null || !_host.mounted) return;
    await Navigator.of(overPages()).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => FriendsManageScreen(
          gateway: gateway,
          revision: revision,
          onInvite: () => unawaited(addFriend()),
        ),
      ),
    );
    _changed();
  }

  /// After a record is made: asks once whether records are shown to
  /// friends, while the member has never answered.
  Future<void> askSharingAfterRecord(String recordId) async {
    final gateway = _gateways.friends;
    if (gateway == null) return;
    try {
      if ((await gateway.sharing()).shareNew != null) return;
    } catch (_) {
      // Unread, it is asked another time.
      return;
    }
    if (!_host.mounted) return;
    await askNoteSharing(overPages(), gateway, recordId: recordId);
  }
}
