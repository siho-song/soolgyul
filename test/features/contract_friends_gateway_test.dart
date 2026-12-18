import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/friends/data/contract_friends_gateway.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';

const _owner = '10000000-0000-0000-0000-000000000001';
const _record = '30000000-0000-4000-8000-000000000001';

// A bottle sent as a link: the app asks the friends function to make the
// link and to take it, and holds no user id of the other member.
void main() {
  late SupabaseClient client;
  late List<http.Request> requests;
  late Map<String, Object?> answer;
  late ContractFriendsGateway gateway;

  setUp(() async {
    requests = [];
    answer = <String, Object?>{};
    client = fakeSupabaseClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode(answer),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    }, userId: _owner);
    await signInFake(client);
    gateway = ContractFriendsGateway(
      SoolgyulApi(
        supabaseApiCall(client),
        server: Uri.parse('https://example.supabase.co'),
      ),
      (_, _, {required contentType}) async {},
    );
  });
  tearDown(() => client.dispose());

  test('a share link is asked for with the bottle or the own record and '
      'a short line, and answers its token', () async {
    answer = {'token': 'sharetoken0123456'};
    final link = await gateway.createShare(
      recordId: _record,
      message: '이거 마셔 봐',
    );
    expect(link.token, 'sharetoken0123456');
    final request = requests.single;
    expect(request.url.path, '/functions/v1/friends/share');
    expect(request.method, 'POST');
    expect(jsonDecode(request.body), {
      'drink_id': null,
      'record_id': _record,
      'message': '이거 마셔 봐',
      'tone': null,
    });
  });

  test('taking a share link answers how it ended with the bottle', () async {
    answer = {
      'status': 'friends',
      'friend': {'id': _owner, 'name': '시호'},
      'share': {
        'open': true,
        'sender': {'name': '시호'},
        'message': '이거 마셔 봐',
        'note': null,
        'revisit': null,
      },
    };
    final taken = await gateway.acceptShare('sharetoken0123456');
    expect(taken.status, FriendAcceptStatus.friends);
    expect(taken.friend?.name, '시호');
    expect(taken.share?.message, '이거 마셔 봐');
    final request = requests.single;
    expect(request.url.path, '/functions/v1/friends/share/accept');
    expect(jsonDecode(request.body), {'token': 'sharetoken0123456'});

    answer = {'status': 'self'};
    expect((await gateway.acceptShare('mine')).status, FriendAcceptStatus.self);
    answer = {'status': 'not_found'};
    final gone = await gateway.acceptShare('gone');
    expect(gone.status, FriendAcceptStatus.notFound);
    expect(gone.share, isNull);
  });

  test(
    'reading a share link asks the signed-in read and befriends nobody',
    () async {
      answer = {
        'open': true,
        'sender': {'name': '시호'},
        'friend_status': 'not_friends',
      };
      final share = await gateway.share('sharetoken0123456');
      expect(share.friendStatus, 'not_friends');
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.url.path, '/functions/v1/friends/share');
      expect(request.url.queryParameters, {'token': 'sharetoken0123456'});
    },
  );
}
