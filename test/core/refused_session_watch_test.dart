import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:soolgyul/src/core/supabase/refused_session_watch.dart';

// The server connection hears a session refused because the account's
// deletion was asked for on another phone, and passes every answer on as
// it came.

void main() {
  Future<(http.Response, int)> answer(int status, Object body) async {
    final watch = RefusedSessionWatch(
      MockClient((_) async => http.Response(jsonEncode(body), status)),
    );
    var heard = 0;
    final listening = watch.refused.listen((_) => heard += 1);
    final response = await watch.get(Uri.parse('https://db.test/rest/v1/x'));
    await pumpEventQueue();
    await listening.cancel();
    return (response, heard);
  }

  test('a refusal from the database is heard, and its answer kept', () async {
    final body = {'code': '42501', 'message': 'account_deletion_requested'};
    final (response, heard) = await answer(403, body);
    expect(heard, 1);
    expect(response.statusCode, 403);
    expect(jsonDecode(response.body), body);
  });

  test("the account's server function passes the refusal on", () async {
    final (_, heard) = await answer(409, {
      'error_code': 'account_deletion_requested',
    });
    expect(heard, 1);
  });

  test('other refusals and answers are not heard', () async {
    for (final (status, body) in [
      (403, {'message': 'active_account_required'}),
      (409, {'error_code': 'account_action_failed'}),
      (200, {'message': 'account_deletion_requested'}),
      (401, {'message': 'account_deletion_requested'}),
    ]) {
      final (response, heard) = await answer(status, body);
      expect(heard, 0, reason: '$status $body');
      expect(response.statusCode, status);
    }
  });
}
