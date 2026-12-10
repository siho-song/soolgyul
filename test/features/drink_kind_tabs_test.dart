import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/suggested_drinks.dart';
import 'package:soolgyul/src/features/catalog/presentation/widgets/drink_kind_tabs.dart';
import 'package:soolgyul/src/features/recording/presentation/drink_search_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_search_screen.dart';
import 'package:soolgyul/src/widgets/app_filter_chip.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';

const _balvenie = CatalogDrink(
  id: 'balvenie-12',
  displayName: '발베니 더블우드 12년',
  category: DrinkCategory.whisky,
  categoryKey: 'whisky',
);

const _moscato = CatalogDrink(
  id: 'canti-moscato',
  displayName: '칸티 모스카토 다스티 DOCG',
  category: DrinkCategory.whiteWine,
  categoryKey: 'wine',
);

const _dassai = CatalogDrink(
  id: 'dassai-45',
  displayName: '닷사이 준마이 다이긴죠 45',
  category: DrinkCategory.sake,
  categoryKey: 'sake',
);

const _drinks = <CatalogDrink>[_balvenie, _moscato, _dassai];

/// The chips' labels in the order shown.
List<String> _chipLabels(WidgetTester tester) => <String>[
  for (final chip in tester.widgetList<AppFilterChip>(
    find.descendant(
      of: find.byKey(const ValueKey<String>('drink-kind-tabs')),
      matching: find.byType(AppFilterChip),
    ),
  ))
    chip.label,
];

/// The label of the chosen chip.
String _chosen(WidgetTester tester) => tester
    .widgetList<AppFilterChip>(find.byType(AppFilterChip))
    .singleWhere((chip) => chip.selected)
    .label;

Future<void> _tapKind(WidgetTester tester, DrinkType kind) async {
  await tester.tap(find.byKey(ValueKey<String>('drink-kind-${kind.key}')));
  // The search asked again starts on the next turn of the clock.
  await tester.pump(const Duration(milliseconds: 1));
  await tester.pump();
  await tester.pump();
}

