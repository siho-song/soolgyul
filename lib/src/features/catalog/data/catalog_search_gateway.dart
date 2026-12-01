import '../../../core/errors/connection_failure.dart';
import 'dart:collection';
import 'dart:typed_data';

import '../../../core/contract/api.g.dart';
import 'catalog_drink.dart';

export '../../../core/contract/api.g.dart' show PhotoLine, PhotoList;

/// How many drinks the label search answers for one line at most; the
/// label match weighs a line's drinks by their place among them.
const int catalogSearchPageSize = 20;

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

  /// The drinks each of [lines] (read off a label photo) names, line by
  /// line, from a single call; a name read a letter or two wrong is found
  /// too. At most eight lines.
  Future<List<List<CatalogDrink>>> searchLabelLines(List<String> lines);

  /// The 자주 찾는 술 listed before anything is typed, as the server
  /// chooses them for the caller; [forEveryone] asks for the one list the
  /// first record's search shows whoever opens it.
  Future<List<CatalogDrink>> suggestedDrinks({bool forEveryone = false});
}

/// A catalog that also answers the words a label photo was read into with
/// the drinks whose name words look like them, for the label match to rank.
abstract interface class LabelWordSearch {
  /// The most look-alike drinks one answer holds.
  static const int mostFound = 300;

  /// The drinks one of whose name words looks like one of [words], most
  /// found first and at most [most] of them, and the drinks of [alsoIds]
  /// whatever their words. Empty from a server that does not have this
  /// search yet.
  Future<List<LabelCandidate>> searchByLabelWords(
    List<String> words, {
    List<String> alsoIds = const <String>[],
    int most = mostFound,
  });
}

/// A drink the label word search answered, with the rarity of each word of
/// its names (how much reading it says) and how much the words read found
/// of it.
class LabelCandidate {
  const LabelCandidate({
    required this.drink,
    required this.kind,
    required this.nameRarity,
    required this.found,
  });

  final CatalogDrink drink;

  /// The catalog's kind of drink ('wine', 'whisky', 'sake',
  /// 'korean_traditional').
  final String kind;
  final Map<String, double> nameRarity;
  final double found;
}

/// A catalog that can also be shown the photo of one bottle and asked
/// which of the label's candidates it is: its server has a model read the
/// label itself, and the photo is kept nowhere.
abstract interface class LabelPhotoJudge {
  /// The most candidates one photo is judged against.
  static const int maxCandidates = 10;

  /// The drink among [candidateIds], likeliest first, that [photo] (a JPEG
  /// of the bottle) shows, or `null` when the server is sure of none of
  /// them. [appSure] says the label match is sure of the first. Throws
  /// [LabelPhotoJudgeException] when the server gave no answer.
  Future<String?> pickByPhoto(
    Uint8List photo,
    List<String> candidateIds, {
    required bool appSure,
  });
}

/// The server did not judge the photo: nobody is signed in, the call
/// failed, or it took too long. The label match's own answer stands.
class LabelPhotoJudgeException implements Exception {
  const LabelPhotoJudgeException();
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
