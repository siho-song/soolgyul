import 'dart:typed_data';

import '../../../core/catalog/drink_type.dart';
import 'catalog_drink.dart';
import 'catalog_search_gateway.dart';

/// Keeps the answers of the latest searches for a few minutes. Typing a
/// name again, deleting back to an earlier spelling or returning to a page
/// already shown then asks the server nothing. The catalog changes by a
/// sync a few times a week, so an answer ten minutes old is as good as a
/// fresh one. A failed search is not kept.
class RememberedCatalogSearch implements CatalogSearchGateway {
  RememberedCatalogSearch(
    this._inner, {
    this.keptFor = const Duration(minutes: 10),
    this.capacity = 60,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final CatalogSearchGateway _inner;
  final Duration keptFor;

  /// How many answers are kept; the one asked for longest ago goes first.
  final int capacity;
  final DateTime Function() _now;

  /// In the order they were last asked for.
  final Map<String, ({DateTime at, CatalogMatches drinks})> _answers =
      <String, ({DateTime at, CatalogMatches drinks})>{};

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async {
    final key = '${query.trim()}\n$offset\n${kind?.key}';
    final kept = _answers.remove(key);
    if (kept != null && _now().difference(kept.at) < keptFor) {
      _answers[key] = kept;
      return kept.drinks;
    }
    final drinks = await _inner.search(query, offset: offset, kind: kind);
    _answers[key] = (at: _now(), drinks: drinks);
    if (_answers.length > capacity) _answers.remove(_answers.keys.first);
    return drinks;
  }

  /// Passed through: a label is read once.
  @override
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  }) => _inner.findLabelDrinks(
    lines,
    cut: cut,
    photo: photo,
    photoVector: photoVector,
    scanPhoto: scanPhoto,
  );

  /// Passed through: [SuggestedDrinks] keeps them.
  @override
  Future<List<CatalogDrink>> suggestedDrinks({
    bool forEveryone = false,
    DrinkType? kind,
  }) => _inner.suggestedDrinks(forEveryone: forEveryone, kind: kind);

  /// Passed through: a wine is confirmed once.
  @override
  Future<DrinkFacts> drinkFacts(String drinkId) => _inner.drinkFacts(drinkId);
}
