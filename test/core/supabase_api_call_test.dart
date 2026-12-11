import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:soolgyul/src/core/contract/api_call.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';

void main() {
  test(
    'an answer that arrives after sign-out is dropped, except the app gate',
    () async {
      late SupabaseClient client;
      client = fakeSupabaseClient((request) async {
        // The account signs out while the answer is on its way.
        await client.auth.signOut();
        return http.Response(
          jsonEncode({'paused': false}),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      });
      addTearDown(client.dispose);
      final call = supabaseApiCall(client);

      await signInFake(client);
      await expectLater(
        call(const ApiRoute.rpc('soolgyul_get_marketing_consent', 'POST'), {}),
        throwsA(isA<StateError>()),
      );

      await signInFake(client);
      expect(
        await call(const ApiRoute.rpc('soolgyul_get_app_gate', 'POST'), {}),
        {'paused': false},
      );
    },
  );
}
