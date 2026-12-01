import '../../../core/contract/api.g.dart';
import '../../catalog/data/catalog_drink.dart';
import 'fit_judgments.dart';
import 'saved_drinks_gateway.dart';

/// 저장한 술 and 최근 스캔한 술 through the contract: every drink comes as
/// the contract's Drink, and which drinks a judgment keeps and the verdict
/// kept with a saved drink are the server's.
class ContractSavedDrinksGateway implements SavedDrinksGateway, FitJudgments {
  const ContractSavedDrinksGateway(this._api);
  final SoolgyulApi _api;

  @override
  Future<SavedDrinksPage> fetch({int offset = 0}) async {
    final page = await _api.getMySavedDrinks(offset: offset);
    return SavedDrinksPage(
      total: page.total,
      drinks: [for (final drink in page.drinks) CatalogDrink.of(drink, _api)],
    );
  }

  @override
  Future<bool> isSaved(String drinkId) => _api.isMyDrinkSaved(drinkId: drinkId);

  @override
  Future<void> save(String drinkId) => _api.saveMyDrink(drinkId: drinkId);

  @override
  Future<void> unsave(String drinkId) => _api.unsaveMyDrink(drinkId: drinkId);

  @override
  Future<FitJudgmentsPage> judgments({
    FitJudgmentSource? source,
    int offset = 0,
    int limit = 20,
  }) async {
    final page = await _api.getMyFitJudgments(
      source: source,
      offset: offset,
      limit: limit,
    );
    return FitJudgmentsPage(
      total: page.total,
      judgments: [
        for (final judgment in page.judgments)
          FitJudgment(
            id: judgment.id,
            source: judgment.source,
            judgedAt: judgment.judgedAt.toLocal(),
            drinks: [
              for (final drink in judgment.drinks) CatalogDrink.of(drink, _api),
            ],
          ),
      ],
    );
  }

  @override
  Future<String?> keepJudgment(
    FitJudgmentSource source,
    List<String> drinkIds, {
    String? judgmentId,
  }) => _api.keepMyFitJudgment(
    source: source,
    drinkIds: drinkIds,
    judgmentId: judgmentId,
  );

  @override
  Future<void> deleteJudgments(List<String> judgmentIds) =>
      _api.deleteMyFitJudgments(judgmentIds: judgmentIds);

  @override
  Future<void> clearJudgments() => _api.clearMyFitJudgments();
}
