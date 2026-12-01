import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/preferences/data/contract_preference_history_gateway.dart';
import 'package:soolgyul/src/features/records/data/record_price.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_snapshot_view_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';

// The 취향 tab's records come through the contract's getMyDrinkHistory and
// the newest date through getMyRecordSummary; the app reads no table and
// words nothing the server sends.

Map<String, Object?> _entry(String card, String at, {String? place}) =>
    <String, Object?>{
      'card_id': card,
      'recorded_at': at,
      'drink_id': 'item-1',
      'name': '발베니 더블우드 12년',
      'category_key': 'whisky',
      'category_label': '위스키',
      'photo_url': '/storage/v1/object/public/alcohol-product-images/a.webp',
      'one_line': '바닐라가 좋았어요.',
      'memo': null,
      'price_won': place == null ? null : 38000,
      'purchase_place': place,
      'tags': <Object?>[
        <String, Object?>{'label': '바닐라', 'kind': 'liked'},
      ],
    };

void main() {
  late SupabaseClient client;
  late ContractPreferenceHistoryGateway gateway;
  late List<http.Request> requests;
  late Object? answer;
  Future<void> Function()? whileAsked;

  setUp(() async {
    requests = [];
    whileAsked = null;
    client = fakeSupabaseClient((request) async {
      requests.add(request);
      final during = whileAsked;
      whileAsked = null;
      await during?.call();
      return http.Response(
        jsonEncode(answer),
        200,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await signInFake(client);
    gateway = ContractPreferenceHistoryGateway(
      SoolgyulApi(
        supabaseApiCall(client),
        server: Uri.parse('https://example.supabase.co'),
      ),
    );
  });
  tearDown(() => client.dispose());

  Object? sent() => jsonDecode(requests.single.body);

  test('a month is asked by its span and read as the server words it', () async {
    answer = [_entry('card-1', '2026-10-01T03:00:00Z', place: '면세·해외')];
    final records = await gateway.loadMonth(DateTime(2026, 10));

    expect(
      requests.single.url.path,
      '/rest/v1/rpc/soolgyul_get_my_drink_history',
    );
    expect(sent(), {
      'p_from': DateTime(2026, 10).toUtc().toIso8601String(),
      'p_to': DateTime(2026, 11).toUtc().toIso8601String(),
    });
    final record = records.single;
    expect(record.resultId, 'card-1');
    expect(record.summary, '바닐라가 좋았어요.');
    expect(record.price, const RecordPrice(amount: 38000, place: '면세·해외'));
    expect(
      record.imageUrl,
      'https://example.supabase.co/storage/v1/object/public/alcohol-product-images/a.webp',
    );
    expect(record.tags.single.kind, TasteCardTagKind.liked);
  });

  test('every record is one call without a span, newest first', () async {
    answer = [
      _entry('card-1', '2026-01-01T00:00:00Z'),
      _entry('card-2', '2026-10-01T00:00:00Z'),
    ];
    final records = await gateway.loadAll();

    expect(sent(), {'p_from': null, 'p_to': null});
    expect(
      [for (final record in records) record.resultId],
      ['card-2', 'card-1'],
    );
    expect(records.first.price, isNull);
  });

  test('the newest date comes from the record summary', () async {
    answer = {'card_count': 2, 'latest_recorded_at': '2026-10-01T03:00:00Z'};
    expect(
      await gateway.latestRecordedAt(),
      DateTime.utc(2026, 10, 1, 3).toLocal(),
    );
    expect(
      requests.single.url.path,
      '/rest/v1/rpc/soolgyul_get_my_record_summary',
    );

    answer = {'card_count': 0, 'latest_recorded_at': null};
    expect(await gateway.latestRecordedAt(), isNull);
  });

  test(
    'an answer that arrives after the account signed out is dropped',
    () async {
      answer = [_entry('card-1', '2026-10-01T03:00:00Z')];
      whileAsked = () => client.auth.signOut();
      await expectLater(gateway.loadAll(), throwsStateError);
    },
  );
}
