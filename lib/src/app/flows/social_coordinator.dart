import 'dart:async';

import 'package:flutter/material.dart' show MaterialPageRoute, Navigator;
import 'package:flutter/widgets.dart';

import '../../config/app_config.dart';
import '../../core/errors/error_report.dart';
import '../../features/catalog/data/catalog_drink.dart';
import '../../features/friends/data/friends_gateway.dart';
import '../../features/friends/data/friends_words.dart';
import '../../features/friends/data/invite_link.dart';
import '../../features/friends/presentation/friend_notes_screen.dart';
import '../../features/friends/presentation/friend_search_screen.dart';
import '../../features/friends/data/notice_tap.dart';
import '../../features/friends/presentation/friends_manage_screen.dart';
import '../../features/friends/presentation/my_feed_screen.dart';
import '../../features/friends/presentation/notices_screen.dart';
import '../../features/friends/presentation/widgets/befriend_sheet.dart';
import '../../features/friends/presentation/widgets/note_sharing.dart';
import '../../navigation/app_route.dart';
import 'app_gateways.dart';
import 'flow_host.dart';

/// 친구 over the app's pages: finding a friend by nickname, 내 친구 관리, and
/// the bottle share links. A bottle sent as a link opens on the drink's own
/// page; once that is closed, home offers to befriend the sender. A link that arrives
/// before the account is signed in and landed waits for that. Friends are
/// not made by links: a friend is asked by nickname and accepts.
class SocialCoordinator {
  SocialCoordinator(
    this._host,
    this._gateways, {
    required this.overPages,
    required this.openShare,
    required this.openDrink,
    required this.openRecord,
    required this.openHome,
  });

  /// Opens the share sheet of the member's own record [recordId].
  final Future<void> Function(String recordId) openShare;

  /// Opens a drink's fit page.
  final ValueChanged<CatalogDrink> openDrink;

  /// Opens one of the member's own records, as the 기록 tab does, through its card.
  final ValueChanged<String> openRecord;

  /// Goes to the home tab.
  final VoidCallback openHome;

  /// What a tapped notification carries (`open`) to open 내 친구 관리.
  static const friendsManageNotice = 'friends_manage';

  /// What a tapped notification carries (`open`) to open 알림.
  static const noticesNotice = 'notices';

  final FlowHost _host;
  final AppGateways _gateways;

  /// Where a screen opened over the pages goes.
  final BuildContext Function() overPages;

  /// Goes up when the member's friends changed: the feed's
  /// lists read again.
  int revision = 0;

  /// How many notices are unread, for the bell.
  int unread = 0;

  String? _waiting;
  bool _managing = false;
  bool _noticing = false;
  StreamSubscription<NoticeTap>? _noticeTaps;

  /// Waits on the router for a shared drink's page to close; at most one.
  VoidCallback? _befriendWait;

  /// Begins to listen for what opens friends: the notifications tapped and,
  /// on a fresh iPhone install, the link left on the clipboard.
  void start() {
    final taps = _gateways.noticeTaps;
    if (taps != null) {
      _noticeTaps = taps.listen(
        _noticeTapped,
        onError: (Object error, StackTrace stack) =>
            reportError(error, stack, where: 'notification tap'),
      );
    }
    unawaited(_receiveInstallClipboard());
  }

  void dispose() {
    unawaited(_noticeTaps?.cancel());
    _stopBefriendWait();
  }

  void _stopBefriendWait() {
    final wait = _befriendWait;
    if (wait == null) return;
    _host.router.removeListener(wait);
    _befriendWait = null;
  }

  Future<void> _receiveInstallClipboard() async {
    final read = _gateways.installClipboard;
    if (read == null) return;
    try {
      receiveText(await read());
    } catch (_) {
      // Without the clipboard the link is simply opened again from the page.
    }
  }

  /// A tap by what it carries: a friends notice (whatever its kind) opens the
  /// inbox; an old push opens what it names.
  void _noticeTapped(NoticeTap tap) {
    switch (tap.open) {
      case friendsManageNotice:
        _managing = true;
      case noticesNotice:
        _noticing = true;
      default:
        return;
    }
    unawaited(openWaiting());
    unawaited(refreshUnread());
  }

  void resetAfterSignOut() {
    _stopBefriendWait();
    _waiting = null;
    _managing = false;
    _noticing = false;
    unread = 0;
  }

  /// Whether [uri] was one of our links (a shared bottle), which then opens
  /// or waits.
  bool receiveLink(Uri uri) =>
      _receive(InviteLinks.parse(uri, baseUrl: AppConfig.claimLinkBaseUrl));

  /// Whether the Play install [referrer] carried one of our links.
  bool receiveReferrer(String referrer) =>
      _receive(InviteLinks.parseInstallReferrer(referrer));

