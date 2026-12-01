import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/errors/error_report.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/catalog/data/contract_catalog_search_gateway.dart';

// The catalog comes through the contract's operations: every drink is the
// contract's Drink, its category and photo decided by the server, and what
// to say about a search and whether more pages follow are the server's.

/// A drink as the server answers it.
Map<String, Object?> _drink(
  String id,
  String name, {
  String category = 'whisky',
  String? photo,
}) => <String, Object?>{
  'id': id,
  'name': name,
  'name_en': null,
  'category': category,
  'category_key': category == 'sparkling_wine' ? 'wine' : category,
  'style_key': null,
  'style_label': null,
  'abv': null,
  'country_code': null,
  'region': null,
  'photo_url': photo,
};

/// The operations the gateway sent, and the answer it gets.
class _Server {
  final List<(String, Map<String, Object?>)> calls =
      <(String, Map<String, Object?>)>[];
  Object? Function(String name) answer = (_) => null;

  SoolgyulApi get api => SoolgyulApi((route, body, {query = const {}}) async {
    calls.add((route.name, body));
    final reply = answer(route.name);
    if (reply is Exception || reply is Error) throw reply!;
    return reply;
  }, server: Uri.parse('https://example.supabase.co'));
}

void main() {
  late _Server server;
  late ContractCatalogSearchGateway gateway;

  setUp(() {
    server = _Server();
    gateway = ContractCatalogSearchGateway(server.api);
  });

  test('search answers the page, its note and whether more follow, as the '
      'server said', () async {
    server.answer = (_) => <String, Object?>{
      'drinks': <Object?>[
        <String, Object?>{
          ..._drink(
            '10000000-0000-4000-8000-000000000001',
            '테스트 스파클링 와인',
            category: 'sparkling_wine',
            photo:
                '/storage/v1/object/public/alcohol-product-images/wine/a.webp',
          ),
          'name_en': 'Test Sparkling Wine',
          'style_label': '스파클링 와인',
          'abv': 11.5,
          'country_code': 'FR',
          'region': '몽타뉴 드 랭스',
        },
      ],
      'note': '입력하신 이름과 비슷한 술이에요.',
      'guesses': true,
      'has_more': true,
    };

    final results = await gateway.search(' 스파클링 ', offset: 40);

    expect(server.calls, [
      _call('soolgyul_search_catalog', <String, Object?>{
        'p_query': '스파클링',
        'p_offset': 40,
      }),
    ]);
    expect(results.note, '입력하신 이름과 비슷한 술이에요.');
    expect(results.hasMore, isTrue);
    final drink = results.single;
    expect(drink.category, DrinkCategory.sparklingWine);
    expect(drink.categoryKey, 'wine');
    expect(drink.abvPercent, 11.5);
    expect(drink.nameEn, 'Test Sparkling Wine');
    expect(drink.styleLabel, '스파클링 와인');
    expect(drink.countryCode, 'FR');
    expect(drink.region, '몽타뉴 드 랭스');
    expect(
      drink.photoUrl,
      'https://example.supabase.co/storage/v1/object/public/'
      'alcohol-product-images/wine/a.webp',
    );
  });

  test('a blank search asks nothing', () async {
    expect(await gateway.search('   '), isEmpty);
    expect(server.calls, isEmpty);
  });

  test('the 자주 찾는 술 are the server choice', () async {
    server.answer = (_) => <Object?>[_drink('id-1', '화요 25')];

    final drinks = await gateway.suggestedDrinks(forEveryone: true);

    expect(drinks.single.displayName, '화요 25');
    expect(
      server.calls.single,
      _call('soolgyul_get_suggested_drinks', <String, Object?>{
        'p_for_everyone': true,
      }),
    );
  });

  test('a label is sent as the lines the phone read, the bottle\'s photo '
      'with them, and answers what the server made of it', () async {
    server.answer = (_) => <String, Object?>{
      'state': 'brand',
      'drinks': <Object?>[
        _drink('id-a', '글렌파클라스 10년'),
        _drink('id-b', '글렌파클라스 12년'),
      ],
      'queries': <String>['GLENFARCLAS'],
      'back_side': false,
    };

    final found = await gateway.findLabelDrinks(
      const <LabelLine>[
        LabelLine(
          text: 'GLENFARCLAS',
          left: 0.2,
          top: 0.3,
          width: 0.5,
          height: 0.1,
          confidence: 1,
        ),
      ],
      cut: true,
      photo: Uint8List.fromList(const <int>[0xFF, 0xD8, 0xFF]),
    );

    expect(
      server.calls.single,
      _call('label-find', <String, Object?>{
        'lines': <Object?>[
          <String, Object?>{
            'text': 'GLENFARCLAS',
            'left': 0.2,
            'top': 0.3,
            'width': 0.5,
            'height': 0.1,
            'confidence': 1,
          },
        ],
        'cut': true,
        'photo': '/9j/',
      }),
    );
    expect(found.state, LabelFindState.brand);
    expect(found.tied, isTrue);
    expect(found.sure, isFalse);
    expect(found.drinks.map((drink) => drink.displayName), <String>[
      '글렌파클라스 10년',
      '글렌파클라스 12년',
    ]);
    expect(found.queries, <String>['GLENFARCLAS']);
  });

  test('a fault is reported before it becomes a failed search; a server '
      'refusal is not', () async {
    final reported = <Object>[];
    addTearDown(captureErrorReports((error, _, _) => reported.add(error)));
    Object failure = StateError('a bug');
    server.answer = (_) => failure;

    await expectLater(
      gateway.search('술'),
      throwsA(isA<CatalogSearchException>()),
    );
    await expectLater(
      gateway.findLabelDrinks(const <LabelLine>[], cut: false),
      throwsA(isA<CatalogSearchException>()),
    );
    expect(reported, [same(failure), same(failure)]);

    failure = const ApiFailure('authentication_required');
    await expectLater(
      gateway.search('술'),
      throwsA(isA<CatalogSearchException>()),
    );
    expect(reported, hasLength(2));

    // An answer of another shape is a fault too.
    server.answer = (_) => <Object?>[];
    await expectLater(
      gateway.search('술'),
      throwsA(isA<CatalogSearchException>()),
    );
    expect(reported, hasLength(3));
  });

  group('the photo drinks', () {
    test('are asked with the read lines within the contract\'s limits, and '
        'answer the drinks and names the server found', () async {
      server.answer = (_) => <String, Object?>{
        'found': <Object?>[_drink('dassai-39', '닷사이 준마이 다이긴죠 39')],
        'missed': <String>['츠루우메 나츠미캉'],
      };

      final named = await gateway.drinksOnPhoto(<PhotoLine>[
        const PhotoLine(text: '닷사이 39', left: 0.4, top: 0.2),
        PhotoLine(text: 'x' * 250, left: -0.1, top: 1.2),
      ], PhotoList.cart);

      expect(
        <String>[for (final drink in named.found) drink.displayName],
        <String>['닷사이 준마이 다이긴죠 39'],
      );
      expect(named.missed, <String>['츠루우메 나츠미캉']);
      expect(
        server.calls.single,
        _call('photo-drinks', <String, Object?>{
          'kind': 'cart',
          'lines': <Map<String, Object?>>[
            <String, Object?>{'text': '닷사이 39', 'left': 0.4, 'top': 0.2},
            <String, Object?>{'text': 'x' * 200, 'left': 0, 'top': 1},
          ],
        }),
      );
    });

    test('give no answer when the server refuses, and report only an '
        'answer that is not one', () async {
      final reported = <Object>[];
      addTearDown(captureErrorReports((error, _, _) => reported.add(error)));
      for (final reply in <Object?>[
        const ApiFailure('authorization_required'),
        <String, Object?>{'error_code': 'internal_error'},
      ]) {
        server.answer = (_) => reply;
        await expectLater(
          gateway.drinksOnPhoto(<PhotoLine>[
            const PhotoLine(text: '닷사이', left: 0, top: 0),
          ], PhotoList.menu),
          throwsA(isA<PhotoDrinksException>()),
        );
      }
      expect(reported.single, isA<TypeError>());
    });
  });
}

/// A call sent through the contract: the operation's route and its body.
Matcher _call(String name, Map<String, Object?> body) =>
    isA<(String, Map<String, Object?>)>()
        .having((call) => call.$1, 'route', name)
        .having((call) => call.$2, 'body', body);
