import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/records/data/contract_tasting_note_gateway.dart';
import 'package:soolgyul/src/features/records/data/record_note_gateway.dart';
import 'package:soolgyul/src/features/records/data/record_price.dart';
import 'package:soolgyul/src/features/records/data/tasting_note_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';
import '../support/tasting_notes.dart';

const owner = '10000000-0000-0000-0000-000000000001';
const recordId = '30000000-0000-4000-8000-000000000001';

// The 테이스팅 노트 is read and saved only through the contract's two
// functions; the app never selects the table.
void main() {
  late SupabaseClient client;
  late SoolgyulApi api;
  late List<http.Request> requests;
  late Map<String, Object?> answer;
  String? refusal;

  setUp(() async {
    requests = [];
    answer = noteOf().toJson();
    refusal = null;
    client = fakeSupabaseClient((request) async {
      requests.add(request);
      if (refusal case final code?) {
        return http.Response(
          jsonEncode({'code': 'P0001', 'message': code}),
          400,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode(answer),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    }, userId: owner);
    await signInFake(client);
    api = SoolgyulApi(
      supabaseApiCall(client),
      server: Uri.parse('https://example.supabase.co'),
    );
  });
  tearDown(() => client.dispose());

  Object? sent(http.Request request) => jsonDecode(request.body);

  test('the note is read through its function as typed fields', () async {
    answer = noteOf({
      'rating': 4.5,
      'purchased_on': '2026-09-01',
      'serving': ['breathing', 'decanting'],
      'purchase_place': '편의점·마트',
      'memo': '향이 오래 남았어요',
    }).toJson();
    final note = await ContractTastingNoteGateway(api).load(recordId);
    expect(note.rating, 4.5);
    expect(note.purchasedOn, DateTime(2026, 9, 1));
    expect(note.serving, ['breathing', 'decanting']);
    expect(note.pairing, isNull);
    final read = requests.single;
    expect(read.url.path, '/rest/v1/rpc/soolgyul_get_my_tasting_note');
    expect(sent(read), {'p_record_id': recordId});
  });

  test('a save sends only the fields it sets, a null clearing one, and '
      'answers with the note kept', () async {
    answer = noteOf({'rating': 4}).toJson();
    final kept = await ContractTastingNoteGateway(api).save(
      recordId,
      TastingNotePatch(
        rating: const ToSet(4),
        purchasedOn: ToSet(DateTime(2026, 9, 1)),
        serving: const ToSet(['neat', 'rocks']),
        pairing: const ToSet(null),
      ),
    );
    expect(kept.rating, 4);
    final save = requests.single;
    expect(save.url.path, '/rest/v1/rpc/soolgyul_save_my_tasting_note');
    expect(sent(save), {
      'p_record_id': recordId,
      'p_note': {
        'rating': 4,
        'purchased_on': '2026-09-01',
        'serving': ['neat', 'rocks'],
        'pairing': null,
      },
    });
  });

  test('the price and the 총평 are the note\'s fields', () async {
    answer = noteOf({
      'price_won': 38000,
      'purchase_place': '바',
      'memo': '메모',
    }).toJson();
    expect(
      await ContractRecordPriceGateway(api).loadPrice(recordId),
      const RecordPrice(amount: 38000, place: '바'),
    );
    expect(await ContractRecordNoteGateway(api).loadNote(recordId), '메모');
    requests.clear();
    await ContractRecordPriceGateway(
      api,
    ).save(recordId: recordId, amount: null, place: '와인샵');
    await ContractRecordNoteGateway(
      api,
    ).saveNote(recordId: recordId, note: '  뒤에 달큰함이 남았어요 ');
    expect(
      [for (final request in requests) sent(request)],
      [
        {
          'p_record_id': recordId,
          'p_note': {'price_won': null, 'purchase_place': '와인샵'},
        },
        {
          'p_record_id': recordId,
          'p_note': {'memo': '  뒤에 달큰함이 남았어요 '},
        },
      ],
    );
    answer = noteOf().toJson();
    expect(await ContractRecordPriceGateway(api).loadPrice(recordId), isNull);
  });

  test('a refusal is worded, the sign-in one by its code', () async {
    refusal = 'note_invalid';
    await expectLater(
      ContractTastingNoteGateway(api).save(recordId, TastingNotePatch()),
      throwsA(
        isA<TastingNoteException>().having(
          (e) => e.message,
          'message',
          '테이스팅 노트를 저장하지 못했어요. 다시 시도해 주세요.',
        ),
      ),
    );
    refusal = 'authentication_required';
    await expectLater(
      ContractRecordNoteGateway(api).loadNote(recordId),
      throwsA(
        isA<RecordNoteException>().having(
          (e) => e.message,
          'message',
          '로그인 후 다시 시도해 주세요.',
        ),
      ),
    );
  });
}
