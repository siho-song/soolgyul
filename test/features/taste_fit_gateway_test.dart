import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/features/taste_fit/data/contract_taste_fit_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_gateway.dart';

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

/// A call sent through the contract: the operation's route and its body.
Matcher _call(String name, Map<String, Object?> body) =>
    isA<(String, Map<String, Object?>)>()
        .having((call) => call.$1, 'route', name)
        .having((call) => call.$2, 'body', body);
