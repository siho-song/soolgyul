import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/features/taste_fit/data/contract_taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';

import '../support/fake_search.dart' show noCardsNote;
import '../support/memory_saved_views.dart';

// The fit check comes through the contract's judgeTasteFit: the whole list
// in one call, each verdict with where a list puts it and whether it shows,
// and the line a page says in place of a verdict, all the server's.

const Map<String, Object?> contractExample = <String, Object?>{
  'has_cards': true,
  'no_cards_note': null,
  'verdicts': <Object?>[
    <String, Object?>{
      'drink_id': '10000000-0000-4000-8000-000000000001',
      'badge': 'star',
      'shown': true,
      'guessed': false,
      'rank': 0,
      'headline': '딱 맞는 PICK',
      'tags': <String>['#상큼한_과일향', '#침고이는_산미', '#부드러운_목넘김'],
      'sentence':
          '평소 민지님께서 좋아하신 상큼한 과일 향, 산뜻한 산미, 부드러운 목넘김을 갖고 있는 술이라 시도해 보셔도 괜찮아요.',
      'gauges': <Object?>[
        <String, Object?>{
          'axis': 'sweetness',
          'label': '당도',
          'level': 1,
          'ends': null,
        },
        <String, Object?>{
          'axis': 'body',
          'label': '바디',
          'level': 2,
          'ends': <String>['라이트', '풀'],
        },
      ],
      'facts': <Object?>[
        <String, Object?>{
          'kind': 'producer',
          'label': '클라우디 베이',
          'description': '뉴질랜드 말버러의 와이너리예요.',
          'key': 'producer:cloudy_bay',
        },
        <String, Object?>{
          'kind': 'region',
          'label': '말버러',
          'description': null,
          'key': null,
        },
      ],
    },
  ],
};

ContractTasteFitGateway _gateway(
  Future<Object?> Function(ApiRoute route, Map<String, Object?> body) call,
) => ContractTasteFitGateway(
  SoolgyulApi(
    (route, body, {query = const {}}) => call(route, body),
    server: Uri.parse('https://example.supabase.co'),
  ),
);