void main() {
  tearDown(SuggestedDrinks.clear);

  test("the member's 관심 주종 lead, in their order, then the rest", () {
    expect(
      drinkKindsInterestsFirst(const <DrinkType>{DrinkType.sake}),
      <DrinkType>[
        DrinkType.sake,
        DrinkType.wine,
        DrinkType.whisky,
        DrinkType.koreanTraditional,
      ],
    );
    expect(
      drinkKindsInterestsFirst(const <DrinkType>[
        DrinkType.whisky,
        DrinkType.koreanTraditional,
      ]),
      <DrinkType>[
        DrinkType.whisky,
        DrinkType.koreanTraditional,
        DrinkType.wine,
        DrinkType.sake,
      ],
    );
    // No 관심 주종: the catalog's order, 와인 first.
    expect(drinkKindsInterestsFirst(const <DrinkType>[]), DrinkType.values);
  });

  group('the 내게 맞는 술 찾기 search', () {
    Future<(FakeCatalog, FakeTasteFit)> pumpSearch(
      WidgetTester tester,
      List<DrinkType> kinds,
    ) async {
      final catalog = FakeCatalog(_drinks);
      final fit = FakeTasteFit(
        fitAnswer(const []),
        catalog: catalog,
        suggestions: _drinks,
      );
      await pumpTestScreen(
        tester,
        TasteFitSearchScreen(
          catalogSearchGateway: catalog,
          tasteFitGateway: fit,
          suggestions: const SuggestedDrinksFor.member(null),
          drinkKinds: kinds,
          onSelect: (_) {},
        ),
      );
      await tester.pump();
      return (catalog, fit);
    }

    testWidgets('starts on the one 관심 주종 and has no 전체', (tester) async {
      final (_, fit) = await pumpSearch(
        tester,
        drinkKindsInterestsFirst(const <DrinkType>{DrinkType.whisky}),
      );

      expect(_chipLabels(tester), <String>['위스키', '와인', '사케', '전통주']);
      expect(find.text('전체'), findsNothing);
      expect(_chosen(tester), '위스키');
      expect(fit.suggestedKinds, <DrinkType?>[DrinkType.whisky]);
      expect(find.text('발베니 더블우드 12년'), findsOneWidget);
      expect(find.text('칸티 모스카토 다스티 DOCG'), findsNothing);
    });

    testWidgets('starts on the first of several 관심 주종', (tester) async {
      final (_, fit) = await pumpSearch(
        tester,
        drinkKindsInterestsFirst(const <DrinkType>[
          DrinkType.sake,
          DrinkType.wine,
        ]),
      );

      expect(_chipLabels(tester), <String>['사케', '와인', '위스키', '전통주']);
      expect(_chosen(tester), '사케');
      expect(fit.suggestedKinds, <DrinkType?>[DrinkType.sake]);
      expect(find.text('닷사이 준마이 다이긴죠 45'), findsOneWidget);
    });

    testWidgets('a chip asks again with its 주종, before and after typing', (
      tester,
    ) async {
      final (catalog, fit) = await pumpSearch(
        tester,
        drinkKindsInterestsFirst(const <DrinkType>[]),
      );
      expect(_chosen(tester), '와인');

      await _tapKind(tester, DrinkType.whisky);
      expect(_chosen(tester), '위스키');
      expect(fit.suggestedKinds, <DrinkType?>[
        DrinkType.wine,
        DrinkType.whisky,
      ]);
      expect(find.text('발베니 더블우드 12년'), findsOneWidget);

      await typeSearch(tester, '닷사이');
      expect(catalog.kinds, <DrinkType?>[DrinkType.whisky]);
      expect(find.text('닷사이 준마이 다이긴죠 45'), findsNothing);

      await _tapKind(tester, DrinkType.sake);
      expect(catalog.queries, <String>['닷사이', '닷사이']);
      expect(catalog.kinds, <DrinkType?>[DrinkType.whisky, DrinkType.sake]);
      expect(find.text('닷사이 준마이 다이긴죠 45'), findsOneWidget);
    });

    testWidgets('without chips it searches every 주종', (tester) async {
      final catalog = FakeCatalog(_drinks);
      final fit = FakeTasteFit(fitAnswer(const []), catalog: catalog);
      await pumpTestScreen(
        tester,
        TasteFitSearchScreen(
          catalogSearchGateway: catalog,
          tasteFitGateway: fit,
          onSelect: (_) {},
        ),
      );
      expect(
        find.byKey(const ValueKey<String>('drink-kind-tabs')),
        findsNothing,
      );
      await typeSearch(tester, '술');
      expect(catalog.kinds, <DrinkType?>[null]);
    });
  });

  group("the record's drink search", () {
    Future<FakeCatalog> pumpSearch(
      WidgetTester tester,
      List<DrinkType> kinds, {
      DrinkType? initialKind,
      String? initialDrinkName,
    }) async {
      final catalog = FakeCatalog(_drinks);
      await pumpTestScreen(
        tester,
        RecordDrinkSearchScreen(
          catalogSearchGateway: catalog,
          suggestions: const SuggestedDrinksFor.everyone(),
          drinkKinds: kinds,
          initialKind: initialKind,
          initialDrinkName: initialDrinkName,
          onDrinkSelection: (_) {},
        ),
      );
      await tester.pump();
      return catalog;
    }

    testWidgets('starts on the first 관심 주종 and lists its 자주 찾는 술', (
      tester,
    ) async {
      final catalog = await pumpSearch(
        tester,
        drinkKindsInterestsFirst(const <DrinkType>[
          DrinkType.whisky,
          DrinkType.sake,
        ]),
      );

      expect(_chipLabels(tester), <String>['위스키', '사케', '와인', '전통주']);
      expect(find.text('전체'), findsNothing);
      expect(_chosen(tester), '위스키');
      expect(catalog.suggestedKinds, <DrinkType?>[DrinkType.whisky]);
      expect(find.text('발베니 더블우드 12년'), findsOneWidget);
      expect(find.text('닷사이 준마이 다이긴죠 45'), findsNothing);
    });

    testWidgets('a chip asks again with its 주종, before and after typing', (
      tester,
    ) async {
      final catalog = await pumpSearch(
        tester,
        drinkKindsInterestsFirst(const <DrinkType>{DrinkType.whisky}),
      );

      await _tapKind(tester, DrinkType.sake);
      expect(catalog.suggestedKinds, <DrinkType?>[
        DrinkType.whisky,
        DrinkType.sake,
      ]);
      expect(find.text('닷사이 준마이 다이긴죠 45'), findsOneWidget);

      await typeSearch(tester, '발베니');
      expect(catalog.kinds, <DrinkType?>[DrinkType.sake]);
      expect(find.text('발베니 더블우드 12년'), findsNothing);

      await _tapKind(tester, DrinkType.whisky);
      expect(catalog.queries, <String>['발베니', '발베니']);
      expect(catalog.kinds, <DrinkType?>[DrinkType.sake, DrinkType.whisky]);
      expect(find.text('발베니 더블우드 12년'), findsOneWidget);
    });

    testWidgets('coming back to a chosen drink starts on its 주종', (
      tester,
    ) async {
      final catalog = await pumpSearch(
        tester,
        drinkKindsInterestsFirst(const <DrinkType>[]),
        initialKind: DrinkType.sake,
        initialDrinkName: '닷사이',
      );
      await tester.pump(const Duration(milliseconds: 1));
      expect(_chosen(tester), '사케');
      expect(catalog.kinds.first, DrinkType.sake);
    });
  });
}
