import 'dart:typed_data';

import 'catalog_drink.dart';
import 'catalog_search_gateway.dart';

/// Keeps the answers of the latest searches for a few minutes. Typing a
/// name again, deleting back to an earlier spelling or returning to a page
/// already shown then asks the server nothing. The catalog changes by a
/// sync a few times a week, so an answer ten minutes old is as good as a
/// fresh one. A failed search is not kept.
class RememberedCatalogSearch
    implements
        CatalogSearchGateway,
        LabelWordSearch,
        LabelPhotoJudge,
        PhotoDrinksSearch {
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
  Future<CatalogMatches> search(String query, {int offset = 0}) async {
    final key = '${query.trim()}\n$offset';
    final kept = _answers.remove(key);
    if (kept != null && _now().difference(kept.at) < keptFor) {
      _answers[key] = kept;
      return kept.drinks;
    }
    final drinks = await _inner.search(query, offset: offset);
    _answers[key] = (at: _now(), drinks: drinks);
    if (_answers.length > capacity) _answers.remove(_answers.keys.first);
    return drinks;
  }

  /// Passed through: the callers of this keep their own answers.
  @override
  Future<List<List<CatalogDrink>>> searchLabelLines(List<String> lines) =>
      _inner.searchLabelLines(lines);

  /// Passed through: [SuggestedDrinks] keeps them.
  @override
  Future<List<CatalogDrink>> suggestedDrinks({bool forEveryone = false}) =>
      _inner.suggestedDrinks(forEveryone: forEveryone);

  /// Passed through, and empty when the inner catalog has no word search.
  @override
  Future<List<LabelCandidate>> searchByLabelWords(
    List<String> words, {
    List<String> alsoIds = const <String>[],
    int most = LabelWordSearch.mostFound,
  }) async {
    if (_inner case final LabelWordSearch inner) {
      return inner.searchByLabelWords(words, alsoIds: alsoIds, most: most);
    }
    return const <LabelCandidate>[];
  }

  /// Passed through, and no answer when the inner catalog has no judge.
  @override
  Future<String?> pickByPhoto(
    Uint8List photo,
    List<String> candidateIds, {
    required bool appSure,
  }) async {
    if (_inner case final LabelPhotoJudge inner) {
      return inner.pickByPhoto(photo, candidateIds, appSure: appSure);
    }
    throw const LabelPhotoJudgeException();
  }

  /// Passed through, and no answer when the inner catalog cannot be asked.
  @override
  Future<PhotoDrinks> drinksOnPhoto(
    List<PhotoLine> lines,
    PhotoList list,
  ) async {
    if (_inner case final PhotoDrinksSearch inner) {
      return inner.drinksOnPhoto(lines, list);
    }
    throw const PhotoDrinksException();
  }
}