void main() {
  test(
    'web search sends only the card ticket, experiment action and chosen bottle',
    () async {
      final gateway = _gateway((route, body) async {
        expect(route.name, 'taste-fit/visitor-search');
        expect(body, {
          'result_id': 'result',
          'anonymous_session_id': 'session',
          'conversion_token': 'ticket',
          'action': 'judge',
          'with_search': true,
          'drink_id': 'w1',
        });
        return <String, Object?>{
          'with_search': true,
          'rows': <Object?>[
            _row('w1', 'star', shown: true, photo: '/photos/w1.webp'),
          ],
        };
      });
      final answer = await gateway.visitorSearch(
        resultId: 'result',
        sessionId: 'session',
        ticket: 'ticket',
        withSearch: true,
        action: 'judge',
        drinkId: 'w1',
      );
      expect(answer.withSearch, isTrue);
      expect(answer.result!.drink.id, 'w1');
      expect(
        answer.result!.drink.photoUrl,
        'https://example.supabase.co/photos/w1.webp',
      );
    },
  );

  test('judge sends the whole list in one call and reads the contract '
      'answer', () async {
    final calls = <(String, Map<String, Object?>)>[];
    final gateway = _gateway((route, body) async {
      calls.add((route.name, body));
      return contractExample;
    });
    final ids = <String>[for (var index = 0; index < 45; index++) 'id-$index'];

    final response = await gateway.judge(ids);

    expect(calls, [
      _call('taste-fit', <String, Object?>{'drink_ids': ids}),
    ]);
    expect(response.hasCards, isTrue);
    expect(response.noCardsNote, isNull);
    final verdict = response.verdictFor(
      '10000000-0000-4000-8000-000000000001',
    )!;
    expect(verdict.badge, TasteFitBadge.star);
    expect((verdict.shown, verdict.guessed, verdict.rank), (true, false, 0));
    expect(verdict.headline, '딱 맞는 PICK');
    expect(verdict.tags, hasLength(3));
    expect(verdict.sentence, startsWith('평소 민지님께서 좋아하신'));
    expect(verdict.facts.map((f) => f.kind), <TasteFitFactKind>[
      TasteFitFactKind.producer,
      TasteFitFactKind.region,
    ]);
    expect(verdict.facts.first.key, 'producer:cloudy_bay');
    expect(verdict.facts.last.description, isNull);
    expect(
      <(String, int)>[
        for (final gauge in verdict.gauges) (gauge.label, gauge.level),
      ],
      <(String, int)>[('당도', 1), ('바디', 2)],
    );
    expect(verdict.gauges.last.ends, <String>['라이트', '풀']);
  });

  test('an answer from a server that does not guess yet is read, and its '
      'drinks are no guess', () async {
    final verdicts = contractExample['verdicts']! as List<Object?>;
    final older = <String, Object?>{...verdicts.single! as Map<String, Object?>}
      ..remove('guessed');
    final gateway = _gateway(
      (_, _) async => <String, Object?>{
        ...contractExample,
        'verdicts': <Object?>[older],
      },
    );

    final response = await gateway.judge(<String>['a']);

    final verdict = response.verdictFor(
      '10000000-0000-4000-8000-000000000001',
    )!;
    expect(verdict.badge, TasteFitBadge.star);
    expect(verdict.guessed, isNot(true));
  });

  test('a reader without a card is told what the server says', () async {
    final gateway = _gateway(
      (_, _) async => <String, Object?>{
        'has_cards': false,
        'no_cards_note': '첫 기록을 남기면 나와 잘 맞는지 확인할 수 있어요.',
        'verdicts': <Object?>[],
      },
    );

    final response = await gateway.judge(<String>['a']);

    expect(response.hasCards, isFalse);
    expect(response.noCardsNote, '첫 기록을 남기면 나와 잘 맞는지 확인할 수 있어요.');
  });

  test('the home lineups keep the cards of a 주종 the app knows, in the '
      "server's order, with their photos read against the server", () async {
    final calls = <(String, Map<String, Object?>)>[];
    final gateway = _gateway((route, body) async {
      calls.add((route.name, body));
      return <Object?>[
        _lineup('mart-whisky', 'whisky', '마트 5~10만 원대', 12, <String>[
          '/storage/v1/object/public/drink-photos/a.webp',
          'https://cdn.example.com/b.webp',
        ]),
        _lineup('mead', 'mead', '꿀로 빚은 술', 3, <String>[]),
        _lineup('korean', 'korean_traditional', '막걸리', 5, <String>[]),
      ];
    });

    final lineups = await gateway.lineups();

    expect(calls, [_call('soolgyul_get_home_lineups', <String, Object?>{})]);
    expect(lineups.map((card) => card.key), <String>['mart-whisky', 'korean']);
    final first = lineups.first;
    expect(first.kind, DrinkType.whisky);
    expect((first.note, first.count), ('마트 5~10만 원대', 12));
    expect(first.photos, <String>[
      'https://example.supabase.co/storage/v1/object/public/drink-photos/a.webp',
      'https://cdn.example.com/b.webp',
    ]);
    expect(lineups.last.kind, DrinkType.koreanTraditional);
  });

  test('the home lineups read are remembered, and kept on the phone for the '
      'next launch, which draws them before asking again', () async {
    final views = MemorySavedViews();
    final gateway = ContractTasteFitGateway(
      SoolgyulApi(
        (route, body, {query = const {}}) async => <Object?>[
          _lineup('mart-whisky', 'whisky', '마트 5~10만 원대', 12, <String>[
            '/storage/v1/object/public/drink-photos/a.webp',
          ]),
        ],
        server: Uri.parse('https://example.supabase.co'),
      ),
      views: views,
    );
    expect(gateway.rememberedLineups, isNull);
    final read = await gateway.lineups();
    expect(gateway.rememberedLineups, read);

    final nextLaunch = ContractTasteFitGateway(
      SoolgyulApi(
        (route, body, {query = const {}}) async =>
            throw StateError('not asked'),
        server: Uri.parse('https://example.supabase.co'),
      ),
      views: views,
    );
    final kept = await nextLaunch.keptLineups();
    expect(kept!.single.key, 'mart-whisky');
    expect(kept.single.photos, read.single.photos);
    expect(nextLaunch.rememberedLineups, kept);

    nextLaunch.forget();
    expect(nextLaunch.rememberedLineups, isNull);
  });

  test('a lineup asked by its key and band maps rows and guess_rows to the '
      'two lists, in order, with its bands', () async {
    final calls = <(String, Map<String, Object?>)>[];
    final gateway = _gateway((route, body) async {
      calls.add((route.name, body));
      return <String, Object?>{
        'key': 'whisky',
        'kind': 'whisky',
        'note': '가격대별 인기 술',
        'has_cards': true,
        'no_cards_note': null,
        'rows': <Object?>[
          _row('w1', 'star', shown: true, photo: '/photos/w1.webp'),
          _row('w2', 'neutral', shown: true),
        ],
        'guess_rows': <Object?>[_row('w3', 'neutral', guessed: true)],
        'bands': <Object?>[
          <String, Object?>{'key': '5to10', 'label': '5~10만원'},
          <String, Object?>{'key': 'any', 'label': '상관없어요'},
        ],
        'band': '5to10',
      };
    });

    final list = await gateway.lineup('whisky', band: '5to10');

    expect(calls, [
      _call('taste-fit/lineup', <String, Object?>{
        'key': 'whisky',
        'band': '5to10',
      }),
    ]);
    expect(list.kind, DrinkType.whisky);
    expect(
      (list.note, list.hasCards, list.noCardsNote),
      ('가격대별 인기 술', true, null),
    );
    expect(list.rows.map((row) => row.drink.id), <String>['w1', 'w2']);
    expect(list.guessRows.map((row) => row.drink.id), <String>['w3']);
    expect(list.rows.first.verdict.badge, TasteFitBadge.star);
    expect(list.guessRows.single.verdict.guessed, isTrue);
    expect(
      list.rows.first.drink.photoUrl,
      'https://example.supabase.co/photos/w1.webp',
    );
    expect(list.bands.map((band) => band.key), <String>['5to10', 'any']);
    expect(list.band, '5to10');
  });

  test('a web visitor\'s ranking is asked with the card\'s ticket and maps '
      'its bands, opening band and rows', () async {
    final calls = <(String, Map<String, Object?>)>[];
    final gateway = _gateway((route, body) async {
      calls.add((route.name, body));
      return <String, Object?>{
        'kind': 'wine',
        'bands': <Object?>[
          <String, Object?>{'key': 'lt3', 'label': '3만원 미만'},
          <String, Object?>{'key': 'any', 'label': '상관없어요'},
        ],
        'opening_band': 'lt3',
        'band': 'lt3',
        'rows': <Object?>[
          _row('w1', 'star', shown: true, photo: '/photos/w1.webp'),
        ],
      };
    });

    final view = await gateway.visitorRanking(
      resultId: 'result-1',
      sessionId: 'session-1',
      ticket: 'ticket-1',
      kind: DrinkType.wine,
      band: 'lt3',
    );

    expect(calls, [
      _call('taste-fit/visitor', <String, Object?>{
        'result_id': 'result-1',
        'anonymous_session_id': 'session-1',
        'conversion_token': 'ticket-1',
        'band': 'lt3',
        'kind': 'wine',
      }),
    ]);
    expect(view.bands.map((band) => band.label), <String>['3만원 미만', '상관없어요']);
    expect(view.kind, 'wine');
    expect(view.openingBand, 'lt3');
    expect(view.band, 'lt3');
    expect(
      view.rows.single.drink.photoUrl,
      'https://example.supabase.co/photos/w1.webp',
    );
  });

  test('a lineup of a 주종 the app does not know comes with no kind, and a '
      'refusal becomes a gateway exception', () async {
    final unknown = _gateway(
      (_, _) async => <String, Object?>{
        'key': 'mead',
        'kind': 'mead',
        'note': '꿀로 빚은 술',
        'has_cards': false,
        'no_cards_note': noCardsNote,
        'rows': <Object?>[],
        'guess_rows': <Object?>[],
      },
    );
    final list = await unknown.lineup('mead');
    expect(list.kind, isNull);
    expect((list.hasCards, list.noCardsNote), (false, noCardsNote));

    final refused = _gateway(
      (_, _) async => throw const ApiFailure('lineup_not_found'),
    );
    await expectLater(
      refused.lineup('gone'),
      throwsA(
        isA<TasteFitGatewayException>().having(
          (error) => error.code,
          'code',
          'lineup_not_found',
        ),
      ),
    );
    await expectLater(
      refused.lineups(),
      throwsA(isA<TasteFitGatewayException>()),
    );
  });

  test('a refusal becomes a gateway exception with its code', () async {
    final gateway = _gateway(
      (_, _) async => throw const ApiFailure('authorization_required'),
    );

    await expectLater(
      gateway.judge(<String>['a']),
      throwsA(
        isA<TasteFitGatewayException>().having(
          (error) => error.code,
          'code',
          'authorization_required',
        ),
      ),
    );
  });

  test('a malformed answer becomes a gateway exception', () async {
    final gateway = _gateway((_, _) async => 'not json');

    await expectLater(
      gateway.judge(<String>['a']),
      throwsA(isA<TasteFitGatewayException>()),
    );
  });
}

