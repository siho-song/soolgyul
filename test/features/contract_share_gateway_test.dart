import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/friends/data/contract_share_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';

const _owner = '10000000-0000-0000-0000-000000000001';
const _record = '30000000-0000-4000-8000-000000000001';
const _drink = '20000000-0000-4000-8000-000000000001';

// The composer's card as the server answers it: the first draft of the
// words comes through with the rest, and the photo path becomes an address.
void main() {
  late SupabaseClient client;
  late ContractShareGateway gateway;

  setUp(() async {
    client = fakeSupabaseClient((request) async {
      return http.Response(
        jsonEncode({
          'record_id': _record,
          'drink_id': _drink,
          'name': '발베니 12년 더블우드',
          'photo_url': '/storage/v1/object/public/p/x.webp',
          'line': '싱글 몰트 위스키 · 40%',
          'draft': '묻고 싱글몰트로 가.',
          'details': <Object?>[],
          'tone': '#8e722f',
          'tones': <String>['#8e722f'],
        }),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    }, userId: _owner);
    await signInFake(client);
    gateway = ContractShareGateway(
      SoolgyulApi(
        supabaseApiCall(client),
        server: Uri.parse('https://example.supabase.co'),
      ),
      linkBaseUrl: 'https://soolgyul.com/share',
    );
  });
  tearDown(() => client.dispose());

  test(
    'the card keeps the server draft and gives the photo its address',
    () async {
      final card = await gateway.card(recordId: _record);
      expect(card.draft, '묻고 싱글몰트로 가.');
      expect(
        card.photoUrl,
        'https://example.supabase.co/storage/v1/object/public/p/x.webp',
      );
    },
  );
}
