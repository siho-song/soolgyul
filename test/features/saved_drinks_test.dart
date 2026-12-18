import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/errors/connection_failure.dart';
import 'package:soolgyul/src/app/app_flow.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/profile/presentation/saved_drinks_screen.dart';
import 'package:soolgyul/src/features/taste_fit/data/saved_drinks_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/contract_saved_drinks_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/contract_taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/taste_fit_detail_screen.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_save_button.dart';
import 'package:soolgyul/src/navigation/app_route.dart';
import 'package:soolgyul/src/navigation/app_router.dart';
import 'package:soolgyul/src/widgets/app_filter_chip.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';

import '../support/fake_search.dart';
import '../support/fake_share.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart'
    show ShareWords;
import '../support/app_test_harness.dart';
import '../support/app_icon_finder.dart';

const _balvenie = CatalogDrink(
  id: 'balvenie-12',
  displayName: '발베니 더블우드 12년',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트 위스키',
  abvPercent: 40,
);
const _dassai = CatalogDrink(
  id: 'dassai-45',
  displayName: '닷사이 준마이 다이긴죠 45',
  category: DrinkCategory.sake,
  styleLabel: '사케',
);

// A rosé: the catalog files it under wine, the app under no wine sheet.
const _rose = CatalogDrink(
  id: 'whispering-angel',
  displayName: '위스퍼링 엔젤 로제',
  category: DrinkCategory.other,
  categoryKey: 'wine',
  styleKey: 'rose_wine',
);
const _makgeolli = CatalogDrink(
  id: 'boksoondoga',
  displayName: '복순도가 손막걸리',
  category: DrinkCategory.koreanTraditional,
  categoryKey: 'korean_traditional',
);
// A bottle of a 주종 this version of the app does not list.
const _unfiled = CatalogDrink(
  id: 'unfiled',
  displayName: '이름 모를 술',
  category: DrinkCategory.other,
);

/// The bottles on the list, top to bottom.
List<String> _listed(WidgetTester tester) {
  final list = find.byKey(const ValueKey<String>('saved-drinks-list'));
  if (list.evaluate().isEmpty) return const <String>[];
  final names = <(double, String)>[
    for (final drink in const <CatalogDrink>[
      _balvenie,
      _dassai,
      _rose,
      _makgeolli,
      _unfiled,
    ])
      for (final row
          in find
              .descendant(of: list, matching: find.text(drink.displayName))
              .evaluate())
        (tester.getTopLeft(find.byWidget(row.widget)).dy, drink.displayName),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return <String>[for (final (_, name) in names) name];
}

Future<void> _chooseChip(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey<String>('saved-drinks-filter-$key')));
  await tester.pumpAndSettle();
}

/// The labels of the chips drawn as chosen.
List<String> _chosenChips(WidgetTester tester) => <String>[
  for (final chip in tester.widgetList<AppFilterChip>(
    find.byType(AppFilterChip),
  ))
    if (chip.selected) chip.label,
];

/// Keeps the saved bottles in a list, newest first, and lists them as the
/// server does, each with its face in [badges] (none for one not in it),
/// keeping what was asked.
class _Saved with FitRowsByJudging implements SavedDrinksGateway {
  _Saved([List<CatalogDrink> drinks = const <CatalogDrink>[]])
    : drinks = <CatalogDrink>[...drinks];

  final List<CatalogDrink> drinks;
  final List<int> offsets = <int>[];
  final List<String?> kinds = <String?>[];
  int pageSize = 30;
  bool failFetch = false;
  bool failWrite = false;
  bool hasCards = true;
  Map<String, TasteFitBadge> badges = const <String, TasteFitBadge>{};
  bool failLoad = false;

  /// Holds a save until it is completed.
  Completer<void>? hold;

  /// What a failed save or unsave fails with.
  Object writeFailure = StateError('offline');

  /// The bottle the fit page is showing, to save by its id.
  CatalogDrink? shown;

  /// The bottles taken out, to save again by their id.
  final Map<String, CatalogDrink> _taken = <String, CatalogDrink>{};

  @override
  List<CatalogDrink> get savedRows => drinks;
  @override
  int get savedPageSize => pageSize;

  @override
  Future<TasteFitResponse> judge(List<String> productIds) async =>
      TasteFitResponse(
        hasCards: hasCards,
        verdicts: <String, TasteFitVerdict>{
          for (final id in productIds)
            if (badges[id] case final badge?)
              id: fitVerdict(id, badge, headline: '딱 맞는 PICK !'),
        },
      );

  @override
  Future<SavedFitPage> saved({int offset = 0, String? kind}) {
    offsets.add(offset);
    kinds.add(kind);
    if (failFetch) throw const TasteFitGatewayException();
    return super.saved(offset: offset, kind: kind);
  }

