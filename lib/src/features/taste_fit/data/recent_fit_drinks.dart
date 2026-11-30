import '../../catalog/data/catalog_drink.dart';

/// 최근 찾은 술: the bottles whose fit page the member opened, kept on the
/// account (the last twenty), so the home leads back to them. The saved
/// drinks gateway carries it too, as one more list of the member's bottles.
abstract interface class RecentFitDrinks {
  /// The newest first, at most [limit].
  Future<List<CatalogDrink>> recentFitDrinks({int limit = 10});

  /// The fit page of [drinkId] was opened: it goes on top of the list.
  Future<void> noteFitView(String drinkId);

  Future<void> clearRecentFitDrinks();
}
