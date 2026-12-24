import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/catalog/data/suggested_drinks.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';

/// Answers the 자주 찾는 술 the server chose and keeps what each call asked.
class _Catalog implements CatalogSearchGateway {
  final List<bool> calls = <bool>[];
  bool failing = false;

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) => throw StateError('the list is the server choice');

  @override
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  }) => throw StateError('the list is the server choice');

  @override
  Future<DrinkFacts> drinkFacts(String drinkId) =>
      throw StateError('the list is the server choice');

  @override
  Future<List<CatalogDrink>> suggestedDrinks({
    bool forEveryone = false,
    DrinkType? kind,
  }) async {
    calls.add(forEveryone);
    if (failing) throw const CatalogSearchException();
    return <CatalogDrink>[
      CatalogDrink(
        id: forEveryone ? 'everyone' : 'member',
        displayName: '화요 25',
        category: DrinkCategory.koreanTraditional,
      ),
    ];
  }
}

void main() {
  setUp(SuggestedDrinks.clear);

  test('the list is asked for once per whose it is, and shared', () async {
    final catalog = _Catalog();
    const woman = SuggestedDrinksFor.member(ProfileGender.female);
    expect(SuggestedDrinks.cached(woman), isNull);

    // A second screen asking while the first call is on its way shares it.
    final both = await Future.wait(<Future<List<CatalogDrink>>>[
      SuggestedDrinks.load(catalog, woman),
      SuggestedDrinks.load(catalog, woman),
    ]);
    expect(catalog.calls, <bool>[false]);
    expect(both.first.single.id, 'member');
    expect(identical(both.first, both.last), isTrue);
    expect(SuggestedDrinks.cached(woman)?.single.id, 'member');

    // The first record's one list and another member's are asked apart.
    await SuggestedDrinks.load(catalog, const SuggestedDrinksFor.everyone());
    await SuggestedDrinks.load(
      catalog,
      const SuggestedDrinksFor.member(ProfileGender.male),
    );
    expect(catalog.calls, <bool>[false, true, false]);
    expect(
      SuggestedDrinks.cached(const SuggestedDrinksFor.everyone())?.single.id,
      'everyone',
    );
  });

  test('a failed list is asked for again on the next load', () async {
    final catalog = _Catalog()..failing = true;
    const guest = SuggestedDrinksFor.member(null);

    expect(await SuggestedDrinks.load(catalog, guest), isEmpty);
    expect(SuggestedDrinks.cached(guest), isNull);

    catalog.failing = false;
    expect((await SuggestedDrinks.load(catalog, guest)).single.id, 'member');
    expect(catalog.calls, hasLength(2));
  });
}
