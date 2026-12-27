import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../config/app_config.dart';
import '../../core/secure_session_storage.dart';
import '../../features/taste_card/data/taste_card_gateway.dart';
import '../../features/taste_card/data/claim_link.dart';
import '../../features/taste_card/data/taste_card_result.dart';
import '../../navigation/app_route.dart';
import '../state/visitor_keep.dart';
import 'app_gateways.dart';
import 'flow_host.dart';
import 'taste_card_coordinator.dart';
import '../../core/errors/error_report.dart';

/// Opens a web card from a link, a Play install referrer or the clipboard
/// on a fresh iPhone install. A visitor sees it at once with its ticket
/// ([openForVisitor]); the ticket waits for the sign-in that keeps it.
class ClaimCoordinator {
  ClaimCoordinator(
    this._host,
    this._gateways,
    this._tasteCard, {
    this.mayOpen,
    this.storage,
    this.visitor,
    this.onOtherLink,
    this.onOtherReferrer,
    this.onOtherText,
  });

  final VisitorKeep? visitor;
  final PendingCardStorage? storage;
  final FlowHost _host;
  final AppGateways _gateways;
  final TasteCardCoordinator _tasteCard;

  /// Asked before the card opens over the app: false leaves the link, which
  /// can be opened again while its ticket lasts.
  final Future<bool> Function()? mayOpen;

  /// A link opened in the app, and the Play install referrer, that carry no
  /// card: another kind of invitation may ride in them.
  final void Function(Uri link)? onOtherLink;
  final void Function(String referrer)? onOtherReferrer;

  /// The clipboard of a fresh iPhone install, read once, when it holds no
  /// card: a shared bottle's link may be there instead.
  final void Function(String text)? onOtherText;

  // A tapped link wins over a slower startup read.
  bool _receivedCard = false;
  TasteCardPendingConversion? _pending;
  TasteCardPendingConversion? _claiming;
  TasteCardResult? _preview;
  TasteCardResult? get preview => _preview;

  /// The read of the waiting card with its ticket, while it runs.
  Future<TasteCardResult>? _reading;

  /// The waiting card was brought from the web and opened here.
  bool _opened = false;
  bool get hasOpened => _pending != null && _opened;

  /// The waiting card is one the visitor has been shown in this app: just
  /// made in it, or brought from the web and opened.
  bool _own = false;
  bool get hasOwn => _pending != null && _own;

  StreamSubscription<Uri>? _links;

  bool get hasPending => _pending != null;

  /// How long the app's opening waits for what a card may arrive in.
  static const _startupWait = Duration(seconds: 3);
  final _startupRead = Completer<void>();
  Timer? _startupLimit;

  /// Ends once a card has arrived with the launch, or none has: the phone,
  /// the store and the clipboard were asked. An iPhone asks its owner first,
  /// so it ends after a while all the same.
  Future<void> get startupRead => _startupRead.future;

  void _endStartupRead() {
    _startupLimit?.cancel();
    if (!_startupRead.isCompleted) _startupRead.complete();
  }

  TasteCardPendingConversion? _webCard;
  bool _pendingFromWeb = false;
  final _sendingClicks = <String>{};

  bool isWebCard(TasteCardResult result) =>
      !_gateways.isWeb && _webCard?.resultId == result.resultId;

  void cardDisplayed(TasteCardResult result) {
    if (!isWebCard(result)) return;
    final ticket = _webCard!;
    _webCard = null;
    _gateways.analytics.event('web_card_displayed');
    recordHandoff(ticket, arrived: true, displayed: true);
  }

  void retryClick() {
    if (visitor?.pendingClick() case final ticket?) {
      recordHandoff(ticket, arrived: false);
    }
  }

