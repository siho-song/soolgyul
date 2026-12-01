import '../../catalog/data/catalog_drink.dart';

/// One page of the bottles the reader saved, newest first, and how many
/// there are in all.
class SavedDrinksPage {
  const SavedDrinksPage({required this.drinks, required this.total});
  final List<CatalogDrink> drinks;
  final int total;
}

/// 저장한 술: the bottles a member keeps from the fit page to come back to.
abstract interface class SavedDrinksGateway {
  Future<SavedDrinksPage> fetch({int offset = 0});

  Future<bool> isSaved(String drinkId);

  /// The server keeps the verdict the fit page shows for it now beside it.
  Future<void> save(String drinkId);

  Future<void> unsave(String drinkId);
}
