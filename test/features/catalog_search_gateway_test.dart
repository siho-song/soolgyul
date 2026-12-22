import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/errors/error_report.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/catalog/data/contract_catalog_search_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/contract_saved_drinks_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';

// The catalog comes through the contract's operations: every drink is the
// contract's Drink, its category and photo decided by the server, and what
// to say about a search and whether more pages follow are the server's.

/// A bottle's photo as a phone's picture model read it.
final PhotoVector _vector = PhotoVector(
  model: 'siglip2-base-patch16-224',
  values: 'A' * PhotoVector.valuesMaxLength,
);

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

    final results = await gateway.search(
      ' 스파클링 ',
      offset: 40,
      kind: DrinkType.wine,
    );

    expect(server.calls, [
      _call('soolgyul_search_catalog', <String, Object?>{
        'p_query': '스파클링',
        'p_offset': 40,
        'p_kind': 'wine',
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

    final drinks = await gateway.suggestedDrinks(
      forEveryone: true,
      kind: DrinkType.koreanTraditional,
    );

    expect(drinks.single.displayName, '화요 25');
    expect(
      server.calls.single,
      _call('soolgyul_get_suggested_drinks', <String, Object?>{
        'p_for_everyone': true,
        'p_kind': 'korean_traditional',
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
      photoVector: _vector,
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
        'scan_photo': null,
        'photo_vector': <String, Object?>{
          'model': 'siglip2-base-patch16-224',
          'values': _vector.values,
        },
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

  group('a judgment\'s list', () {
    late ContractSavedDrinksGateway lists;
    setUp(() => lists = ContractSavedDrinksGateway(server.api));

    test('sends a label with the bottle\'s photo once, and shows the list in '
        'the server\'s order', () async {
      server.answer = (_) => _fitList(2);
      final list = await lists.addLabel(
        'j',
        const <LabelLine>[
          LabelLine(
            text: 'ARDBEG',
            left: 0,
            top: 0,
            width: 1,
            height: 0.1,
            confidence: 1,
          ),
        ],
        cut: true,
        photo: Uint8List.fromList(const <int>[0xFF, 0xD8]),
        photoVector: _vector,
      );
      expect(
        <String>[for (final row in list.rows) row.drink.id],
        <String>['b', 'a'],
      );
      expect([list.revision, list.leftOut], [2, true]);
      // A server older than the names several bottles go by sends none.
      expect(list.names, isEmpty);
      expect(server.calls.single.$1, 'label-find/list');
      expect(server.calls.single.$2['judgment_id'], 'j');
      expect(server.calls.single.$2['photo'], '/9g=');
      expect(server.calls.single.$2['photo_vector'], _vector.toJson());
    });

    test('an album photo goes with how it reads as a bottle, the photo as '
        'base64; a server that takes no such request is asked the list '
        'alone', () async {
      server.answer = (_) => _fitList(1);
      const lines = <PhotoLine>[PhotoLine(text: 'GLENGRANT', left: 0, top: 0)];
      const label = <LabelLine>[
        LabelLine(
          text: 'GLENGRANT',
          left: 0.2,
          top: 0.4,
          width: 0.6,
          height: 0.1,
          confidence: 1,
        ),
      ];
      await lists.addPhoto(
        'j',
        PhotoList.cart,
        lines,
        bottle: (
          lines: label,
          cut: false,
          photo: Uint8List.fromList(<int>[0xff, 0xd8]),
          photoVector: _vector,
        ),
      );
      expect(server.calls.single.$1, 'photo-drinks');
      expect(server.calls.single.$2['bottle'], <String, Object?>{
        'lines': <Object?>[label.single.toJson()],
        'cut': false,
        'photo': '/9g=',
        'photo_vector': _vector.toJson(),
      });

      // Keep recognition inputs when only the full image is too large.
      server.calls.clear();
      server.answer = (_) => server.calls.last.$2['scan_photo'] == null
          ? _fitList(2)
          : const ApiFailure('json_body_too_large');
      const scanPhoto = ScanPhoto(
        id: 'a0000000-0000-4000-8000-000000000001',
        source: FitJudgmentSource.album,
        jpeg: '/9j/',
        consentVersion: 'scan-v1',
      );
      await lists.addPhoto(
        'j',
        PhotoList.cart,
        lines,
        bottle: (lines: label, cut: false, photo: null, photoVector: null),
        scanPhoto: scanPhoto,
      );
      expect(server.calls.map((call) => call.$2['scan_photo']), [
        scanPhoto.toJson(),
        null,
      ]);
      expect(server.calls.every((call) => call.$2['bottle'] != null), isTrue);

      // A server older than the reading refuses the heavier request.
      server.calls.clear();
      server.answer = (_) => server.calls.last.$2['bottle'] == null
          ? _fitList(2)
          : const ApiFailure('json_body_too_large');
      final list = await lists.addPhoto(
        'j',
        PhotoList.cart,
        lines,
        bottle: (lines: label, cut: false, photo: null, photoVector: null),
      );
      expect(list.revision, 2);
      expect(
        <bool>[for (final call in server.calls) call.$2['bottle'] != null],
        <bool>[true, false],
      );

      // Any other refusal is told as it is.
      server.answer = (_) => const ApiFailure('judgment_not_found');
      await expectLater(
        lists.addPhoto(
          'j',
          PhotoList.cart,
          lines,
          bottle: (lines: label, cut: false, photo: null, photoVector: null),
        ),
        throwsA(
          isA<FitListException>().having(
            (error) => error.code,
            'code',
            'judgment_not_found',
          ),
        ),
      );
    });

    test('a photo\'s lines go within the contract\'s limits, and a drink '
        'and a reopened list by their own operations', () async {
      server.answer = (_) => _fitList(1);
      await lists.addPhoto('j', PhotoList.cart, <PhotoLine>[
        PhotoLine(text: 'x' * 250, left: -0.1, top: 1.2),
      ]);
      await lists.addDrink('j', FitJudgmentSource.album, 'a');
      await lists.addDrink('j', FitJudgmentSource.menu, 'b', name: '맥켈란 12y');
      await lists.list('j');
      expect(server.calls, <Matcher>[
        _call('photo-drinks', <String, Object?>{
          'judgment_id': 'j',
          'kind': 'cart',
          'lines': <Map<String, Object?>>[
            <String, Object?>{'text': 'x' * 200, 'left': 0, 'top': 1},
          ],
          // Sent as a list alone.
          'bottle': null,
          'scan_photo': null,
          // The app lets the member tell the bottle of a name several go by.
          'choose_bottles': true,
        }),
        _call('fit-list', <String, Object?>{
          'judgment_id': 'j',
          'source': 'album',
          'drink_id': 'a',
          'name': null,
        }),
        // Told as the bottle of a name on the list.
        _call('fit-list', <String, Object?>{
          'judgment_id': 'j',
          'source': 'menu',
          'drink_id': 'b',
          'name': '맥켈란 12y',
        }),
        _call('fit-list', const <String, Object?>{}),
      ]);
    });

    test('a list answers the names several bottles go by, each with its '
        'bottles and where it stands', () async {
      server.answer = (_) => <String, Object?>{
        ..._fitList(3),
        'names': <Object?>[
          <String, Object?>{
            'name': '맥켈란 12y',
            'group': 'judged',
            'above': 1,
            'picked': 'c',
            'bottles': <Object?>[
              <String, Object?>{
                'drink': _drink('c', '맥캘란 12년 셰리 오크'),
                'verdict': _verdict('c', 'star', 0),
              },
              <String, Object?>{
                'drink': _drink('d', '맥캘란 12년 더블 캐스크'),
                'verdict': _verdict('d', 'star', 0),
              },
            ],
          },
          // A group this app does not know yet is still a name to tell.
          <String, Object?>{
            'name': '발베니 12y',
            'group': 'later',
            'above': 0,
            'bottles': <Object?>[
              <String, Object?>{
                'drink': _drink('e', '발베니 12년 더블우드'),
                'verdict': _verdict('e', 'star', 0),
              },
              <String, Object?>{
                'drink': _drink('f', '발베니 12년 싱글 배럴'),
                'verdict': _verdict('f', 'caution', 3),
              },
            ],
          },
        ],
      };
      final list = await lists.list('j');
      expect(
        <Object>[
          for (final name in list.names)
            <Object>[
              name.name,
              name.group,
              name.above,
              <String>[for (final bottle in name.bottles) bottle.drink.id],
              // The drink of the list picked for the name, when one was.
              name.picked ?? '',
            ],
        ],
        <Object>[
          <Object>[
            '맥켈란 12y',
            FitListGroup.judged,
            1,
            <String>['c', 'd'],
            'c',
          ],
          <Object>[
            '발베니 12y',
            FitListGroup.unknown,
            0,
            <String>['e', 'f'],
            '',
          ],
        ],
      );
    });

    test('a refusal or a broken answer is a failed list, and only the broken '
        'one is reported', () async {
      final reported = <Object>[];
      addTearDown(captureErrorReports((error, _, _) => reported.add(error)));
      for (final reply in <Object?>[
        const ApiFailure('judgment_not_found'),
        <String, Object?>{'error_code': 'internal_error'},
      ]) {
        server.answer = (_) => reply;
        await expectLater(lists.list('j'), throwsA(isA<FitListException>()));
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

/// One verdict as the server answers it.
Map<String, Object?> _verdict(String id, String badge, int rank) =>
    <String, Object?>{
      'drink_id': id,
      'badge': badge,
      'shown': true,
      'guessed': false,
      'rank': rank,
      'headline': '',
      'tags': <String>[],
      'sentence': '',
      'gauges': <Object?>[],
      'facts': <Object?>[],
    };

/// The list as the server answers it, its rows in its order.
Map<String, Object?> _fitList(int revision) => <String, Object?>{
  'judgment_id': 'j',
  'revision': revision,
  'has_cards': true,
  'no_cards_note': null,
  'left_out': true,
  'rows': <Object?>[
    <String, Object?>{
      'drink': _drink('b', '나중에 찾은 술'),
      'verdict': _verdict('b', 'star', 0),
    },
    <String, Object?>{
      'drink': _drink('a', '먼저 찾은 술'),
      'verdict': _verdict('a', 'caution', 3),
    },
  ],
};
