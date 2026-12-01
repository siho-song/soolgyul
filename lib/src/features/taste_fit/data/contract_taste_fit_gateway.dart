import '../../../core/contract/api.g.dart';
import 'taste_fit_gateway.dart';
import 'taste_fit_verdict.dart';

/// The fit check through the contract's judgeTasteFit: the whole list in
/// one call, every verdict with where a list puts it and whether it shows.
class ContractTasteFitGateway implements TasteFitGateway {
  const ContractTasteFitGateway(this._api);

  final SoolgyulApi _api;

  @override
  Future<TasteFitResponse> judge(List<String> productIds) async {
    try {
      return TasteFitResponse.of(
        await _api.judgeTasteFit(drinkIds: productIds),
      );
    } on ApiFailure catch (failure) {
      throw TasteFitGatewayException(code: failure.code);
    } catch (error) {
      throw TasteFitGatewayException(cause: error);
    }
  }
}