  @override
  Future<bool> isSaved(String drinkId) async {
    if (failLoad) throw StateError('offline');
    return drinks.any((drink) => drink.id == drinkId);
  }

  @override
  Future<void> save(String drinkId) async {
    await hold?.future;
    if (failWrite) throw writeFailure;
    drinks.insert(0, _taken.remove(drinkId) ?? shown!);
  }

  @override
  Future<void> unsave(String drinkId) async {
    if (failWrite) throw writeFailure;
    for (final drink in drinks.where((drink) => drink.id == drinkId)) {
      _taken[drink.id] = drink;
    }
    drinks.removeWhere((drink) => drink.id == drinkId);
  }
}

/// The face on the row of the bottle named [name]; null when it has none.
TasteFitBadge? _faceOf(WidgetTester tester, String name) {
  final row = find.ancestor(
    of: find.text(name),
    matching: find.byType(InkWell),
  );
  final face = find.descendant(
    of: row.first,
    matching: find.byType(TasteFitRowBadge),
  );
  return face.evaluate().isEmpty
      ? null
      : tester.widget<TasteFitRowBadge>(face).badge;
}

Finder get _heart =>
    find.byKey(const ValueKey<String>('taste-fit-save-button'));

/// What the save button on a fit page is read aloud as.
String? _saveMeaning(WidgetTester tester) =>
    tester.widget<Semantics>(_heart).properties.label;

/// The filled heart on the row of [drink] in 내 술 저장고.
Finder _rowHeart(CatalogDrink drink) =>
    find.byKey(ValueKey<String>('saved-drinks-remove-${drink.id}'));

const _emptyWords = '내 술 저장고에 아직 술이 없어요.\n마음에 드는 술을 찾아 하트를 눌러 저장해 보세요.';

