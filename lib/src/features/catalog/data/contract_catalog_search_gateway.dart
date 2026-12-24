import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/catalog/drink_type.dart';
import '../../../core/contract/api.g.dart';
import '../../../core/errors/error_report.dart';
import 'catalog_drink.dart';
import 'catalog_search_gateway.dart';

/// The catalog through the contract's operations: every drink comes as the
/// contract's Drink, and what to say about a search and whether more pages
/// follow come from the server.
class ContractCatalogSearchGateway implements CatalogSearchGateway {
  ContractCatalogSearchGateway(this._api);

  final SoolgyulApi _api;

  /// How long a label may take. The server gives its model's check of the
  /// bottle's photo twelve seconds, after a search of a second or two.
  static const Duration _labelWait = Duration(seconds: 30);

  CatalogDrink _drink(Drink drink) => CatalogDrink.of(drink, _api);

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) async {
    final words = query.trim();
    if (words.isEmpty) return CatalogMatches(const <CatalogDrink>[]);
    try {
      final answer = await _api.searchCatalog(
        query: words,
        offset: offset < 0 ? 0 : offset,
        kind: kind?.key,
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
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  }) async {
    Future<LabelFindAnswer> ask(ScanPhoto? scanPhoto) => _api
        .findLabelDrinks(
          lines: lines
              .take(SoolgyulApi.findLabelDrinksLinesMaxItems)
              .toList(growable: false),
          cut: cut,
          photo: photo == null ? null : base64Encode(photo),
          photoVector: photoVector,
          scanPhoto: scanPhoto,
        )
        .timeout(_labelWait);
    try {
      LabelFindAnswer answer;
      try {
        answer = await ask(scanPhoto);
      } on ApiFailure catch (failure) {
        if (scanPhoto == null ||
            lines.isEmpty ||
            failure.code != 'json_body_too_large') {
          rethrow;
        }
        answer = await ask(null);
      }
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
  Future<List<CatalogDrink>> suggestedDrinks({
    bool forEveryone = false,
    DrinkType? kind,
  }) async {
    try {
      final drinks = await _api.getSuggestedDrinks(
        forEveryone: forEveryone,
        kind: kind?.key,
      );
      return [for (final drink in drinks) _drink(drink)];
    } catch (error, stack) {
      _failed(error, stack);
    }
  }

  @override
  Future<DrinkFacts> drinkFacts(String drinkId) async {
    try {
      return await _api.getDrinkFacts(drinkId: drinkId);
    } catch (error, stack) {
      _failed(error, stack);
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
