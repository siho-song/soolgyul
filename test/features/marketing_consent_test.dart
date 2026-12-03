import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/profile/data/ad_consent_notice.dart';
import 'package:soolgyul/src/features/profile/data/marketing_consent_gateway.dart';

import '../support/fake_supabase.dart';

void main() {
  test(
    'the notice names the sender, what was asked, the day and the result',
    () {
      final day = DateTime(2026, 11, 3, 23, 59);
      expect(
        adConsentNotice(accepted: true, on: day),
        '술결의 광고성 정보 수신 동의가 2026년 11월 3일 처리됐어요.',
      );
      expect(
        adConsentNotice(accepted: false, on: day),
        '술결의 광고성 정보 수신 동의 철회가 2026년 11월 3일 처리됐어요.',
      );
    },
  );
  test(
    'gateway sends only the desired consent and reads the answer as typed',
    () async {
      final requests = <http.Request>[];
      Object response = false;
      final client = fakeSupabaseClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode(response),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }, userId: 'owner');
      addTearDown(client.dispose);
      final gateway = ContractMarketingConsentGateway(
        SoolgyulApi(
          supabaseApiCall(client),
          server: Uri.parse('https://example.supabase.co'),
        ),
      );
      await signInFake(client);
      expect(await gateway.load(), false);
      expect(
        requests.last.url.path,
        '/rest/v1/rpc/soolgyul_get_marketing_consent',
      );
      response = true;
      expect(await gateway.save(true), true);
      expect(
        requests.last.url.path,
        '/rest/v1/rpc/soolgyul_set_marketing_consent',
      );
      expect(jsonDecode(requests.last.body), {'p_accepted': true});
      response = 'invalid';
      await expectLater(gateway.load(), throwsA(isA<TypeError>()));
    },
  );
}
