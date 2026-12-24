import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/core/errors/connection_failure.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/suggested_drinks.dart';
import 'package:soolgyul/src/features/recording/presentation/drink_search_screen.dart';
import 'package:soolgyul/src/features/recording/presentation/widgets/drink_list_card.dart';
import 'package:soolgyul/src/features/recording/presentation/widgets/drink_search_results.dart';
import 'package:soolgyul/src/features/recording/presentation/widgets/selected_drink_card.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_text_recognizer.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/label_photo_flow.dart';
import 'package:soolgyul/src/widgets/app_button.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';
import 'package:soolgyul/src/widgets/app_state_view.dart';

import '../support/app_icon_finder.dart';
import '../support/app_test_harness.dart';
import '../support/fake_search.dart';
import '../support/page_boxes.dart';
import '../support/test_catalog.dart';

const _drink = CatalogDrink(
  id: 'croisade-sb',
  displayName: '라 크라사드 소비뇽 블랑',
  nameEn: 'La Croisade Sauvignon Blanc',
  category: DrinkCategory.whiteWine,
  styleLabel: '화이트 와인',
  abvPercent: 12,
);

/// The list of often recorded drinks under the field.
final _suggestions = find.byKey(
  const ValueKey<String>('drink-search-suggestions'),
);

void main() {
  tearDown(SuggestedDrinks.clear);

  testWidgets('prefetched suggestions show on the first frame', (tester) async {
    final gateway = FakeCatalog(const <CatalogDrink>[_drink]);
    await SuggestedDrinks.load(gateway, const SuggestedDrinksFor.everyone());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecordDrinkSearchScreen(
            catalogSearchGateway: gateway,
            suggestions: const SuggestedDrinksFor.everyone(),
            onDrinkSelection: (_) {},
          ),
        ),
      ),
    );

    expect(_suggestions, findsOneWidget);
    expect(find.text('라 크라사드 소비뇽 블랑'), findsOneWidget);
    // The list is the server's; nothing was searched for it.
    expect(gateway.queries, isEmpty);
    // The list has no name over it, and the title stands alone.
    expect(find.text('많이 기록하는 술'), findsNothing);
    expect(find.text('기록하실 술을 골라 주세요'), findsOneWidget);
    // The rows lie on one white card.
    expect(paintedBoxes(tester, _suggestions), <BoxDecoration>[
      DrinkListCard.decoration,
    ]);
  });

  testWidgets('a list row shows no English name and no chevron', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DrinkSearchResults(
            key: const ValueKey<String>('list'),
            drinks: const <DrinkSelection>[DrinkSelection.catalogMatch(_drink)],
            selectedDrink: null,
            onDrinkSelected: (_) {},
          ),
        ),
      ),
    );
    expect(find.text(_drink.displayName), findsOneWidget);
    expect(find.text(_drink.nameEn!), findsNothing);
    expect(findAppIcon(AppIconAsset.next), findsNothing);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('without a recognizer the field has no label button', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[_drink]),
        onDrinkSelection: (_) {},
      ),
    );
    expect(find.text(tasteFitLabelButtonLabel), findsNothing);
  });

  testWidgets('a label photo searches its naming lines into the result list', (
    tester,
  ) async {
    final gateway = FakeCatalog(const <CatalogDrink>[_drink]);
    final recognizer = FakeLabelRecognizer(const <String>[
      'LA CROISADE',
      'Sauvignon Blanc',
      '12% vol',
    ]);
    DrinkSelection? chosen;
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        labelTextRecognizer: recognizer,
        pickLabelPhoto: () async => XFile(labelPhotoPath),
        suggestions: const SuggestedDrinksFor.everyone(),
        onDrinkSelection: (selection) => chosen = selection,
      ),
    );
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey<String>('drink-search-label-button')),
    );
    await tester.pumpAndSettle();

    expect(recognizer.paths, <String>[labelPhotoPath]);
    expect(gateway.queries, isNotEmpty);
    expect(gateway.queries.every((q) => !q.contains('12%')), isTrue);
    // The likeliest bottle is chosen at once and asked about on the card;
    // the label's lines are not shown.
    expect(find.text('찾으시는 술이 맞나요?'), findsOneWidget);
    expect(find.textContaining('라벨에서 읽은 글자'), findsNothing);
    expect(_suggestions, findsNothing);
    // A picked drink leaves only the clear button in the field.
    final labelButton = find.byKey(
      const ValueKey<String>('drink-search-label-button'),
    );
    expect(labelButton, findsNothing);
    expect(find.byTooltip('입력 내용 삭제'), findsOneWidget);
    await tester.tap(find.text('다음'));
    expect(chosen?.displayName, '라 크라사드 소비뇽 블랑');

    await tester.tap(find.byTooltip('입력 내용 삭제'));
    await tester.pump();
    expect(labelButton, findsOneWidget);
  });

  group('빈티지 under a wine\'s name', () {
    const wine = CatalogDrink(
      id: 'croisade-sb',
      displayName: '라 크라사드 소비뇽 블랑',
      category: DrinkCategory.whiteWine,
      categoryKey: 'wine',
    );
    const whisky = CatalogDrink(
      id: 'glen-12',
      displayName: '글렌 12년',
      category: DrinkCategory.whisky,
      categoryKey: 'whisky',
    );

    /// Picks [drink] through a label photo; gives what 다음 hands on.
    Future<DrinkSelection? Function()> pick(
      WidgetTester tester,
      CatalogDrink drink,
    ) async {
      DrinkSelection? chosen;
      await pumpTestScreen(
        tester,
        RecordDrinkSearchScreen(
          catalogSearchGateway: FakeCatalog(<CatalogDrink>[drink]),
          labelTextRecognizer: FakeLabelRecognizer(const <String>['LABEL']),
          pickLabelPhoto: () async => XFile(labelPhotoPath),
          onDrinkSelection: (selection) => chosen = selection,
        ),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('drink-search-label-button')),
      );
      await tester.pumpAndSettle();
      return () => chosen;
    }

    testWidgets('NV is chosen first and sends no year', (tester) async {
      final chosen = await pick(tester, wine);
      expect(find.byKey(const ValueKey('selected-drink-nv')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('selected-drink-vintage-year')),
        findsNothing,
      );
      await tester.tap(find.text('다음'));
      expect(chosen()?.vintageYear, isNull);
    });

    testWidgets('빈티지 opens the year box, and the typed year goes on', (
      tester,
    ) async {
      final chosen = await pick(tester, wine);
      await tester.tap(
        find.byKey(const ValueKey('selected-drink-vintage-choice')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('selected-drink-vintage-year')),
          matching: find.byType(EditableText),
        ),
        '2018',
      );
      await tester.tap(find.text('다음'));
      expect(chosen()?.vintageYear, 2018);
    });

    testWidgets('a wine picked in the list opens it under its row, and the '
        'year typed goes on', (tester) async {
      DrinkSelection? chosen;
      await pumpTestScreen(
        tester,
        RecordDrinkSearchScreen(
          catalogSearchGateway: FakeCatalog(const <CatalogDrink>[wine, whisky]),
          suggestions: const SuggestedDrinksFor.everyone(),
          onDrinkSelection: (selection) => chosen = selection,
        ),
      );
      await tester.pumpAndSettle();
      final nv = find.byKey(const ValueKey('selected-drink-nv'));
      await tester.tap(find.text(whisky.displayName));
      await tester.pumpAndSettle();
      expect(nv, findsNothing);

      await tester.tap(find.text(wine.displayName));
      await tester.pumpAndSettle();
      expect(nv, findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('selected-drink-vintage-choice')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('selected-drink-vintage-year')),
          matching: find.byType(EditableText),
        ),
        '2018',
      );
      await tester.tap(find.text('다음'));
      expect(chosen?.catalogId, wine.id);
      expect(chosen?.vintageYear, 2018);
    });

    testWidgets('a drink other than wine has no 빈티지', (tester) async {
      await pick(tester, whisky);
      expect(find.text('찾으시는 술이 맞나요?'), findsOneWidget);
      expect(find.byKey(const ValueKey('selected-drink-nv')), findsNothing);
    });
  });

  testWidgets(
    'recording a drink shares the confirmed camera photo even on a miss',
    (tester) async {
      final gateway = _NothingToSearch(const []);
      await pumpTestScreen(
        tester,
        RecordDrinkSearchScreen(
          catalogSearchGateway: gateway,
          labelTextRecognizer: _ShareLabel(),
          pickLabelPhoto: () async =>
              XFile(labelPhotoPath, lastModified: DateTime.utc(2026, 12, 1)),
          onDrinkSelection: (_) {},
        ),
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('drink-search-label-button')),
      );
      await tester.pumpAndSettle();
      expect(gateway.shared, isNull);
      await tester.tap(find.text('동의하기'));
      await tester.pumpAndSettle();
      expect(gateway.shared?.source.wire, 'bottle');
      expect(gateway.shared?.jpeg, '/9j/');
      expect(find.text(tasteFitLabelUnreadableHint), findsOneWidget);
    },
  );

  testWidgets('an unreadable label asks for another photo', (tester) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        // The server found nothing on the label to search with.
        catalogSearchGateway: _NothingToSearch(const <CatalogDrink>[_drink]),
        labelTextRecognizer: FakeLabelRecognizer(const <String>[
          '40%',
          '750ml',
        ]),
        pickLabelPhoto: () async => XFile(labelPhotoPath),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('drink-search-label-button')),
    );
    await tester.pumpAndSettle();

    expect(find.text(tasteFitLabelUnreadableHint), findsOneWidget);
    expect(find.text('라 크라사드 소비뇽 블랑'), findsNothing);
  });

  testWidgets('typing searches the catalog once the debounce settles', (
    tester,
  ) async {
    final gateway = FakeCatalog(const <CatalogDrink>[_drink]);
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        onDrinkSelection: (_) {},
      ),
    );

    await tester.enterText(find.byType(TextFormField), '크라');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextFormField), '크라사드');
    // The screen's typing debounce is an inline 250 ms constant.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    expect(gateway.queries, <String>['크라사드']);
    expect(find.text('라 크라사드 소비뇽 블랑'), findsOneWidget);
    expect(find.text('화이트 와인 · 12%'), findsOneWidget);
    expect(find.textContaining('기록'), findsNothing);
  });

  testWidgets('the field spinner shows only while the catalog answers', (
    tester,
  ) async {
    final gateway = _PendingGateway();
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        onDrinkSelection: (_) {},
      ),
    );
    final spinner = find.byKey(
      const ValueKey<String>('app-text-field-loading'),
    );

    await tester.enterText(find.byType(TextFormField), '크라사드');
    await tester.pump(const Duration(milliseconds: 100));
    expect(spinner, findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.pump(const Duration(milliseconds: 150));
    expect(spinner, findsOneWidget);

    gateway.reply.complete(CatalogMatches(const <CatalogDrink>[_drink]));
    await tester.pump();
    expect(spinner, findsNothing);
    expect(find.text('라 크라사드 소비뇽 블랑'), findsOneWidget);
  });

  testWidgets('the first search shows a spinner where the rows will come', (
    tester,
  ) async {
    final gateway = _PendingGateway();
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        onDrinkSelection: (_) {},
      ),
    );

    // From the first key, the typing pause included.
    await tester.enterText(find.byType(TextFormField), '크라사드');
    await tester.pump();
    expect(find.byType(AppLoadingView), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(AppLoadingView), findsOneWidget);

    gateway.reply.complete(CatalogMatches(const <CatalogDrink>[_drink]));
    await tester.pump();
    expect(find.byType(AppLoadingView), findsNothing);
    expect(find.text('라 크라사드 소비뇽 블랑'), findsOneWidget);
  });

  testWidgets('typing on keeps the rows until the new results', (tester) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[_drink]),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.enterText(find.byType(TextFormField), '크라');
    await pumpCatalogSearch(tester);
    final row = find.text('화이트 와인 · 12%');
    expect(row, findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '크라사드');
    await tester.pump();
    expect(row, findsOneWidget);
    expect(find.byType(AppLoadingView), findsNothing);
    await pumpCatalogSearch(tester);
    expect(row, findsOneWidget);
  });

  testWidgets('tapping a suggested drink selects it and enables next', (
    tester,
  ) async {
    final selections = <DrinkSelection>[];
    final gateway = FakeCatalog(const <CatalogDrink>[_drink]);
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        suggestions: const SuggestedDrinksFor.everyone(),
        onDrinkSelection: selections.add,
      ),
    );
    await tester.pumpAndSettle();

    expect(_suggestions, findsOneWidget);
    expect(find.text('라 크라사드 소비뇽 블랑'), findsOneWidget);
    expect(find.text('없는 술'), findsNothing);
    expect(_nextButton(tester).onPressed, isNull);

    await tester.tap(find.text('라 크라사드 소비뇽 블랑'));
    await tester.pumpAndSettle();

    // The list stays, the drink marked in it.
    expect(_suggestions, findsOneWidget);
    expect(_markedRow(tester).name, _drink.displayName);
    await tester.ensureVisible(find.text('다음'));
    await tester.tap(find.text('다음'));
    await tester.pumpAndSettle();
    expect(selections.single.catalogDrink.id, _drink.id);
  });

  testWidgets('suggestions hide while a search is typed', (tester) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[_drink]),
        suggestions: const SuggestedDrinksFor.everyone(),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(_suggestions, findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '크라');
    await tester.pump();
    expect(_suggestions, findsNothing);
  });

  testWidgets('a search without a match says so and offers nothing else', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[]),
        onDrinkSelection: (_) {},
      ),
    );

    await tester.enterText(find.byType(TextFormField), '없는 술');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    expect(find.text('일치하는 술이 없어요. 다른 이름으로 검색해 보세요.'), findsOneWidget);
    expect(find.textContaining('기록'), findsNothing);
  });

  testWidgets('with a label reader, a search without a match points at a '
      'label photo, and its button under the line takes one; a label that '
      'found nothing offers another', (tester) async {
    final recognizer = FakeLabelRecognizer(const <String>['LABEL']);
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[]),
        labelTextRecognizer: recognizer,
        pickLabelPhoto: () async => XFile(labelPhotoPath),
        onDrinkSelection: (_) {},
      ),
    );

    await tester.enterText(find.byType(TextFormField), '없는 술');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    expect(find.text('검색하신 술이 없나요?'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('drink-search-label-button')),
      findsOneWidget,
    );
    final again = find.byKey(
      const ValueKey<String>('drink-search-empty-label'),
    );
    expect(
      find.descendant(of: again, matching: find.text(tasteFitLabelButtonLabel)),
      findsOneWidget,
    );

    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(recognizer.paths, <String>[labelPhotoPath]);
    expect(find.text(tasteFitLabelNoMatchHint), findsOneWidget);
    expect(
      find.descendant(of: again, matching: find.text(labelRetakeLabel)),
      findsOneWidget,
    );
  });

  testWidgets('without a label reader an empty search offers no photo', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[]),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.enterText(find.byType(TextFormField), '없는 술');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('drink-search-empty-label')),
      findsNothing,
    );
  });

  testWidgets('dragging the results puts the keyboard away and keeps the list '
      'under the finger', (tester) async {
    final gateway = PagedFakeCatalog(<CatalogDrink>[
      for (var n = 1; n <= 25; n++)
        CatalogDrink(
          id: 'drink-$n',
          displayName: '발베니 $n',
          category: DrinkCategory.whisky,
        ),
    ]);
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        onDrinkSelection: (_) {},
      ),
    );
    await tester.enterText(find.byType(TextFormField), '발베니');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasFocus, isTrue);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -80));
    await tester.pump();
    await tester.pump();

    expect(field.focusNode.hasFocus, isFalse);
    // The same list goes on scrolling from where the finger left it.
    expect(find.byType(CustomScrollView), findsOneWidget);
    final list = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(list.position.pixels, greaterThan(0));

    // Touching the field again is an ordinary search.
    await tester.tap(find.byType(TextFormField));
    await tester.pump();
    expect(field.focusNode.hasFocus, isTrue);
  });

  testWidgets('touching the field turns the page into the search and keeps '
      'the keyboard', (tester) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[_drink]),
        onDrinkSelection: (_) {},
      ),
    );
    expect(find.text('다음'), findsOneWidget);

    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();

    expect(find.text('다음'), findsNothing);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('scrolling the results to the end loads the next page', (
    tester,
  ) async {
    final gateway = PagedFakeCatalog(<CatalogDrink>[
      for (var n = 1; n <= 25; n++)
        CatalogDrink(
          id: 'drink-$n',
          displayName: '발베니 $n',
          category: DrinkCategory.whisky,
        ),
    ]);
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        onDrinkSelection: (_) {},
      ),
    );

    await tester.enterText(find.byType(TextFormField), '발베니');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(gateway.offsets, <int>[0]);

    await tester.dragUntilVisible(
      find.text('발베니 25'),
      find.byType(CustomScrollView),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(gateway.offsets, <int>[0, 20]);
  });

  testWidgets('a chosen catalog product is marked where it is listed', (
    tester,
  ) async {
    const drink = CatalogDrink(
      id: 'croisade-sb',
      displayName: '라 크라사드 소비뇽 블랑',
      nameEn: 'La Croisade Sauvignon Blanc',
      category: DrinkCategory.whiteWine,
      styleLabel: '화이트 와인',
      abvPercent: 11.5,
      countryCode: 'FR',
      region: '랑그독 루씨용',
    );
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[drink]),
        onDrinkSelection: (_) {},
      ),
    );

    await tester.enterText(find.byType(TextFormField), '크라사드');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.text('찾으시는 술이 맞나요?'), findsNothing);
    expect(find.text('화이트 와인 · 11.5%'), findsOneWidget);
    expect(find.textContaining('기록'), findsNothing);

    await tester.tap(find.text('라 크라사드 소비뇽 블랑'));
    await tester.pumpAndSettle();
    expect(_markedRow(tester).name, drink.displayName);
    expect(_nextButton(tester).onPressed, isNotNull);
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.enterText(find.byType(TextFormField), '크라사드 소');
    await tester.pump();
    expect(_markedRows(tester), isEmpty);
  });

  testWidgets('a result chosen far down the list is in view on the page', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(<CatalogDrink>[
          for (var n = 1; n <= 20; n++)
            CatalogDrink(
              id: 'drink-$n',
              displayName: '발베니 $n',
              category: DrinkCategory.whisky,
            ),
        ]),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.enterText(find.byType(TextFormField), '발베니');
    await pumpCatalogSearch(tester);
    await tester.dragUntilVisible(
      find.text('발베니 18'),
      find.byType(CustomScrollView),
      const Offset(0, -200),
    );
    await tester.ensureVisible(find.text('발베니 18'));
    await tester.pump();
    await tester.tap(find.text('발베니 18'));
    await tester.pumpAndSettle();

    expect(_markedRow(tester).name, '발베니 18');
    expect(
      tester.getCenter(find.text('발베니 18')).dy,
      lessThan(tester.getTopLeft(find.byType(AppButton)).dy),
    );
    expect(tester.getCenter(find.text('발베니 18')).dy, greaterThan(0));
  });

  testWidgets('the search bar is a 55 high pill with a 44 camera', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[_drink]),
        labelTextRecognizer: FakeLabelRecognizer(const <String>['LABEL']),
        onDrinkSelection: (_) {},
      ),
    );
    final bar = tester.getRect(
      find.byKey(const ValueKey<String>('drink-search-field')),
    );
    final camera = tester.getRect(
      find.byKey(const ValueKey<String>('drink-search-label-button')),
    );
    expect(bar.height, 55);
    expect(camera.size, const Size(44, 44));
    expect(camera.center.dy, bar.center.dy);
    expect(bar.right - camera.right, closeTo(6, .5));
  });

  testWidgets('selecting a result marks it and clearing resets it', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[_drink]),
        onDrinkSelection: (_) {},
      ),
    );

    await tester.enterText(find.byType(TextFormField), '크라사드');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tester.tap(find.text('라 크라사드 소비뇽 블랑'));
    await tester.pumpAndSettle();
    expect(_markedRow(tester).name, _drink.displayName);
    expect(_nextButton(tester).onPressed, isNotNull);

    await tester.tap(find.byTooltip('입력 내용 삭제'));
    await tester.pumpAndSettle();

    expect(find.text('라 크라사드 소비뇽 블랑'), findsNothing);
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
      isEmpty,
    );
    // The field is ready for the next name: the keyboard is up, so the page
    // is the search alone.
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('마신 술의 이름이나 브랜드를 검색해 보세요.'), findsOneWidget);
    expect(find.text('다음'), findsNothing);
  });

  testWidgets('touching the field after a suggestion was picked keeps the '
      'list and the pick', (tester) async {
    final gateway = FakeCatalog(const <CatalogDrink>[_drink]);
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        suggestions: const SuggestedDrinksFor.everyone(),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('라 크라사드 소비뇽 블랑'));
    await tester.pumpAndSettle();
    expect(_markedRow(tester).name, _drink.displayName);

    await tester.tap(find.byType(TextFormField));
    await tester.pumpAndSettle();

    expect(gateway.queries, isEmpty);
    expect(_suggestions, findsOneWidget);
    expect(_markedRow(tester).name, _drink.displayName);
  });

  testWidgets('a failed catalog search shows a notice and no results', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FailingCatalog(),
        onDrinkSelection: (_) {},
      ),
    );

    await tester.enterText(find.byType(TextFormField), '막걸리');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();

    expect(find.text('검색 서버 연결이 원활하지 않아요.'), findsOneWidget);
    expect(find.textContaining('기록'), findsNothing);
    expect(find.text('일치하는 술이 없어요. 다른 이름으로 검색해 보세요.'), findsNothing);
  });

  testWidgets('a search the connection failed says the connection, typed or '
      'read from a label', (tester) async {
    final offline = ConnectionFailure('no route');
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FailingCatalog(cause: offline),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.enterText(find.byType(TextFormField), '막걸리');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(find.text('네트워크 연결이 불안정해요. 연결을 확인한 뒤 다시 시도해 주세요.'), findsOneWidget);
    expect(find.text('검색 서버 연결이 원활하지 않아요.'), findsNothing);

    final gateway = FlakyCatalog(const <CatalogDrink>[_drink])..cause = offline;
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        key: UniqueKey(),
        catalogSearchGateway: gateway,
        labelTextRecognizer: FakeLabelRecognizer(const <String>[
          'LA CROISADE',
          'Sauvignon Blanc',
        ]),
        pickLabelPhoto: () async => XFile(labelPhotoPath),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('drink-search-label-button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('네트워크 연결이 불안정해요. 연결을 확인한 뒤 다시 시도해 주세요.'), findsOneWidget);
    expect(find.text('검색 서버 연결이 원활하지 않아요.'), findsNothing);
  });

  testWidgets('retrying a label search the server failed searches the same '
      'lines again', (tester) async {
    final gateway = FlakyCatalog(const <CatalogDrink>[_drink]);
    final recognizer = FakeLabelRecognizer(const <String>[
      'LA CROISADE',
      'Sauvignon Blanc',
    ]);
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: gateway,
        labelTextRecognizer: recognizer,
        pickLabelPhoto: () async => XFile(labelPhotoPath),
        onDrinkSelection: (_) {},
      ),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('drink-search-label-button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('검색 서버 연결이 원활하지 않아요.'), findsOneWidget);
    final failedQueries = List<String>.of(gateway.queries);

    gateway.failing = false;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(recognizer.paths, <String>[labelPhotoPath]);
    expect(gateway.queries.skip(failedQueries.length), failedQueries);
    expect(find.text('찾으시는 술이 맞나요?'), findsOneWidget);
  });

  testWidgets('a label chooses its likeliest bottle; another can be picked', (
    tester,
  ) async {
    const other = CatalogDrink(
      id: 'croisade-rose',
      displayName: '라 크라사드 로제',
      nameEn: 'La Croisade Rose',
      category: DrinkCategory.redWine,
    );
    DrinkSelection? chosen;
    await pumpTestScreen(
      tester,
      RecordDrinkSearchScreen(
        catalogSearchGateway: FakeCatalog(const <CatalogDrink>[_drink, other]),
        labelTextRecognizer: FakeLabelRecognizer(const <String>[
          'LA CROISADE',
          'Sauvignon Blanc',
        ]),
        pickLabelPhoto: () async => XFile(labelPhotoPath),
        onDrinkSelection: (selection) => chosen = selection,
      ),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('drink-search-label-button')),
    );
    await tester.pumpAndSettle();

    final others = find.byKey(const ValueKey<String>('label-other-candidates'));
    expect(find.text('찾으시는 술이 맞나요?'), findsOneWidget);
    expect(find.text(otherCandidatesTitle), findsOneWidget);
    expect(
      find.descendant(of: others, matching: find.text(other.displayName)),
      findsOneWidget,
    );
    expect(_nextButton(tester).onPressed, isNotNull);

    await tester.tap(
      find.descendant(of: others, matching: find.text(other.displayName)),
    );
    await tester.pump();
    expect(
      find.descendant(of: others, matching: find.text(_drink.displayName)),
      findsOneWidget,
    );
    await tester.tap(find.text('다음'));
    expect(chosen?.catalogId, other.id);
  });
}

class _ShareLabel extends FakeLabelRecognizer implements ScanPhotoEncoder {
  _ShareLabel() : super(['LABEL']);
  @override
  Future<Uint8List?> scanPhoto(String imagePath) async =>
      Uint8List.fromList([255, 216, 255]);
}

/// A catalog whose server finds nothing on any label to search with.
class _NothingToSearch extends FakeCatalog {
  _NothingToSearch(super.results);
  ScanPhoto? shared;

  @override
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  }) async {
    shared = scanPhoto;
    return LabelDrinks.nothing;
  }
}

Iterable<DrinkListRow> _markedRows(WidgetTester tester) => tester
    .widgetList<DrinkListRow>(find.byType(DrinkListRow))
    .where((row) => row.selected);

DrinkListRow _markedRow(WidgetTester tester) => _markedRows(tester).single;

AppButton _nextButton(WidgetTester tester) {
  return tester.widget<AppButton>(
    find.ancestor(of: find.text('다음'), matching: find.byType(AppButton)),
  );
}

class _PendingGateway with SearchManyByOne {
  final reply = Completer<CatalogMatches>();

  @override
  Future<CatalogMatches> search(
    String query, {
    int offset = 0,
    DrinkType? kind,
  }) => reply.future;
}