  // Never wait before launching the store. Only retry the server write,
  // not the tap event used for advertising or conversion reporting.
  void recordHandoff(
    TasteCardPendingConversion ticket, {
    required bool arrived,
    bool displayed = false,
  }) {
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'ios',
      TargetPlatform.android => 'android',
      _ => null,
    };
    if (platform == null) return;
    if (_gateways.tasteCard case final CardHandoffGateway cards) {
      final id = ticket.resultId;
      if (!arrived) {
        if (!_sendingClicks.add(id)) return;
        visitor?.rememberClick(id);
      }
      Future.sync(
            () => cards.recordHandoff(
              ticket,
              platform: platform,
              arrived: arrived,
              displayed: displayed,
            ),
          )
          .then((_) {
            if (!arrived) visitor?.clearClick(id);
          })
          .whenComplete(() {
            if (!arrived) _sendingClicks.remove(id);
          })
          .ignore();
    }
  }

  void start() {
    retryClick();
    final links = _gateways.incomingLinks;
    if (links != null) {
      _links = links.listen(
        receiveLink,
        onError: (Object error, StackTrace stack) =>
            reportError(error, stack, where: 'link'),
      );
    }
    _startupLimit = Timer(_startupWait, _endStartupRead);
    unawaited(
      Future.wait(<Future<void>>[
        _restoreCard(),
        _receiveInstallReferrer(),
        _receiveInstallClipboard(),
      ]).whenComplete(_endStartupRead),
    );
  }

  void dispose() {
    _startupLimit?.cancel();
    unawaited(_links?.cancel());
  }

  Future<void> _restoreCard() async {
    final saved = await storage?.read();
    if (saved == null || _receivedCard || !_host.mounted) return;
    final uri = Uri.tryParse(saved);
    final ticket = uri == null
        ? null
        : TasteCardClaimLink.parse(uri, baseUrl: AppConfig.claimLinkBaseUrl);
    if (ticket == null) {
      await storage?.save(null);
      return;
    }
    await receive(
      ticket,
      restoring: true,
      restoredWeb: uri?.queryParameters['web'] == '1',
    );
  }

  /// Reads the waiting card [claim] with its ticket; one read serves whoever
  /// asks for it meanwhile.
  Future<TasteCardResult> _read(TasteCardPendingConversion claim) {
    if (_reading case final reading? when identical(_pending, claim)) {
      return reading;
    }
    late final Future<TasteCardResult> reading;
    reading = _readWithTicket(claim).whenComplete(() {
      if (identical(_reading, reading)) _reading = null;
    });
    return _reading = reading;
  }

  Future<TasteCardResult> _readWithTicket(
    TasteCardPendingConversion claim,
  ) async {
    final gateway = _gateways.tasteCard;
    if (gateway is! CardHandoffGateway) {
      throw StateError('no gateway to read a web card with');
    }
    final TasteCardResult card;
    try {
      card = await (gateway as CardHandoffGateway).previewVisitorCard(claim);
    } catch (error) {
      if (identical(_webCard, claim)) {
        _gateways.analytics.event(
          _isRefused(error)
              ? 'web_card_preview_rejected'
              : 'web_card_preview_failed',
        );
      }
      // A network error should not prevent the claim after login.
      if (_isRefused(error) && _host.mounted && identical(_pending, claim)) {
        _host.refresh(() => _pending = null);
        unawaited(storage?.save(null));
      }
      rethrow;
    }
    if (card.resultId != claim.resultId || card.isSaved) {
      throw StateError('the ticket opened another card');
    }
    // The ticket ranks the drinks that fit it, and keeps it.
    final shown = TasteCardResult(
      resultId: card.resultId,
      snapshotRef: card.snapshotRef,
      ownership: card.ownership,
      viewData: card.viewData,
      recordId: card.recordId,
      catalogItemId: card.catalogItemId,
      pendingConversion: claim,
      wire: card.wire,
    );
    if (_host.mounted && identical(_pending, claim)) {
      _host.refresh(() => _preview = shown);
    }
    return shown;
  }

  /// The server will not take this ticket again.
  static bool _isRefused(Object error) {
    final code = error is TasteCardGatewayException ? error.code : null;
    return code == 'anonymous_result_expired' ||
        code == 'result_not_found' ||
        code == 'visitor_card_request_invalid' ||
        (code?.startsWith('conversion_token_') ?? false);
  }

  /// 맞는 술 보기: the card brought from the web opens as one just made in
  /// the app does, with what it found first. One the server no longer has
  /// leads back to the ordinary first page; any other failure to read it to
  /// the login, which can still take it.
  Future<void> openForVisitor() async {
    final claim = _pending;
    if (claim == null) return;
    _opened = true;
    await _tasteCard.bring(
      () async => _preview ?? await _read(claim),
      onRead: (_) => _own = true,
      onUnread: (error) {
        _opened = false;
        _host.router.pop();
        if (!_isRefused(error)) _host.router.push(AppRoute.appLogin);
      },
    );
  }

  Future<void> _receiveInstallReferrer() async {
    final read = _gateways.installReferrer;
    if (read == null) return;
    try {
      final referrer = await read();
      if (referrer == null || !_host.mounted) return;
      if (_receivedCard) {
        _gateways.analytics.event('android_referrer_skipped');
        return;
      }
      final claim = TasteCardClaimLink.parseInstallReferrer(referrer);
      _gateways.analytics.event(
        claim != null
            ? 'android_referrer_valid'
            : _unlinkedReferrerEvent(referrer),
      );
      if (claim != null) {
        unawaited(receive(claim));
      } else if (referrer.isNotEmpty) {
        onOtherReferrer?.call(referrer);
      }
    } catch (_) {
      _gateways.analytics.event('android_referrer_error');
    }
  }

  // Only fixed event names leave the app, never a referrer or a ticket.
  static String _unlinkedReferrerEvent(String referrer) {
    if (referrer.isEmpty) return 'android_referrer_empty';
    try {
      final fields = Uri.splitQueryString(referrer);
      if (fields.containsKey('t') ||
          (fields.containsKey('s') && fields.containsKey('r'))) {
        return 'android_referrer_incomplete';
      }
      if (fields['utm_source']?.toLowerCase() == 'meta' &&
          fields['utm_medium']?.toLowerCase() == 'paid') {
        return 'android_referrer_meta_paid';
      }
    } on FormatException {
      return 'android_referrer_invalid';
    } on ArgumentError {
      return 'android_referrer_invalid';
    }
    return 'android_referrer_other';
  }

  Future<void> _receiveInstallClipboard() async {
    final read = _gateways.installClipboard;
    if (read == null) return;
    try {
      final text = await read();
      if (text == null || text.isEmpty || !_host.mounted) return;
      if (_receivedCard) {
        _gateways.analytics.event('ios_clip_link_skipped');
        return;
      }
      final result = TasteCardClaimLink.inspectClipboard(
        text,
        baseUrl: AppConfig.claimLinkBaseUrl,
      );
      _gateways.analytics.event(switch (result.status) {
        ClipboardLinkStatus.valid => 'ios_clip_link_valid',
        ClipboardLinkStatus.missingFragment => 'ios_clip_link_no_fragment',
        ClipboardLinkStatus.invalidTicket => 'ios_clip_link_invalid',
        ClipboardLinkStatus.other => 'ios_clip_link_other',
      });
      if (result.claim case final claim?) {
        unawaited(receive(claim));
      } else {
        onOtherText?.call(text);
      }
    } catch (_) {
      // Without the clipboard the card simply stays on the web.
    }
  }

  void receiveLink(Uri uri) {
    final claim = TasteCardClaimLink.parse(
      uri,
      baseUrl: AppConfig.claimLinkBaseUrl,
    );
    if (claim != null) {
      unawaited(receive(claim));
    } else {
      onOtherLink?.call(uri);
    }
  }

  /// Keeps the card a visitor just made in the app, for the account that
  /// signs in next, now or on a later launch.
  void keepOwn(TasteCardResult card) {
    final ticket = card.pendingConversion;
    if (ticket == null) return;
    _receivedCard = true;
    _pendingFromWeb = false;
    _webCard = null;
    _own = true;
    _opened = false;
    _pending = ticket;
    _preview = card;
    final link = TasteCardClaimLink.build(AppConfig.claimLinkBaseUrl, ticket);
    unawaited(storage?.save(link.toString()));
  }

  /// A ticket while the app is open and signed in is claimed at once;
  /// before that it waits for the sign-in.
  Future<void> receive(
    TasteCardPendingConversion claim, {
    bool restoring = false,
    bool restoredWeb = false,
  }) async {
    if (!_host.mounted) return;
    _receivedCard = true;
    // The same tap can arrive again through the install clipboard or a link.
    if (_claiming?.resultId == claim.resultId &&
        _claiming?.conversionToken == claim.conversionToken) {
      return;
    }
    // Tapped again while its card is on screen, it changes nothing.
    if (hasOpened &&
        _pending?.resultId == claim.resultId &&
        _pending?.conversionToken == claim.conversionToken) {
      return;
    }
    final openedAnother = hasOpened;
    _pendingFromWeb = !restoring || restoredWeb;
    _webCard = _pendingFromWeb ? claim : null;
    _pending = claim;
    _own = false;
    _opened = false;
    _reading = null;
    if (_preview != null) _host.refresh(() => _preview = null);
    if (!restoring) recordHandoff(claim, arrived: true);
    final signedIn = _gateways.tasteCard?.isAuthenticated ?? false;
    final route = _host.router.currentRoute;
    final waitingForLogin =
        !signedIn ||
        route == AppRoute.appLoading ||
        route == AppRoute.appLogin ||
        route == AppRoute.profileSetup;
    if (!waitingForLogin && mayOpen != null) {
      final open = await mayOpen!();
      if (!_host.mounted || !identical(_pending, claim)) return;
      if (!open) {
        _pending = null;
        if (restoring) unawaited(storage?.save(null));
        return;
      }
    }
    // A signed-in user can also lose the app during a slow save.
    if (!restoring && storage != null) {
      final link = TasteCardClaimLink.build(AppConfig.claimLinkBaseUrl, claim);
      // Internal storage only. Native visitor cards use the same ticket format.
      unawaited(
        storage!.save(link.replace(queryParameters: {'web': '1'}).toString()),
      );
    }
    if (waitingForLogin) {
      if (!signedIn || route == AppRoute.appLogin) _read(claim).ignore();
      if (!signedIn && !_gateways.isWeb) _showWaiting(openedAnother);
      _endStartupRead();
      return;
    }
    final current = _host.router.currentRoute;
    if (current != AppRoute.onboardingResult) {
      _host.router.push(AppRoute.onboardingResult);
    }
    await claimPending();
  }

  /// Tells a visitor of the card that just came: the first page says it
  /// knows them. Over a record being answered the login shows it.
  void _showWaiting(bool openedAnother) {
    final router = _host.router;
    switch (router.currentRoute) {
      case AppRoute.appLoading || AppRoute.appLogin:
        break;
      case AppRoute.onboardingWelcome:
        _host.refresh(() {});
      case AppRoute.onboardingResult when openedAnother:
        router.replaceRoot(AppRoute.onboardingWelcome);
      case _:
        router.push(AppRoute.appLogin);
    }
  }

  /// Claims the waiting ticket for the signed-in account. True when a
  /// ticket was there, whether or not the card came back; the result
  /// route then shows the card or the retry.
  Future<bool> claimPending() async {
    final claim = _pending;
    if (claim == null) return false;
    _pending = null;
    _claiming = claim;
    await _tasteCard.claim(
      claim,
      fromWeb: _pendingFromWeb,
      onResolved: () {
        if (_pending == null) unawaited(storage?.save(null));
      },
    );
    if (identical(_claiming, claim)) {
      _claiming = null;
      if (_pending == null) _preview = null;
    }
    return true;
  }

  void resetAfterSignOut() {
    _receivedCard = true;
    _pendingFromWeb = false;
    _webCard = null;
    _claiming = null;
    _preview = null;
    _reading = null;
    unawaited(storage?.save(null));
    _pending = null;
    _own = false;
    _opened = false;
  }
}
