import 'dart:async';

import '../../config/app_config.dart';
import '../../features/taste_card/data/claim_link.dart';
import '../../features/taste_card/data/taste_card_result.dart';
import '../../navigation/app_route.dart';
import 'app_gateways.dart';
import 'flow_host.dart';
import 'taste_card_coordinator.dart';
import '../../core/errors/error_report.dart';

/// Opens a web card from a link, a Play install referrer or the clipboard
/// on a fresh iPhone install. The ticket waits for sign-in if needed.
class ClaimCoordinator {
  ClaimCoordinator(
    this._host,
    this._gateways,
    this._tasteCard, {
    this.mayOpen,
    this.onOtherLink,
    this.onOtherReferrer,
    this.onOtherText,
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

  /// The clipboard of a fresh iPhone install, read once, when it holds no
  /// card: a shared bottle's link may be there instead.
  final void Function(String text)? onOtherText;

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
    unawaited(_receiveInstallClipboard());
  }

  void dispose() {
    unawaited(_links?.cancel());
  }

  Future<void> _receiveInstallReferrer() async {
    final read = _gateways.installReferrer;
    if (read == null) return;
    try {
      final referrer = await read();
      final claim = TasteCardClaimLink.parseInstallReferrer(referrer);
      if (claim != null) {
        unawaited(receive(claim));
      } else if (referrer != null && referrer.isNotEmpty) {
        onOtherReferrer?.call(referrer);
      }
    } catch (_) {
      // Without the referrer the card simply stays on the web.
    }
  }

  Future<void> _receiveInstallClipboard() async {
    final read = _gateways.installClipboard;
    if (read == null) return;
    try {
      final text = await read();
      final claim = TasteCardClaimLink.find(
        text,
        baseUrl: AppConfig.claimLinkBaseUrl,
      );
      if (claim != null) {
        unawaited(receive(claim));
      } else if (text != null && text.isNotEmpty) {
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

  /// A ticket while the app is open and signed in is claimed at once;
  /// before that it waits for the sign-in.
  Future<void> receive(TasteCardPendingConversion claim) async {
    _pending = claim;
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
      if (!identical(_pending, claim)) return;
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
    await claimPending();
  }

  /// Claims the waiting ticket for the signed-in account. True when a
  /// ticket was there, whether or not the card came back; the result
  /// route then shows the card or the retry.
  Future<bool> claimPending() async {
    final claim = _pending;
    if (claim == null) return false;
    _pending = null;
    await _tasteCard.claim(claim);
    return true;
  }

  void resetAfterSignOut() {
    _pending = null;
  }
}
