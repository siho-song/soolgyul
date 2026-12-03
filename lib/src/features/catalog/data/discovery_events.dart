import 'dart:async';

import '../../../core/contract/api.g.dart';

export '../../../core/contract/api.g.dart'
    show DiscoveryEvent, DiscoverySurface;

abstract interface class DiscoveryEventGateway {
  /// Sends one event in the background and never fails: the events are a
  /// signal nobody waits for, so a lost one is dropped. The misses tell the
  /// catalog what to add; the picks, matches and views count interest by
  /// drink.
  void record(
    DiscoveryEvent event,
    DiscoverySurface surface, {
    String? drinkId,
    String? query,
  });
}

/// The events through the contract's recordDiscoveryEvent.
class ContractDiscoveryEventGateway implements DiscoveryEventGateway {
  const ContractDiscoveryEventGateway(this._api);

  final SoolgyulApi _api;

  @override
  void record(
    DiscoveryEvent event,
    DiscoverySurface surface, {
    String? drinkId,
    String? query,
  }) {
    unawaited(
      Future<void>(() async {
        try {
          await _api.recordDiscoveryEvent(
            eventKind: event,
            eventSurface: surface,
            targetAlcoholItemId: drinkId,
            eventQuery: query,
          );
        } catch (_) {
          // Dropped; see [DiscoveryEventGateway.record].
        }
      }),
    );
  }
}
