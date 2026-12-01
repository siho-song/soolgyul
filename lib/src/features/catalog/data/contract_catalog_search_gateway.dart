import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/contract/api.g.dart';
import '../../../core/errors/error_report.dart';
import 'catalog_drink.dart';
import 'catalog_search_gateway.dart';

/// The catalog through the contract's operations: every drink comes as the
/// contract's Drink, and what to say about a search and whether more pages
/// follow come from the server.
class ContractCatalogSearchGateway
    implements CatalogSearchGateway, PhotoDrinksSearch {
  ContractCatalogSearchGateway(this._api);

  final SoolgyulApi _api;

  /// How long a photo's drinks may take. A cart answers in three to five
  /// seconds, a long menu in up to fifteen.
  static const Duration _photoDrinksWait = Duration(seconds: 30);

  /// How long a label may take. The server gives its model's check of the
  /// bottle's photo twelve seconds, after a search of a second or two.
  static const Duration _labelWait = Duration(seconds: 30);

  CatalogDrink _drink(Drink drink) => CatalogDrink.of(drink, _api);

  @override
  Future<CatalogMatches> search(String query, {int offset = 0}) async {
    final words = query.trim();
    if (words.isEmpty) return CatalogMatches(const <CatalogDrink>[]);
    try {
      final answer = await _api.searchCatalog(
        query: words,
        offset: offset < 0 ? 0 : offset,
      );
      return CatalogMatches(
        [for (final drink in answer.drinks) _drink(drink)],
        note: answer.note,
        hasMore: answer.hasMore,
      );
    } catch (error, stack) {
      _failed(error, stack);
    }
  }

  @override
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
  }) async {
    try {
      final answer = await _api
          .findLabelDrinks(
            lines: lines
                .take(SoolgyulApi.findLabelDrinksLinesMaxItems)
                .toList(growable: false),
            cut: cut,
            photo: photo == null ? null : base64Encode(photo),
          )
          .timeout(_labelWait);
      return LabelDrinks(
        state: answer.state,
        drinks: [for (final drink in answer.drinks) _drink(drink)],
        queries: answer.queries,
        backSide: answer.backSide,
      );
    } on TimeoutException catch (error) {
      throw CatalogSearchException(cause: error);
    } catch (error, stack) {
      _failed(error, stack);
    }
  }

  @override
  Future<List<CatalogDrink>> suggestedDrinks({bool forEveryone = false}) async {
    try {
      final drinks = await _api.getSuggestedDrinks(forEveryone: forEveryone);
      return [for (final drink in drinks) _drink(drink)];
    } catch (error, stack) {
      _failed(error, stack);
    }
  }

  @override
  Future<PhotoDrinks> drinksOnPhoto(
    List<PhotoLine> lines,
    PhotoList list,
  ) async {
    if (lines.isEmpty) throw const PhotoDrinksException();
    try {
      final answer = await _api
          .findDrinksOnPhoto(
            kind: list,
            lines: <PhotoLine>[
              for (final line in lines.take(
                SoolgyulApi.findDrinksOnPhotoLinesMaxItems,
              ))
                PhotoLine(
                  text: line.text.length > PhotoLine.textMaxLength
                      ? line.text.substring(0, PhotoLine.textMaxLength)
                      : line.text,
                  left: line.left.clamp(PhotoLine.leftMin, PhotoLine.leftMax),
                  top: line.top.clamp(PhotoLine.topMin, PhotoLine.topMax),
                ),
            ],
          )
          .timeout(_photoDrinksWait);
      return PhotoDrinks(
        found: [for (final drink in answer.found) _drink(drink)],
        missed: answer.missed,
      );
    } catch (error, stack) {
      // A refusal, a slow answer or a phone without a network is ordinary.
      if (error is! ApiFailure && error is! TimeoutException) {
        reportError(error, stack, where: 'photo drinks');
      }
      throw const PhotoDrinksException();
    }
  }

  /// A refusal from the server is ordinary; anything else (no network, an
  /// answer of another shape) is reported.
  static Never _failed(Object error, StackTrace stack) {
    if (error is! ApiFailure) {
      reportError(error, stack, where: 'catalog search');
    }
    throw CatalogSearchException(cause: error);
  }
}
