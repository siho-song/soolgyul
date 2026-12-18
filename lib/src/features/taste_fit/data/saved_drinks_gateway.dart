/// 내 술 저장고: the bottles a member keeps from the fit page to come back to.
abstract interface class SavedDrinksGateway {
  Future<bool> isSaved(String drinkId);

  /// The server keeps the verdict the fit page shows for it now beside it.
  Future<void> save(String drinkId);

  Future<void> unsave(String drinkId);
}