void main() {
  group('ContractSavedDrinksGateway', () {
    late List<(String, Map<String, Object?>)> calls;
    late ContractSavedDrinksGateway gateway;
    Object? reply;

    setUp(() {
      calls = <(String, Map<String, Object?>)>[];
      reply = null;
      gateway = ContractSavedDrinksGateway(
        SoolgyulApi((route, body, {query = const {}}) async {
          calls.add((route.name, body));
          return reply;
        }, server: Uri.parse('https://example.supabase.co')),
      );
    });

    test(
      'a page comes through the contract as Drinks with their verdicts',
      () async {
        final asked = <(String, Map<String, String>)>[];
        final fit = ContractTasteFitGateway(
          SoolgyulApi((route, body, {query = const {}}) async {
            asked.add((route.name, query));
            return <String, Object?>{
              'has_cards': true,
              'no_cards_note': null,
              'total': 31,
              'rows': <Object?>[
                <String, Object?>{
                  'drink': <String, Object?>{
                    'id': 'balvenie-12',
                    'name': '발베니 더블우드 12년',
                    'name_en': 'Balvenie DoubleWood 12',
                    'category': 'whisky',
                    'category_key': 'whisky',
                    'style_key': 'single_malt',
                    'style_label': '싱글 몰트 위스키',
                    'abv': 40,
                    'country_code': 'GB',
                    'region': '스페이사이드',
                    'photo_url':
                        '/storage/v1/object/public/alcohol-product-images/whisky/balvenie.webp',
                  },
                  'verdict': fitVerdict(
                    'balvenie-12',
                    TasteFitBadge.star,
                  ).toJson(),
                },
              ],
            };
          }, server: Uri.parse('https://example.supabase.co')),
        );
        final page = await fit.saved(offset: 30, kind: 'whisky');

        expect(page.total, 31);
        final row = page.rows.single;
        expect(row.drink.id, 'balvenie-12');
        expect(row.drink.category, DrinkCategory.whisky);
        expect(
          row.drink.photoUrl,
          'https://example.supabase.co/storage/v1/object/public/'
          'alcohol-product-images/whisky/balvenie.webp',
        );
        expect(row.verdict.badge, TasteFitBadge.star);
        expect(asked.single.$1, 'taste-fit/saved');
        expect(asked.single.$2, <String, String>{
          'offset': '30',
          'kind': 'whisky',
        });
      },
    );

    test('a save sends only the drink; the server judges its badge', () async {
      await gateway.save('balvenie-12');
      await gateway.unsave('balvenie-12');

      expect(calls, [
        _call('save-drink', <String, Object?>{'drink_id': 'balvenie-12'}),
        _call('soolgyul_unsave_my_drink', <String, Object?>{
          'p_drink_id': 'balvenie-12',
        }),
      ]);
    });

    test('whether a bottle is saved is asked of the server by name', () async {
      reply = true;
      expect(await gateway.isSaved('balvenie-12'), isTrue);
      expect(
        calls.single,
        _call('soolgyul_is_my_drink_saved', <String, Object?>{
          'p_drink_id': 'balvenie-12',
        }),
      );

      reply = false;
      expect(await gateway.isSaved('dassai-45'), isFalse);
    });
  });

  group('TasteFitSaveButton', () {
    Future<void> pumpButton(
      WidgetTester tester,
      _Saved gateway, {
      VoidCallback? onChanged,
    }) async {
      gateway.shown = _balvenie;
      await pumpTestScreen(
        tester,
        TasteFitSaveButton(
          drinkId: _balvenie.id,
          gateway: gateway,
          onChanged: onChanged,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the heart saves and takes out again', (tester) async {
      final gateway = _Saved();
      var changes = 0;
      await pumpButton(tester, gateway, onChanged: () => changes++);
      expect(_saveMeaning(tester), '내 술 저장고에 저장');
      expect(find.text('내 술 저장고에 저장'), findsOneWidget);
      expect(findAppIcon(AppIconAsset.heart), findsOneWidget);

      await tester.tap(_heart);
      await tester.pumpAndSettle();
      expect(gateway.drinks.single.id, _balvenie.id);
      expect(_saveMeaning(tester), '내 술 저장고에서 빼기');
      // Saved, the button says so with a full heart.
      expect(find.text('저장했어요'), findsOneWidget);
      expect(findAppIcon(AppIconAsset.heartFill), findsOneWidget);
      // The reader is told where the bottle went, and that it was taken
      // out again.
      const kept = '내 술 저장고에 저장했어요';
      expect(find.text(kept), findsOneWidget);

      await tester.tap(_heart);
      await tester.pumpAndSettle();
      expect(find.text(kept), findsNothing);
      expect(find.text('내 술 저장고에서 뺐어요.'), findsOneWidget);
      expect(gateway.drinks, isEmpty);
      expect(_saveMeaning(tester), '내 술 저장고에 저장');
      expect(changes, 2);
    });

    testWidgets('a saved bottle opens with a filled heart', (tester) async {
      await pumpButton(tester, _Saved(const <CatalogDrink>[_balvenie]));
      expect(_saveMeaning(tester), '내 술 저장고에서 빼기');
      expect(findAppIcon(AppIconAsset.heartFill), findsOneWidget);
    });

    testWidgets(
      'a save the server refuses says so and leaves the heart empty',
      (tester) async {
        final gateway = _Saved()..failWrite = true;
        var changes = 0;
        await pumpButton(tester, gateway, onChanged: () => changes++);

        await tester.tap(_heart);
        await tester.pumpAndSettle();
        expect(find.text('저장하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
        expect(_saveMeaning(tester), '내 술 저장고에 저장');
        expect(changes, 0);

        // The same save over a dead connection says the connection.
        gateway.writeFailure = ConnectionFailure('no route');
        await tester.tap(_heart);
        await tester.pumpAndSettle();
        expect(
          find.text('네트워크 연결이 불안정해요. 연결을 확인한 뒤 다시 시도해 주세요.'),
          findsOneWidget,
        );
        expect(find.textContaining('담지 못했어요'), findsNothing);
      },
    );

    testWidgets(
      'a removal the server refuses says so and leaves the heart filled',
      (tester) async {
        final gateway = _Saved(const <CatalogDrink>[_balvenie])
          ..failWrite = true;
        await pumpButton(tester, gateway);

        await tester.tap(_heart);
        await tester.pumpAndSettle();
        expect(find.text('빼지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
        expect(_saveMeaning(tester), '내 술 저장고에서 빼기');
        expect(gateway.drinks, hasLength(1));
      },
    );

    testWidgets('a heart whose state could not be read reads it again when '
        'pressed and saves the bottle, or says it could not', (tester) async {
      final gateway = _Saved()..failLoad = true;
      await pumpButton(tester, gateway);
      expect(_saveMeaning(tester), '저장 상태 다시 확인');

      await tester.tap(_heart);
      await tester.pumpAndSettle();
      expect(find.text('저장하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      expect(_saveMeaning(tester), '저장 상태 다시 확인');
      expect(gateway.drinks, isEmpty);

      gateway.failLoad = false;
      await tester.tap(_heart);
      await tester.pumpAndSettle();
      expect(gateway.drinks.single.id, _balvenie.id);
      expect(_saveMeaning(tester), '내 술 저장고에서 빼기');
      expect(find.text('내 술 저장고에 저장했어요'), findsOneWidget);
    });

    testWidgets('a heart whose state could not be read, pressed on a saved '
        'bottle, only fills', (tester) async {
      final gateway = _Saved(const <CatalogDrink>[_balvenie])..failLoad = true;
      await pumpButton(tester, gateway);
      gateway.failLoad = false;
      await tester.tap(_heart);
      await tester.pumpAndSettle();
      expect(gateway.drinks, hasLength(1));
      expect(_saveMeaning(tester), '내 술 저장고에서 빼기');
    });

    for (final fails in <bool>[false, true]) {
      testWidgets('a save answered after the page was left is still told '
          '(${fails ? 'failed' : 'saved'})', (tester) async {
        final gateway = _Saved()
          ..shown = _balvenie
          ..hold = Completer<void>()
          ..failWrite = fails;
        useTestViewport(tester);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(),
                          body: TasteFitSaveButton(
                            drinkId: _balvenie.id,
                            gateway: gateway,
                          ),
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(_heart);
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('open'), findsOneWidget);

        gateway.hold!.complete();
        await tester.pumpAndSettle();
        expect(
          find.text(fails ? '저장하지 못했어요. 다시 시도해 주세요.' : '내 술 저장고에 저장했어요'),
          findsOneWidget,
        );
      });
    }
  });

  group('SavedDrinksScreen', () {
    testWidgets('lists the saved bottles and opens the one tapped', (
      tester,
    ) async {
      final opened = <CatalogDrink>[];
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(
          gateway: _Saved(const <CatalogDrink>[_dassai, _balvenie]),
          onOpen: opened.add,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('닷사이 준마이 다이긴죠 45')).dy,
        lessThan(tester.getTopLeft(find.text('발베니 더블우드 12년')).dy),
      );
      await tester.tap(find.text('발베니 더블우드 12년'));
      expect(opened.single.id, _balvenie.id);
    });

    testWidgets('each row shows its face left of its heart', (tester) async {
      final saved = _Saved(const <CatalogDrink>[_dassai, _balvenie])
        ..badges = <String, TasteFitBadge>{
          _dassai.id: TasteFitBadge.star,
          _balvenie.id: TasteFitBadge.caution,
        };
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(gateway: saved, savedDrinks: saved, onOpen: (_) {}),
      );
      await tester.pumpAndSettle();

      expect(_faceOf(tester, _dassai.displayName), TasteFitBadge.star);
      expect(_faceOf(tester, _balvenie.displayName), TasteFitBadge.caution);
      final row = find.ancestor(
        of: find.text(_dassai.displayName),
        matching: find.byType(InkWell),
      );
      final face = find.descendant(
        of: row.first,
        matching: find.byType(TasteFitRowBadge),
      );
      final heart = find.descendant(
        of: row.first,
        matching: _rowHeart(_dassai),
      );
      expect(
        tester.getTopRight(face).dx,
        lessThanOrEqualTo(tester.getTopLeft(heart).dx),
      );
      // The heart ends the row, in place of the chevron.
      expect(
        find.descendant(
          of: row.first,
          matching: findAppIcon(AppIconAsset.next),
        ),
        findsNothing,
      );
    });

    testWidgets('the faces follow the cards after a new record', (
      tester,
    ) async {
      final saved = _Saved(const <CatalogDrink>[_balvenie])
        ..badges = <String, TasteFitBadge>{_balvenie.id: TasteFitBadge.star};
      Widget screen(int recordsRevision) => SavedDrinksScreen(
        gateway: saved,
        recordsRevision: recordsRevision,
        onOpen: (_) {},
      );
      await pumpTestScreen(tester, screen(0));
      await tester.pumpAndSettle();
      expect(_faceOf(tester, _balvenie.displayName), TasteFitBadge.star);

      saved.badges = <String, TasteFitBadge>{
        _balvenie.id: TasteFitBadge.neutral,
      };
      await pumpTestScreen(tester, screen(1));
      await tester.pumpAndSettle();
      expect(_faceOf(tester, _balvenie.displayName), TasteFitBadge.neutral);
      // The list came again, with the faces on it.
      expect(saved.offsets, <int>[0, 0]);
    });

    testWidgets('rows stay without faces when there is nothing to show', (
      tester,
    ) async {
      for (final saved in <_Saved>[
        // No cards to judge by.
        _Saved(const <CatalogDrink>[_balvenie])
          ..badges = <String, TasteFitBadge>{_balvenie.id: TasteFitBadge.star}
          ..hasCards = false,
        // A kind the reader never recorded.
        _Saved(
          const <CatalogDrink>[_balvenie],
        )..badges = <String, TasteFitBadge>{_balvenie.id: TasteFitBadge.noInfo},
      ]) {
        await pumpTestScreen(
          tester,
          SavedDrinksScreen(key: UniqueKey(), gateway: saved, onOpen: (_) {}),
        );
        await tester.pumpAndSettle();
        expect(find.text(_balvenie.displayName), findsOneWidget);
        expect(find.byType(TasteFitBadgeIcon), findsNothing);
      }
    });

    testWidgets('an empty list says where the heart is and goes there', (
      tester,
    ) async {
      var found = 0;
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(
          gateway: _Saved(),
          onOpen: (_) {},
          onFindDrinks: () => found++,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_emptyWords), findsOneWidget);
      expect(find.text('총 0개'), findsOneWidget);
      final button = find.byKey(const ValueKey<String>('saved-drinks-find'));
      expect(
        find.descendant(of: button, matching: find.text('내게 맞는 술 찾기')),
        findsOneWidget,
      );
      // The button sits under the words.
      expect(
        tester.getTopLeft(button).dy,
        greaterThan(tester.getBottomLeft(find.text(_emptyWords)).dy),
      );
      await tester.tap(button);
      expect(found, 1);
    });

    testWidgets('the count line counts every bottle, or those of the chip', (
      tester,
    ) async {
      final gateway = _Saved(<CatalogDrink>[
        _dassai,
        for (var index = 0; index < 24; index++)
          CatalogDrink(
            id: 'drink-$index',
            displayName: '테스트 술 $index',
            category: DrinkCategory.whisky,
          ),
      ])..pageSize = 20;
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(gateway: gateway, onOpen: (_) {}),
      );
      await tester.pumpAndSettle();
      // 전체 counts the pages not yet asked for too.
      expect(find.text('총 25개'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('총 25개')).dy,
        lessThan(tester.getTopLeft(find.text(_dassai.displayName)).dy),
      );

      await _chooseChip(tester, 'sake');
      expect(find.text('총 1개'), findsOneWidget);
      await _chooseChip(tester, 'wine');
      expect(find.text('총 0개'), findsOneWidget);
      expect(find.text(_emptyWords), findsOneWidget);
    });

    testWidgets('a row\'s heart takes the bottle out and 실행 취소 puts it '
        'back', (tester) async {
      final gateway = _Saved(const <CatalogDrink>[_dassai, _balvenie])
        ..badges = <String, TasteFitBadge>{_balvenie.id: TasteFitBadge.caution};
      final opened = <CatalogDrink>[];
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(
          gateway: gateway,
          savedDrinks: gateway,
          onOpen: opened.add,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('총 2개'), findsOneWidget);
      expect(find.byTooltip('내 술 저장고에서 빼기'), findsNWidgets(2));

      await tester.tap(_rowHeart(_balvenie));
      await tester.pumpAndSettle();
      // Asked nothing, and the row did not open.
      expect(opened, isEmpty);
      expect(gateway.drinks.map((drink) => drink.id), <String>[_dassai.id]);
      expect(_listed(tester), <String>[_dassai.displayName]);
      expect(find.text('총 1개'), findsOneWidget);
      expect(find.text('내 술 저장고에서 뺐어요.'), findsOneWidget);

      await tester.tap(find.text('실행 취소'));
      await tester.pumpAndSettle();
      expect(find.text('내 술 저장고에 다시 저장했어요.'), findsOneWidget);
      // Saved again, it comes back as the newest, with its face.
      expect(_faceOf(tester, _balvenie.displayName), TasteFitBadge.caution);
      expect(_listed(tester), <String>[
        _balvenie.displayName,
        _dassai.displayName,
      ]);
      expect(find.text('총 2개'), findsOneWidget);
    });

    testWidgets('a removal or an undo the server refuses says which', (
      tester,
    ) async {
      final gateway = _Saved(const <CatalogDrink>[_dassai, _balvenie])
        ..failWrite = true;
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(
          gateway: gateway,
          savedDrinks: gateway,
          onOpen: (_) {},
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(_rowHeart(_balvenie));
      await tester.pumpAndSettle();
      expect(find.text('빼지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      expect(_listed(tester), hasLength(2));

      gateway.failWrite = false;
      await tester.tap(_rowHeart(_balvenie));
      await tester.pumpAndSettle();
      expect(_listed(tester), <String>[_dassai.displayName]);
      gateway.failWrite = true;
      await tester.tap(find.text('실행 취소'));
      await tester.pumpAndSettle();
      expect(find.text('저장하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      expect(_listed(tester), <String>[_dassai.displayName]);
    });

    testWidgets('실행 취소 still puts the bottle back after the screen is left', (
      tester,
    ) async {
      final gateway = _Saved(const <CatalogDrink>[_dassai, _balvenie]);
      useTestViewport(tester, defaultAppTestViewport);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        body: SavedDrinksScreen(
                          gateway: gateway,
                          savedDrinks: gateway,
                          onOpen: (_) {},
                        ),
                      ),
                    ),
                  ),
                  child: const Text('열기'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(_rowHeart(_balvenie));
      await tester.pumpAndSettle();
      expect(find.text('내 술 저장고에서 뺐어요.'), findsOneWidget);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(SavedDrinksScreen), findsNothing);
      await tester.tap(find.text('실행 취소'));
      await tester.pumpAndSettle();
      expect(gateway.drinks.map((drink) => drink.id), contains(_balvenie.id));
      expect(find.text('내 술 저장고에 다시 저장했어요.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pulling the list down reads it again, keeping the rows when '
        'it cannot', (tester) async {
      final gateway = _Saved(const <CatalogDrink>[_balvenie]);
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(gateway: gateway, onOpen: (_) {}),
      );
      await tester.pumpAndSettle();
      expect(gateway.offsets, <int>[0]);

      // Saved elsewhere meanwhile.
      gateway.drinks.insert(0, _dassai);
      await tester.fling(
        find.text(_balvenie.displayName),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(gateway.offsets, <int>[0, 0]);
      expect(_listed(tester), <String>[
        _dassai.displayName,
        _balvenie.displayName,
      ]);
      expect(find.text('총 2개'), findsOneWidget);

      gateway.failFetch = true;
      await tester.fling(
        find.text(_balvenie.displayName),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(_listed(tester), hasLength(2));
      expect(
        find.text('내 술 저장고를 새로 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'),
        findsOneWidget,
      );

      // An empty list can be pulled too.
      gateway
        ..failFetch = false
        ..drinks.clear();
      await tester.fling(
        find.text(_balvenie.displayName),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text(_emptyWords), findsOneWidget);
      gateway.drinks.add(_balvenie);
      await tester.fling(find.text(_emptyWords), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(_listed(tester), <String>[_balvenie.displayName]);
    });

    testWidgets('a list that did not load can be asked for again', (
      tester,
    ) async {
      final gateway = _Saved(const <CatalogDrink>[_balvenie])..failFetch = true;
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(gateway: gateway, onOpen: (_) {}),
      );
      await tester.pumpAndSettle();
      expect(find.text('내 술 저장고를 불러오지 못했어요'), findsOneWidget);

      gateway.failFetch = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.text('발베니 더블우드 12년'), findsOneWidget);
    });

    testWidgets('the next page is asked for at the end of the list', (
      tester,
    ) async {
      final gateway = _Saved(<CatalogDrink>[
        for (var index = 0; index < 25; index++)
          CatalogDrink(
            id: 'drink-$index',
            displayName: '테스트 술 $index',
            category: DrinkCategory.whisky,
          ),
      ])..pageSize = 20;
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(gateway: gateway, onOpen: (_) {}),
      );
      await tester.pumpAndSettle();
      expect(gateway.offsets, <int>[0]);

      await tester.dragUntilVisible(
        find.text('테스트 술 24'),
        // The list's own scroll, not the chips' sideways one above it.
        find.ancestor(
          of: find.byKey(const ValueKey<String>('saved-drinks-list')),
          matching: find.byType(Scrollable),
        ),
        const Offset(0, -400),
        maxIteration: 30,
      );
      await tester.pumpAndSettle();
      expect(gateway.offsets, <int>[0, 20]);
    });

    testWidgets('the chips keep the bottles of one 주종, one chip at a time', (
      tester,
    ) async {
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(
          gateway: _Saved(const <CatalogDrink>[
            _dassai,
            _balvenie,
            _rose,
            _makgeolli,
            _unfiled,
          ]),
          onOpen: (_) {},
        ),
      );
      await tester.pumpAndSettle();

      // 전체 first, then each 주종 in the app's one order.
      expect(
        tester.widgetList<AppFilterChip>(find.byType(AppFilterChip)).map((
          chip,
        ) {
          return (chip.label, chip.selected);
        }),
        <(String, bool)>[
          ('전체', true),
          ('와인', false),
          ('위스키', false),
          ('사케', false),
          ('전통주', false),
        ],
      );
      expect(_listed(tester), <String>[
        _dassai.displayName,
        _balvenie.displayName,
        _rose.displayName,
        _makgeolli.displayName,
        _unfiled.displayName,
      ]);

      await _chooseChip(tester, 'whisky');
      expect(_listed(tester), <String>[_balvenie.displayName]);
      expect(_chosenChips(tester), <String>['위스키']);
      // A rosé is a wine, though no wine question sheet is its own.
      await _chooseChip(tester, 'wine');
      expect(_listed(tester), <String>[_rose.displayName]);
      expect(_chosenChips(tester), <String>['와인']);
      await _chooseChip(tester, 'korean_traditional');
      expect(_listed(tester), <String>[_makgeolli.displayName]);
      await _chooseChip(tester, 'sake');
      expect(_listed(tester), <String>[_dassai.displayName]);
      // A bottle of no 주종 the app lists shows under 전체 only.
      await _chooseChip(tester, 'all');
      expect(_listed(tester), hasLength(5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a chip with no bottle says what an empty list says', (
      tester,
    ) async {
      const empty = _emptyWords;
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(
          gateway: _Saved(const <CatalogDrink>[_balvenie]),
          onOpen: (_) {},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(empty), findsNothing);

      await _chooseChip(tester, 'sake');
      expect(find.text(empty), findsOneWidget);
      expect(_listed(tester), isEmpty);
      // The chips stay, to choose another.
      await _chooseChip(tester, 'whisky');
      expect(find.text(empty), findsNothing);
      expect(_listed(tester), <String>[_balvenie.displayName]);

      // Nothing saved at all: the same words under the same chips.
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(key: UniqueKey(), gateway: _Saved(), onOpen: (_) {}),
      );
      await tester.pumpAndSettle();
      expect(find.text(empty), findsOneWidget);
      expect(find.byType(AppFilterChip), findsNWidgets(5));
    });

    testWidgets('a chosen 주종 is asked of the server, and asked again when '
        'it did not come', (tester) async {
      final gateway = _Saved(<CatalogDrink>[
        for (var index = 0; index < 45; index++)
          CatalogDrink(
            id: 'drink-$index',
            displayName: '테스트 술 $index',
            category: DrinkCategory.whisky,
          ),
        _dassai,
      ])..pageSize = 20;
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(gateway: gateway, onOpen: (_) {}),
      );
      await tester.pumpAndSettle();

      gateway.failFetch = true;
      await _chooseChip(tester, 'sake');
      expect(find.textContaining('내 술 저장고에 아직 술이 없어요.'), findsNothing);
      expect(find.text('내 술 저장고를 불러오지 못했어요'), findsOneWidget);

      gateway.failFetch = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      // The one sake was saved first; the server finds it at once.
      expect(_listed(tester), <String>[_dassai.displayName]);
      expect(gateway.kinds, <String?>[null, 'sake', 'sake']);
      expect(gateway.offsets, <int>[0, 0, 0]);
    });

    testWidgets('a later page that fails under shown bottles says so and '
        'retries', (tester) async {
      final gateway = _Saved(<CatalogDrink>[
        _dassai,
        for (var index = 0; index < 25; index++)
          CatalogDrink(
            id: 'drink-$index',
            displayName: '테스트 술 $index',
            category: DrinkCategory.sake,
          ),
      ])..pageSize = 20;
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(gateway: gateway, onOpen: (_) {}),
      );
      await tester.pumpAndSettle();

      gateway.failFetch = true;
      await tester.dragUntilVisible(
        find.text('테스트 술 18'),
        find.ancestor(
          of: find.byKey(const ValueKey<String>('saved-drinks-list')),
          matching: find.byType(Scrollable),
        ),
        const Offset(0, -400),
        maxIteration: 30,
      );
      await tester.pumpAndSettle();
      // The end of the list asks for the next page, each time it is reached.
      expect(gateway.offsets.first, 0);
      expect(gateway.offsets.skip(1), isNotEmpty);
      expect(gateway.offsets.skip(1), everyElement(20));
      final notice = find.byKey(
        const ValueKey<String>('saved-drinks-more-error'),
      );
      await tester.ensureVisible(notice);
      expect(find.text('내 술 저장고를 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'), findsOneWidget);

      gateway.failFetch = false;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
      expect(find.text('테스트 술 24', skipOffstage: false), findsOneWidget);
    });

    testWidgets('a bottle taken out leaves the list under its chip too', (
      tester,
    ) async {
      final gateway = _Saved(const <CatalogDrink>[_dassai, _balvenie]);
      Widget screen(int revision) => SavedDrinksScreen(
        gateway: gateway,
        revision: revision,
        onOpen: (_) {},
      );
      await pumpTestScreen(tester, screen(0));
      await tester.pumpAndSettle();
      await _chooseChip(tester, 'whisky');
      expect(_listed(tester), <String>[_balvenie.displayName]);

      // Its heart was taken off on the fit page.
      await gateway.unsave(_balvenie.id);
      await pumpTestScreen(tester, screen(1));
      await tester.pumpAndSettle();
      expect(_chosenChips(tester), <String>['위스키']);
      expect(_listed(tester), isEmpty);
      expect(find.textContaining('내 술 저장고에 아직 술이 없어요.'), findsOneWidget);
    });

    testWidgets('the chips and rows fit a narrow phone and large letters', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final saved = _Saved(const <CatalogDrink>[_dassai, _balvenie])
        ..badges = <String, TasteFitBadge>{
          _dassai.id: TasteFitBadge.unfamiliar,
          _balvenie.id: TasteFitBadge.caution,
        };
      await pumpTestScreen(
        tester,
        SavedDrinksScreen(
          // Each row ends on a face and a heart.
          gateway: saved,
          savedDrinks: saved,
          onOpen: (_) {},
        ),
        viewport: const Size(360, 640),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The row scrolls sideways to its last chip.
      const last = ValueKey<String>('saved-drinks-filter-korean_traditional');
      await tester.ensureVisible(find.byKey(last));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(last));
      await tester.pumpAndSettle();
      expect(_chosenChips(tester), <String>['전통주']);
      expect(tester.takeException(), isNull);
    });
  });

  Future<void> pumpFitPage(
    WidgetTester tester, {
    FakeShare? share,
    FakeShareCardSender? sender,
  }) async {
    final gateway = _Saved(const <CatalogDrink>[_balvenie])
      ..shown = _balvenie
      ..badges = <String, TasteFitBadge>{_balvenie.id: TasteFitBadge.star};
    final router = AppRouter(
      initialRoute: AppRoute.profile,
      child: AppFlow(
        initialRoute: AppRoute.profile,
        savedDrinksGateway: gateway,
        tasteFitGateway: gateway,
        shareGateway: share,
        shareCardSender: sender,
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
            fallback: AppRoute.profile,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 술 저장고'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('발베니 더블우드 12년'));
    await tester.pumpAndSettle();
    expect(router.currentRoute, AppRoute.tasteFitDetail);
  }

  testWidgets('a member can recommend the bottle on its fit page', (
    tester,
  ) async {
    final share = FakeShare()
      ..cards['balvenie-12'] = testShareCard(
        '1',
        name: '발베니 더블우드 12년',
        quote: null,
        drinkOnly: true,
      );
    final sender = FakeShareCardSender();
    await pumpFitPage(tester, share: share, sender: sender);
    final icon = find.byKey(const ValueKey<String>('fit-share'));
    expect(icon, findsOneWidget);
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(share.done, contains('card:balvenie-12'));
    expect(find.text(ShareWords.composerTitle), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey<String>('share-message')),
      '너한테 맞을 듯',
    );
    await tester.tap(find.byKey(const ValueKey<String>('share-send')));
    await tester.pumpAndSettle();
    expect(share.links.single.id, 'drink-1');
    expect(share.links.single.message, '너한테 맞을 듯');
    expect(sender.sent.single.card.recordId, isNull);
  });

  testWidgets('without a share gateway the fit page has no share icon', (
    tester,
  ) async {
    await pumpFitPage(tester);
    expect(find.byKey(const ValueKey<String>('fit-share')), findsNothing);
  });

  testWidgets(
    'a bottle saved on its fit page shows in 내 술 저장고, with its count',
    (tester) async {
      final gateway = _Saved(const <CatalogDrink>[_balvenie])
        ..shown = _balvenie
        ..badges = <String, TasteFitBadge>{_balvenie.id: TasteFitBadge.star};
      final router = AppRouter(
        initialRoute: AppRoute.profile,
        child: AppFlow(
          initialRoute: AppRoute.profile,
          savedDrinksGateway: gateway,
          tasteFitGateway: gateway,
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
              fallback: AppRoute.profile,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('내 술 저장고'));
      await tester.pumpAndSettle();
      expect(router.currentRoute, AppRoute.savedDrinks);

      // A row opens the bottle's fit page, which asks for the verdict itself.
      await tester.tap(find.text('발베니 더블우드 12년'));
      await tester.pumpAndSettle();
      expect(router.currentRoute, AppRoute.tasteFitDetail);
      expect(find.byType(TasteFitDetailScreen), findsOneWidget);
      expect(_saveMeaning(tester), '내 술 저장고에서 빼기');

      await tester.tap(_heart);
      await tester.pumpAndSettle();
      expect(gateway.drinks, isEmpty);
      // Saved again; the server judges the verdict kept with it.
      await tester.tap(_heart);
      await tester.pumpAndSettle();
      expect(gateway.drinks.single.id, _balvenie.id);
      await tester.tap(_heart);
      await tester.pumpAndSettle();

      router.pop();
      await tester.pumpAndSettle();
      expect(router.currentRoute, AppRoute.savedDrinks);
      expect(find.textContaining('내 술 저장고에 아직 술이 없어요.'), findsOneWidget);

      // The empty list's button opens the search the home's 술 검색 opens,
      // and back comes here again.
      await tester.tap(find.byKey(const ValueKey<String>('saved-drinks-find')));
      await tester.pumpAndSettle();
      expect(router.currentRoute, AppRoute.tasteFitSearch);
      router.pop();
      await tester.pumpAndSettle();
      expect(router.currentRoute, AppRoute.savedDrinks);
    },
  );
}

/// A call sent through the contract: the operation's route and its body.
Matcher _call(String name, Map<String, Object?> body) =>
    isA<(String, Map<String, Object?>)>()
        .having((call) => call.$1, 'route', name)
        .having((call) => call.$2, 'body', body);
