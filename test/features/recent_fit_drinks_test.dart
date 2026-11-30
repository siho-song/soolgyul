import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/home/presentation/recent_fit_drinks_section.dart';
import 'package:soolgyul/src/features/taste_fit/data/recent_fit_drinks.dart';
import 'package:soolgyul/src/features/taste_fit/data/saved_drinks_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_detail_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';

import '../support/app_test_harness.dart';

const _balvenie = CatalogDrink(
  id: 'balvenie-12',
  displayName: '발베니 더블우드 12년',
  category: DrinkCategory.whisky,
);
const _dassai = CatalogDrink(
  id: 'dassai-45',
  displayName: '닷사이 준마이 다이긴죠 45',
  category: DrinkCategory.sake,
);

/// Keeps the member's recent bottles, newest first, and what was asked.
class _Recent implements SavedDrinksGateway, RecentFitDrinks {
  _Recent([List<CatalogDrink> drinks = const <CatalogDrink>[]])
    : drinks = <CatalogDrink>[...drinks];

  final List<CatalogDrink> drinks;
  final List<String> noted = <String>[];
  int loads = 0;
  bool failLoad = false;
  bool failClear = false;

  @override
  Future<List<CatalogDrink>> recentFitDrinks({int limit = 10}) async {
    loads++;
    if (failLoad) throw StateError('offline');
    return drinks.take(limit).toList();
  }

  @override
  Future<void> noteFitView(String drinkId) async {
    noted.add(drinkId);
    final drink = drinks.firstWhere((drink) => drink.id == drinkId);
    drinks
      ..remove(drink)
      ..insert(0, drink);
  }

  @override
  Future<void> clearRecentFitDrinks() async {
    if (failClear) throw StateError('offline');
    drinks.clear();
  }

  @override
  Future<SavedDrinksPage> fetch({int offset = 0}) async =>
      const SavedDrinksPage(drinks: <CatalogDrink>[], total: 0);

  @override
  Future<bool> isSaved(String drinkId) async => false;

  @override
  Future<void> save(String drinkId, {TasteFitBadge? badge}) async {}

  @override
  Future<void> unsave(String drinkId) async {}
}

class _Faces implements TasteFitGateway {
  _Faces(this.badges);
  final Map<String, TasteFitBadge> badges;

  @override
  Future<TasteFitResponse> judge(List<String> productIds) async =>
      TasteFitResponse(
        hasCards: true,
        verdicts: <String, TasteFitVerdict>{
          for (final id in productIds)
            if (badges[id] case final badge?)
              id: TasteFitVerdict(productId: id, badge: badge, headline: ''),
        },
      );
}

Future<void> _pumpSection(
  WidgetTester tester,
  _Recent gateway, {
  TasteFitGateway? fit,
  ValueChanged<CatalogDrink>? onOpen,
}) async {
  await pumpTestScreen(
    tester,
    SingleChildScrollView(
      child: RecentFitDrinksSection(
        gateway: gateway,
        tasteFitGateway: fit,
        onOpen: onOpen ?? (_) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _title => find.text(RecentFitDrinksSection.title);
Finder get _clear => find.byKey(const ValueKey<String>('home-recent-clear'));

void main() {
  testWidgets('the bottles show newest first, each with its face, and open', (
    tester,
  ) async {
    final opened = <String>[];
    await _pumpSection(
      tester,
      _Recent(const <CatalogDrink>[_dassai, _balvenie]),
      fit: _Faces(<String, TasteFitBadge>{_balvenie.id: TasteFitBadge.star}),
      onOpen: (drink) => opened.add(drink.id),
    );

    expect(_title, findsOneWidget);
    expect(
      tester.getTopLeft(find.text(_dassai.displayName)).dx,
      lessThan(tester.getTopLeft(find.text(_balvenie.displayName)).dx),
    );
    final faces = tester.widgetList<TasteFitBadgeIcon>(
      find.byType(TasteFitBadgeIcon),
    );
    expect(faces.map((face) => face.badge), <TasteFitBadge>[
      TasteFitBadge.star,
    ]);

    await tester.tap(find.text(_balvenie.displayName));
    expect(opened, <String>[_balvenie.id]);
  });

  testWidgets('nothing is drawn with no bottle, or when the list fails', (
    tester,
  ) async {
    await _pumpSection(tester, _Recent());
    expect(_title, findsNothing);

    await _pumpSection(
      tester,
      _Recent(const <CatalogDrink>[_balvenie])..failLoad = true,
    );
    expect(_title, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('전체 지우기 empties the list, and a failed clear brings it back', (
    tester,
  ) async {
    final gateway = _Recent(const <CatalogDrink>[_balvenie])..failClear = true;
    await _pumpSection(tester, gateway);
    await tester.tap(_clear);
    await tester.pumpAndSettle();
    expect(find.text(_balvenie.displayName), findsOneWidget);

    gateway.failClear = false;
    await tester.tap(_clear);
    await tester.pumpAndSettle();
    expect(_title, findsNothing);
    expect(gateway.drinks, isEmpty);
  });

  testWidgets('a fit page opened from home goes on top of the home list', (
    tester,
  ) async {
    final gateway = _Recent(const <CatalogDrink>[_dassai, _balvenie]);
    final router = AppRouter(
      initialRoute: AppRoute.home,
      child: AppFlow(
        initialRoute: AppRoute.home,
        savedDrinksGateway: gateway,
        tasteFitGateway: _Faces(const <String, TasteFitBadge>{}),
      ),
    );
    addTearDown(router.dispose);
    useTestViewport(tester, const Size(411, 1100));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerDelegate: router,
          routeInformationParser: AppRouteInformationParser(
            fallback: AppRoute.home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_title, findsOneWidget);
    final loads = gateway.loads;

    await tester.tap(find.text(_balvenie.displayName));
    await tester.pumpAndSettle();
    expect(router.currentRoute, AppRoute.tasteFitDetail);
    expect(find.byType(TasteFitDetailScreen), findsOneWidget);
    expect(gateway.noted, <String>[_balvenie.id]);

    router.pop();
    await tester.pumpAndSettle();
    expect(router.currentRoute, AppRoute.home);
    expect(gateway.loads, greaterThan(loads));
    expect(
      tester.getTopLeft(find.text(_balvenie.displayName)).dx,
      lessThan(tester.getTopLeft(find.text(_dassai.displayName)).dx),
    );
  });
}
