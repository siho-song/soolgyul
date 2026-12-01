import '../../../core/errors/connection_failure.dart';
import 'dart:collection';
import 'dart:typed_data';

import '../../../core/contract/api.g.dart';
import 'catalog_drink.dart';

export '../../../core/contract/api.g.dart'
    show LabelFindState, LabelLine, PhotoLine, PhotoList;

/// One page a search answered: the drinks, the line to show with them and
/// whether another page follows, all as the server said.
class CatalogMatches extends UnmodifiableListView<CatalogDrink> {
  CatalogMatches(super.source, {this.note, this.hasMore = false});

  /// That the catalog does not carry the drink, or that the drinks are
  /// only like what was typed; null for nothing to say.
  final String? note;
  final bool hasMore;
}

abstract interface class CatalogSearchGateway {
  /// [offset] skips the matches already shown, for the next page.
  Future<CatalogMatches> search(String query, {int offset = 0});

  /// The drink a photo of a bottle shows, from the [lines] the phone read
  /// off it ([cut] when they are of one bottle cut out of a photo of
  /// several). With [photo], the bottle as a JPEG, the server also has a
  /// model check its answer; the photo is kept nowhere.
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
  });

  /// The 자주 찾는 술 listed before anything is typed, as the server
  /// chooses them for the caller; [forEveryone] asks for the one list the
  /// first record's search shows whoever opens it.
  Future<List<CatalogDrink>> suggestedDrinks({bool forEveryone = false});
}

/// What the server made of a label photo: how sure it is of the first of
/// [drinks], and the label's lines it searched them by.
class LabelDrinks {
  const LabelDrinks({
    required this.state,
    this.drinks = const <CatalogDrink>[],
    this.queries = const <String>[],
    this.backSide = false,
  });

  static const LabelDrinks nothing = LabelDrinks(state: LabelFindState.none);

  final LabelFindState state;

  /// Likeliest first; empty when the label names no drink.
  final List<CatalogDrink> drinks;

  /// Empty when the label held nothing to search with.
  final List<String> queries;

  /// A back label that names no drink the catalog knows.
  final bool backSide;

  /// The first drink is the one: listed without asking.
  bool get sure => state == LabelFindState.sure;

  /// The label names a brand and not which bottle of it.
  bool get tied => state == LabelFindState.brand;
}

/// What a photo of a list of drinks names: the catalog drinks, in the
/// order printed, and the names the catalog holds no sure drink for.
class PhotoDrinks {
  const PhotoDrinks({required this.found, required this.missed});

  final List<CatalogDrink> found;
  final List<String> missed;
}

/// A catalog that can also be given the lines read off a photo of a list
/// of drinks and asked which drinks it names: its server has a model list
/// them and pick among the catalog's candidates. Only the lines are sent,
/// never the photo.
abstract interface class PhotoDrinksSearch {
  /// Throws [PhotoDrinksException] when the server gave no answer.
  Future<PhotoDrinks> drinksOnPhoto(List<PhotoLine> lines, PhotoList list);
}

/// The server did not answer: nobody is signed in, the call failed, or it
/// took too long.
class PhotoDrinksException implements Exception {
  const PhotoDrinksException();
}

class CatalogSearchException implements Exception, RewordedFailure {
  const CatalogSearchException({this.cause});

  /// What the search failed with.
  @override
  final Object? cause;
}
