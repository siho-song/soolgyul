import 'dart:async';

import 'package:flutter/material.dart' show MaterialPageRoute, Navigator;
import 'package:flutter/widgets.dart';

import '../../features/friends/data/friends_gateway.dart'
    show FriendsGatewayException;
import '../../features/friends/data/friends_words.dart';
import '../../features/friends/data/share_gateway.dart';
import '../../features/friends/presentation/share_card/share_composer.dart';
import '../../features/profile/presentation/favorite_drinks_screen.dart';
import '../../widgets/app_snack_bar.dart';
import 'app_gateways.dart';
import 'flow_host.dart';

/// The share card and 간직한 노트 over the app's pages: the popup offered
/// after a record the member rated highly, the composer page opened from a
/// card or a list, and 간직한 노트 itself.
class ShareCoordinator {
  ShareCoordinator(
    this._host,
    this._gateways, {
    required this.overPages,
    required this.openRecord,
    required this.openRecords,
  });

  final FlowHost _host;
  final AppGateways _gateways;

  /// Where a screen or sheet opened over the pages goes.
  final BuildContext Function() overPages;

  /// Opens the member's own record screen of a 내 노트함 row.
  final Future<void> Function(FavoriteDrink favorite) openRecord;

  /// Goes to the 기록 tab.
  final VoidCallback openRecords;

  /// Fires when a record was put in 내 노트함 or taken out, so the list reads
  /// again.
  final ValueNotifier<int> favoritesChanged = ValueNotifier<int>(0);

  /// The records whose share popup was offered after saving, in this
  /// session: such a record's 간직한 노트 notice leaves out 카드 공유.
  final Set<String> offered = <String>{};

  /// A record this good is offered the share popup after it is saved.
  static bool isWorthSharing(ShareCard card) =>
      (card.rating ?? 0) >= 4 || card.revisit == 'want_again';

  /// Whether the app can share cards at all.
  bool get available =>
      _gateways.share != null && _gateways.shareCardSender != null;

  /// After a record is saved, new or edited and its 공개 범위 answered: the
  /// share popup, when the record is rated 4 or more or the member wants it
  /// again. A card that cannot be read shows nothing.
  Future<void> offerAfterSave(String recordId) async {
    final gateway = _gateways.share;
    if (gateway == null || !available || !_host.mounted) return;
    final ShareCard card;
    try {
      card = await gateway.card(recordId: recordId);
    } on FriendsGatewayException {
      return;
    }
    if (!isWorthSharing(card) || !_host.mounted) return;
    offered.add(recordId);
    if (await askToShare(overPages()) != true || !_host.mounted) return;
    await openShareComposer(
      overPages(),
      card: Future<ShareCard>.value(card),
      onSend: _send,
    );
  }

  /// The composer page of the member's record [recordId], from a card or a
  /// list; it closes again, saying so, when the card cannot be read.
  Future<void> openShare(String recordId) =>
      _openComposer((gateway) => gateway.card(recordId: recordId));

  /// The composer page of a drink the member has not recorded, recommended as
  /// one they think suits the friend.
  Future<void> openDrinkShare(String drinkId) =>
      _openComposer((gateway) => gateway.card(drinkId: drinkId));

  Future<void> _openComposer(
    Future<ShareCard> Function(ShareGateway gateway) read,
  ) async {
    final gateway = _gateways.share;
    if (gateway == null || !available || !_host.mounted) return;
    await openShareComposer(
      overPages(),
      card: read(gateway),
      onSend: _send,
      onUnavailable: () {
        if (_host.mounted) _host.showFeedback(ShareWords.sendFailed);
      },
    );
  }

  /// Sends [card] as the sender composed it: its quote is their words (none
  /// when empty) and its tone the colour they picked.
  Future<bool> _send(ShareCard card) async {
    final gateway = _gateways.share;
    final sender = _gateways.shareCardSender;
    if (gateway == null || sender == null) return false;
    try {
      final link = await gateway.link(
        recordId: card.recordId,
        drinkId: card.recordId == null ? card.drinkId : null,
        message: card.quote,
        tone: card.tone,
      );
      return await sender.send(card: card, link: link);
    } on FriendsGatewayException {
      return false;
    }
  }

  /// Whether the record is among 간직한 노트; null when that cannot be read.
  Future<bool?> isFavorite(String recordId) async {
    final gateway = _gateways.share;
    if (gateway == null) return null;
    try {
      final favorites = await gateway.favorites();
      return favorites.any((each) => each.recordId == recordId);
    } on FriendsGatewayException {
      return null;
    }
  }

  /// Puts the record [recordId] among 간직한 노트 or takes it out, and says so
  /// in a notice on [noticeContext]'s page. A record just made a favourite
  /// says 간직한 노트에 담았어요 with 카드 공유, unless it was offered the share
  /// popup already. Whether it went through.
  Future<bool> setFavorite(
    BuildContext noticeContext,
    String recordId, {
    required bool favorite,
  }) async {
    final gateway = _gateways.share;
    if (gateway == null) return false;
    try {
      await gateway.setFavorite(recordId, favorite: favorite);
      favoritesChanged.value++;
      if (!noticeContext.mounted) return true;
      if (!favorite) {
        showAppSnackBar(noticeContext, ShareWords.taken);
        return true;
      }
      final shareable = !offered.contains(recordId);
      showAppSnackBar(
        noticeContext,
        ShareWords.favoriteMade,
        success: true,
        actionLabel: shareable ? ShareWords.shareCard : null,
        onAction: shareable ? () => unawaited(openShare(recordId)) : null,
      );
      return true;
    } on FriendsGatewayException catch (error) {
      if (noticeContext.mounted) {
        showAppSnackBar(
          noticeContext,
          error.code == 'not_drunk'
              ? ShareWords.notDrunk
              : failureLine(error, ShareWords.favoriteFailed),
        );
      }
      return false;
    }
  }

  /// 내 정보's 내 노트함.
  Future<void> openFavorites() async {
    final gateway = _gateways.share;
    if (gateway == null || !_host.mounted) return;
    await Navigator.of(overPages()).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => FavoriteDrinksScreen(
          gateway: gateway,
          onShare: (recordId) => unawaited(openShare(recordId)),
          onOpen: (favorite) => unawaited(openRecord(favorite)),
          changes: favoritesChanged,
          onOpenRecords: () {
            Navigator.of(overPages()).pop();
            openRecords();
          },
        ),
      ),
    );
  }
}
