import '../../../core/contract/api.g.dart';

abstract interface class MarketingConsentGateway {
  Future<bool> load();
  Future<bool> save(bool accepted);
}

/// The marketing agreement through the contract's getMyMarketingConsent and
/// setMyMarketingConsent.
class ContractMarketingConsentGateway implements MarketingConsentGateway {
  ContractMarketingConsentGateway(this._api);
  final SoolgyulApi _api;

  @override
  Future<bool> load() => _api.getMyMarketingConsent();
  @override
  Future<bool> save(bool accepted) =>
      _api.setMyMarketingConsent(accepted: accepted);
}
