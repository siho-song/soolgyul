import 'package:flutter/foundation.dart';

import '../../../core/catalog/drink_type.dart';

import 'catalog_drink.dart';
import 'catalog_search_gateway.dart';

/// Whose 자주 찾는 술 a search page lists: the one list the first record's
/// search shows whoever opens it, or the member's own, which the server
/// chooses for them. [member] is what the member's list is asked for
/// again on (their gender, which can arrive after a page opens).
@immutable
class SuggestedDrinksFor {
  const SuggestedDrinksFor.everyone() : forEveryone = true, member = null;
  const SuggestedDrinksFor.member(this.member) : forEveryone = false;

  final bool forEveryone;
  final Object? member;

  @override
  bool operator ==(Object other) =>
      other is SuggestedDrinksFor &&
      other.forEveryone == forEveryone &&
      other.member == member;

  @override
  int get hashCode => Object.hash(forEveryone, member);
}

/// The 자주 찾는 술 under each search field before anything is typed, asked
/// for once per app session for each [SuggestedDrinksFor] and 주종 (null for
/// the list across every 주종). The app calls [load] as soon as it knows
/// whose list to show, so the list is ready the moment a search page opens.
abstract final class SuggestedDrinks {
  static final Map<_ListKey, List<CatalogDrink>> _loaded =
      <_ListKey, List<CatalogDrink>>{};
  static final Map<_ListKey, Future<List<CatalogDrink>>> _pending =
      <_ListKey, Future<List<CatalogDrink>>>{};

  /// The list when it was already loaded, else `null`.
  static List<CatalogDrink>? cached(
    SuggestedDrinksFor whose, {
    DrinkType? kind,
  }) => _loaded[(whose, kind)];

  /// The list for [whose] of [kind]; empty when it could not be loaded,
  /// which is tried again on the next load.
  static Future<List<CatalogDrink>> load(
    CatalogSearchGateway gateway,
    SuggestedDrinksFor whose, {
    DrinkType? kind,
  }) {
    final key = (whose, kind);
    if (_loaded[key] case final drinks?) return Future.value(drinks);
    return _pending[key] ??= _fetch(gateway, key);
  }

  static Future<List<CatalogDrink>> _fetch(
    CatalogSearchGateway gateway,
    _ListKey key,
  ) async {
    final (whose, kind) = key;
    try {
      final drinks = List<CatalogDrink>.unmodifiable(
        await gateway.suggestedDrinks(
          forEveryone: whose.forEveryone,
          kind: kind,
        ),
      );
      _loaded[key] = drinks;
      return drinks;
    } catch (_) {
      // A failed list is left out now and asked for on the next load.
      return const <CatalogDrink>[];
    } finally {
      _pending.remove(key);
    }
  }

  @visibleForTesting
  static void clear() {
    _loaded.clear();
    _pending.clear();
  }
}

typedef _ListKey = (SuggestedDrinksFor, DrinkType?);
