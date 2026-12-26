import '../../../core/contract/api.g.dart';

export '../../../core/contract/api.g.dart'
    show
        KindTaste,
        MyTaste,
        TasteAroma,
        TasteBand,
        TasteMoment,
        TasteProfile,
        TasteRange;

/// What the member's records say of their taste, by 주종.
abstract interface class MyTasteGateway {
  Future<MyTaste> load();

  /// Where the photo a moment names is read; null for null.
  String? photoUrl(String? reference);
}

class ContractMyTasteGateway implements MyTasteGateway {
  ContractMyTasteGateway(this._api);
  final SoolgyulApi _api;

  @override
  Future<MyTaste> load() => _api.getMyTaste();

  @override
  String? photoUrl(String? reference) => _api.url(reference);
}