  /// Whether some [text] (the clipboard) held one of our links.
  bool receiveText(String? text) =>
      _receive(InviteLinks.find(text, baseUrl: AppConfig.claimLinkBaseUrl));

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
    final token = _waiting;
    final managing = _managing;
    final noticing = _noticing;
    if ((token == null && !managing && !noticing) || !_landed) {
      return;
    }
    _waiting = null;
    _managing = false;
    _noticing = false;
    // Landing has just swapped the pages: what opens over them waits for
    // the new ones, or it would leave with the old.
    await WidgetsBinding.instance.endOfFrame;
    if (!_host.mounted) return;
    if (token != null) await _openShare(token);
    if (managing) await openFriendsManage();
    if (noticing) await openNotices();
  }

  /// A bottle share link: home, and over it the drink's own page. Once that
  /// page is closed back to home, a sender who is not yet a friend is offered
  /// to be befriended; nobody is befriended by opening the link.
  Future<void> _openShare(String token) async {
    final gateway = _gateways.friends;
    if (gateway == null) return;
    final BottleShare share;
    try {
      share = await gateway.share(token);
    } on FriendsGatewayException {
      if (_host.mounted) _host.showFeedback(FriendsWords.acceptFailed);
      return;
    }
    if (!_host.mounted) return;
    final drink = share.drink;
    if (!share.open || drink == null) {
      _host.showFeedback(FriendsWords.linkGone);
      return;
    }
    openHome();
    openDrink(CatalogDrink.fromDrink(drink));
    if (share.friendStatus == 'not_friends' && share.sender != null) {
      _offerBefriendWhenClosed(gateway, token, share);
    }
  }

  /// Waits for the drink's page to close; back on home, opens the offer.
  void _offerBefriendWhenClosed(
    FriendsGateway gateway,
    String token,
    BottleShare share,
  ) {
    _stopBefriendWait();
    final router = _host.router;
    void closed() {
      if (router.stack.contains(AppRoute.tasteFitDetail)) return;
      _stopBefriendWait();
      if (_host.mounted && router.currentRoute == AppRoute.home) {
        unawaited(_offerBefriend(gateway, token, share));
      }
    }

    _befriendWait = closed;
    router.addListener(closed);
  }

  Future<void> _offerBefriend(
    FriendsGateway gateway,
    String token,
    BottleShare share,
  ) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!_host.mounted) return;
    final name = share.sender?.name ?? FriendsWords.noSender;
    if (await showBefriendSheet(overPages(), name: name) != true) return;
    if (_host.mounted) await _befriendSender(gateway, token, name);
  }

  /// Takes the sender of the link [token] as a friend.
  Future<void> _befriendSender(
    FriendsGateway gateway,
    String token,
    String name,
  ) async {
    final FriendAccept answer;
    try {
      answer = await gateway.acceptShare(token);
    } on FriendsGatewayException {
      if (_host.mounted) _host.showFeedback(FriendsWords.acceptFailed);
      return;
    }
    if (!_host.mounted) return;
    switch (answer.status) {
      case FriendAcceptStatus.friends:
        _changed();
        _host.showFeedback(FriendsWords.befriended(name), success: true);
      case FriendAcceptStatus.already || FriendAcceptStatus.self:
        break;
      case FriendAcceptStatus.notFound:
        _host.showFeedback(FriendsWords.linkGone);
    }
  }

  Future<void> _openNotes(FriendsGateway gateway, Friend friend) =>
      openFriendNotes(
        overPages(),
        gateway: gateway,
        friend: friend,
        onOpenDrink: openDrink,
      );

  void _changed() {
    if (_host.mounted) _host.refresh(() => revision += 1);
  }

  /// The lists were pulled down.
  void reread() => _changed();

  /// + 친구: opens the page where a friend is found by nickname and asked.
  Future<void> addFriend() async {
    final gateway = _gateways.friends;
    if (gateway == null || !_host.mounted) return;
    await Navigator.of(overPages()).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            FriendSearchScreen(gateway: gateway, onChanged: _changed),
      ),
    );
    _changed();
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
          onOpenDrink: openDrink,
          onAddFriend: () => unawaited(addFriend()),
        ),
      ),
    );
    _changed();
  }

  /// Reads how many notices are unread; a failed read keeps the count.
  Future<void> refreshUnread() async {
    final gateway = _gateways.friends;
    if (gateway == null || !_host.mounted || !_landed) return;
    try {
      final count = await gateway.unreadNotices();
      if (_host.mounted && count != unread) _host.refresh(() => unread = count);
    } on FriendsGatewayException {
      // The bell keeps what it showed.
    }
  }

  /// The bell: opens 알림, which marks every notice read.
  Future<void> openNotices() async {
    final gateway = _gateways.friends;
    if (gateway == null || !_host.mounted) return;
    if (unread != 0) _host.refresh(() => unread = 0);
    await Navigator.of(overPages()).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NoticesScreen(
          gateway: gateway,
          onFriendsChanged: _changed,
          onOpenFriend: (friend) => unawaited(_openNotes(gateway, friend)),
        ),
      ),
    );
    _changed();
    unawaited(refreshUnread());
  }

  /// 내 피드: the member's own notes friends can see; a note opens the record, where it can be changed.
  Future<void> openMyFeed() async {
    final gateway = _gateways.friends;
    if (gateway == null || !_host.mounted) return;
    await Navigator.of(overPages()).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MyFeedScreen(
          gateway: gateway,
          onOpenRecord: _openFromMyFeed,
          onOpenDrink: openDrink,
          changes: _myFeedBack,
        ),
      ),
    );
  }

  /// Fires when a record opened from 내 피드 closes: it may have been changed,
  /// hidden from friends or deleted there.
  final ValueNotifier<int> _myFeedBack = ValueNotifier<int>(0);

  void _openFromMyFeed(String cardId) {
    openRecord(cardId);
    final router = _host.router;
    void closed() {
      if (router.stack.contains(AppRoute.onboardingResult)) return;
      router.removeListener(closed);
      _myFeedBack.value++;
    }

    router.addListener(closed);
  }

  /// After a tasting note is saved, new or edited: opens 공개 범위. Closed
  /// without a choice, the record stays as it was (shown to friends when new).
  Future<void> askVisibility(String recordId) async {
    final gateway = _gateways.friends;
    if (gateway == null || !_host.mounted) return;
    await showRecordVisibility(overPages(), gateway, recordId: recordId);
  }
}