Map<String, Object?> _lineup(
  String key,
  String kind,
  String note,
  int count,
  List<String> photos,
) => <String, Object?>{
  'key': key,
  'kind': kind,
  'note': note,
  'count': count,
  'photos': photos,
};

/// A row of a lineup's list: a drink and its verdict.
Map<String, Object?> _row(
  String id,
  String badge, {
  bool shown = false,
  bool guessed = false,
  String? photo,
}) => <String, Object?>{
  'drink': <String, Object?>{
    'id': id,
    'name': '술 $id',
    'name_en': null,
    'category': 'whisky',
    'category_key': 'whisky',
    'style_key': null,
    'style_label': null,
    'abv': null,
    'country_code': null,
    'region': null,
    'photo_url': photo,
  },
  'verdict': <String, Object?>{
    'drink_id': id,
    'badge': badge,
    'shown': shown,
    'guessed': guessed,
    'rank': 0,
    'headline': '',
    'tags': <String>[],
    'sentence': '',
    'gauges': <Object?>[],
    'facts': <Object?>[],
  },
};

/// A call sent through the contract: the operation's route and its body.
Matcher _call(String name, Map<String, Object?> body) =>
    isA<(String, Map<String, Object?>)>()
        .having((call) => call.$1, 'route', name)
        .having((call) => call.$2, 'body', body);
