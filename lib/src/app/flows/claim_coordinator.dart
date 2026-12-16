import 'dart:async';

import '../../config/app_config.dart';
import '../../features/taste_card/data/claim_link.dart';
import '../../features/taste_card/data/taste_card_result.dart';
import '../../navigation/app_route.dart';
import 'app_gateways.dart';
import 'flow_host.dart';
import 'taste_card_coordinator.dart';
import '../../core/errors/error_report.dart';

/// Brings a card made on the web into the app. The ticket arrives as a
/// link opened in the app or, on a fresh Android install, as the Play
/// install referrer. A signed-in account claims it at once; otherwise the
/// ticket waits for the sign-in and is claimed on the way to home.
class ClaimCoordinator {
  ClaimCoordinator(
    this._host,
    this._gateways,
    this._tasteCard, {
    this.mayOpen,
    this.onOtherLink,
    this.onOtherReferrer,
  });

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

  TasteCardPendingConversion? _pending;
  StreamSubscription<Uri>? _links;

  bool get hasPending => _pending != null;

  void start() {
    final links = _gateways.incomingLinks;
    if (links != null) {
      _links = links.listen(
        receiveLink,
        onError: (Object error, StackTrace stack) =>
            reportError(error, stack, where: 'link'),
      );
    }
    unawaited(_receiveInstallReferrer());
  }

  void dispose() {
    unawaited(_links?.cancel());
  }

  Future<void> _receiveInstallReferrer() async {
    final read = _gateways.installReferrer;
    if (read == null) return;
    try {
      final referrer = await read();
      final ticket = TasteCardClaimLink.parseInstallReferrer(referrer);
      if (ticket != null) {
        unawaited(receive(ticket));
      } else if (referrer != null && referrer.isNotEmpty) {
        onOtherReferrer?.call(referrer);
      }
    } catch (_) {
      // Without the referrer the card simply stays on the web.
    }
  }

  void receiveLink(Uri uri) {
    final ticket = TasteCardClaimLink.parse(
      uri,
      baseUrl: AppConfig.claimLinkBaseUrl,
    );
    if (ticket != null) {
      unawaited(receive(ticket));
    } else {
      onOtherLink?.call(uri);
    }
  }

  /// A ticket while the app is open and signed in is claimed at once;
  /// before that it waits for the sign-in.
  Future<void> receive(TasteCardPendingConversion ticket) async {
    _pending = ticket;
    if (!_host.mounted) return;
    final signedIn = _gateways.tasteCard?.isAuthenticated ?? false;
    final route = _host.router.currentRoute;
    if (!signedIn ||
        route == AppRoute.appLoading ||
        route == AppRoute.appLogin ||
        route == AppRoute.profileSetup) {
      return;
    }
    if (mayOpen case final ask?) {
      final open = await ask();
      if (!identical(_pending, ticket)) return;
      if (!open) {
        _pending = null;
        return;
      }
      if (!_host.mounted) return;
    }
    final current = _host.router.currentRoute;
    if (current != AppRoute.onboardingResult) {
      _host.router.push(AppRoute.onboardingResult);
    }
    unawaited(claimPending());
  }

  /// Claims the waiting ticket for the signed-in account. True when a
  /// ticket was there, whether or not the card came back; the result
  /// route then shows the card or the retry.
  Future<bool> claimPending() async {
    final ticket = _pending;
    if (ticket == null) return false;
    _pending = null;
    await _tasteCard.claim(ticket);
    return true;
  }

  void resetAfterSignOut() {
    _pending = null;
  }
}
