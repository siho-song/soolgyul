import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/recording/presentation/wine_confirm_screen.dart';
import 'package:soolgyul/src/widgets/app_button.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';

const _montes = CatalogDrink(
  id: 'montes-cs',
  displayName: '몬테스 알파 카베르네 소비뇽',
  category: DrinkCategory.redWine,
  categoryKey: 'wine',
  styleLabel: '레드 와인',
  abvPercent: 14.5,
  countryCode: 'CL',
  region: '콜차구아 밸리',
);
const _merlot = CatalogDrink(
  id: 'montes-merlot',
  displayName: '몬테스 알파 메를로',
  category: DrinkCategory.redWine,
  categoryKey: 'wine',
);
const _whisky = CatalogDrink(
  id: 'glen-12',
  displayName: '글렌 12년',
  category: DrinkCategory.whisky,
  categoryKey: 'whisky',
);

/// Answers the facts when the test says so.
class _Facts extends FakeCatalog {
  _Facts() : super(const <CatalogDrink>[]);

  final Completer<DrinkFacts> reply = Completer<DrinkFacts>();

  @override
  Future<DrinkFacts> drinkFacts(String drinkId) => reply.future;
}

final _year = find.byKey(const ValueKey<String>('wine-confirm-year'));

bool _canConfirm(WidgetTester tester) =>
    tester
        .widget<AppButton>(find.widgetWithText(AppButton, '네, 맞아요'))
        .onPressed !=
    null;

Future<List<DrinkSelection>> _open(
  WidgetTester tester, {
  CatalogDrink drink = _montes,
  List<CatalogDrink> others = const <CatalogDrink>[],
  CatalogSearchGateway? catalog,
}) async {
  final confirmed = <DrinkSelection>[];
  await pumpTestScreen(
    tester,
    WineConfirmScreen(
      drink: drink,
      others: others,
      catalog: catalog,
      onConfirm: confirmed.add,
    ),
  );
  return confirmed;
}

void main() {
  testWidgets('shows what is known of the wine; the maker and the grapes come '
      'after, and the buttons never wait for them', (tester) async {
    final catalog = _Facts();
    final confirmed = await _open(tester, catalog: catalog);
    expect(find.text('칠레 콜차구아 밸리'), findsOneWidget);
    expect(find.text('14.5%'), findsOneWidget);
    expect(find.text('생산자'), findsOneWidget);
    expect(_canConfirm(tester), isTrue);

    catalog.reply.complete(
      const DrinkFacts(producer: '몬테스', grapes: <String>['카베르네 소비뇽', '메를로']),
    );
    await tester.pumpAndSettle();
    expect(find.text('몬테스'), findsOneWidget);
    expect(find.text('카베르네 소비뇽, 메를로'), findsOneWidget);

    // NV is chosen first and sends no year.
    await tester.tap(find.text('네, 맞아요'));
    expect(confirmed.single.catalogId, _montes.id);
    expect(confirmed.single.vintageYear, isNull);
  });

  testWidgets('what is not known has no row, a failed or slow read included', (
    tester,
  ) async {
    final failed = _Facts();
    await _open(tester, drink: _merlot, catalog: failed);
    failed.reply.completeError(const CatalogSearchException());
    await tester.pumpAndSettle();
    for (final label in <String>['생산자', '생산지', '품종', '도수']) {
      expect(find.text(label), findsNothing);
    }

    await tester.pumpWidget(const SizedBox());
    await _open(tester, catalog: _Facts());
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('생산자'), findsNothing);
    expect(find.text('도수'), findsOneWidget);
  });

  testWidgets('빈티지 asks for four digits before it goes on, and NV takes the '
      'year back', (tester) async {
    final confirmed = await _open(tester);
    expect(_year, findsNothing);
    await tester.tap(find.text('빈티지'));
    await tester.pumpAndSettle();
    expect(find.text('연도를 적어 주세요 (예: 2021)'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(_canConfirm(tester), isFalse);

    await tester.enterText(_year, '202');
    await tester.pump();
    expect(_canConfirm(tester), isFalse);
    await tester.enterText(_year, '2021');
    await tester.pump();
    await tester.tap(find.text('네, 맞아요'));
    expect(confirmed.single.vintageYear, 2021);

    await tester.tap(find.text('NV'));
    await tester.pump();
    expect(_year, findsNothing);
    await tester.tap(find.text('네, 맞아요'));
    expect(confirmed.last.vintageYear, isNull);
  });

  testWidgets('another wine of the label takes the place of the one asked '
      'about; another drink goes straight on', (tester) async {
    final confirmed = await _open(
      tester,
      others: const <CatalogDrink>[_merlot, _whisky],
    );
    expect(find.text('비슷한 다른 술'), findsOneWidget);
    await tester.ensureVisible(find.text(_merlot.displayName));
    await tester.tap(find.text(_merlot.displayName));
    await tester.pumpAndSettle();
    expect(find.text(_montes.displayName), findsOneWidget);
    expect(find.text('레드 와인'), findsNothing);
    await tester.tap(find.text('네, 맞아요'));
    expect(confirmed.single.catalogId, _merlot.id);

    await tester.ensureVisible(find.text(_whisky.displayName));
    await tester.tap(find.text(_whisky.displayName));
    expect(confirmed.last.catalogId, _whisky.id);
  });
}
