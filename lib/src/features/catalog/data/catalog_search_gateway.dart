import '../../../core/errors/connection_failure.dart';
import 'dart:collection';
import 'dart:typed_data';

import '../../../core/catalog/drink_type.dart';
import '../../../core/contract/api.g.dart';
import 'catalog_drink.dart';

export '../../../core/contract/api.g.dart'
    show DrinkFacts, LabelFindState, LabelLine, PhotoVector, ScanPhoto;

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
  /// [offset] skips the matches already shown, for the next page; [kind]
  /// keeps the matches to that 주종, null to every 주종.
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  });

  /// The drink a photo of a bottle shows, from the [lines] the phone read
  /// off it ([cut] when they are of one bottle cut out of a photo of
  /// several). With [photo], the bottle as a JPEG, the server also has a
  /// model check its answer; with [photoVector] too, the photo as the
  /// phone's picture model read it, the check also takes in the drinks
  /// whose catalog photo looks like the bottle. An optional [scanPhoto] is a separate full image shared for recognition review.
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  });

  /// The 자주 찾는 술 listed before anything is typed, as the server
  /// chooses them for the caller; [forEveryone] asks for the one list the
  /// first record's search shows whoever opens it; [kind] asks for those
  /// of one 주종, null for the list across every 주종.
  Future<List<CatalogDrink>> suggestedDrinks({
    bool forEveryone = false,
    DrinkType? kind,
  });

  /// Who makes the drink and its grapes, to tell the bottle by before it is
  /// recorded; the rest of what it is told by comes with the search.
  Future<DrinkFacts> drinkFacts(String drinkId);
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

class CatalogSearchException implements Exception, RewordedFailure {
  const CatalogSearchException({this.cause});

  /// What the search failed with.
  @override
  final Object? cause;
}
