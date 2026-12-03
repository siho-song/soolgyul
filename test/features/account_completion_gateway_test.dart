import 'dart:convert';
import 'package:soolgyul/src/core/ids.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_gateway.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/profile/data/contract_account_completion_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _readyStatus = <String, Object?>{
  'profile_complete': true,
  'display_name': '민지',
  'age_19_or_over_confirmed': true,
  'terms_version': 'soolgyul-terms-v1',
  'privacy_version': 'soolgyul-privacy-v1',
  'marketing_opt_in': false,
  'deletion_state': 'active',
  'policies': <String, Object?>{
    'terms_version': 'soolgyul-terms-v1',
    'privacy_version': 'soolgyul-privacy-v1',
    'changes': null,
  },
  'policy_update_required': false,
};

AccountCompletionDraft _draft([ProfileGender gender = ProfileGender.female]) =>
    AccountCompletionDraft(
      birthYear: AccountCompletionDraft.latestEligibleBirthYear(),
      birthMonth: 1,
      birthDay: 1,
      gender: gender,
      adultAgeConfirmed: true,
      termsAccepted: true,
      privacyAccepted: true,
    );

CompleteAccountRequest _request([
  ProfileGender gender = ProfileGender.female,
]) => CompleteAccountRequest.fromDraft(
  idempotencyKey: createUuidV4(),
  displayName: '민지',
  draft: _draft(gender),
);

void main() {
  late SupabaseClient client;
  late List<http.Request> requests;
  late Object? reply;
  var status = 200;

  setUp(() {
    requests = [];
    reply = _readyStatus;
    status = 200;
    client = SupabaseClient(
      'https://example.supabase.co',
      'test-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode(reply),
          status,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });
  tearDown(() => client.dispose());

  test('fetchStatus reads the status straight from the database', () async {
    final gateway = ContractAccountCompletionGateway(
      SoolgyulApi(
        supabaseApiCall(client),
        server: Uri.parse('https://example.supabase.co'),
      ),
    );

    final result = await gateway.fetchStatus();

    expect(
      requests.single.url.path,
      '/rest/v1/rpc/soolgyul_get_my_profile_status',
    );
    expect(result.isReady, isTrue);
    expect(result.displayName, '민지');
    expect(result.deletionState, 'active');
    expect(result.marketingOptIn, isFalse);
  });

  test(
    'complete posts the request body and returns the ready status',
    () async {
      final gateway = ContractAccountCompletionGateway(
        SoolgyulApi(
          supabaseApiCall(client),
          server: Uri.parse('https://example.supabase.co'),
        ),
      );
      final request = _request();

      final result = await gateway.complete(request);

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/functions/v1/complete-profile');
      final body = jsonDecode(requests.single.body) as Map<String, Object?>;
      expect(body['idempotency_key'], request.idempotencyKey);
      expect(body['display_name'], '민지');
      expect(body['birth_year'], request.birthYear);
      expect(body['gender'], 'female');
      expect(body['gender_consent_accepted'], isTrue);
      expect(body['terms_version'], AccountPolicyVersions.terms);
      expect(body['privacy_version'], AccountPolicyVersions.privacy);
      expect(body['marketing_version'], AccountPolicyVersions.marketing);
      expect(body.containsKey('auth_provider'), isFalse);
      expect(result.isReady, isTrue);
      expect(result.termsVersion, 'soolgyul-terms-v1');
    },
  );

  test('a response with a renamed or missing field fails closed', () async {
    final gateway = ContractAccountCompletionGateway(
      SoolgyulApi(
        supabaseApiCall(client),
        server: Uri.parse('https://example.supabase.co'),
      ),
    );
    // The field name is the contract; a server rename must not read as
    // "profile incomplete" and loop the user back into setup.
    reply = <String, Object?>{..._readyStatus}
      ..remove('profile_complete')
      ..['is_profile_complete'] = true;

    await expectLater(
      gateway.fetchStatus(),
      throwsA(
        isA<AccountCompletionException>().having(
          (error) => error.operation,
          'operation',
          AccountCompletionOperation.fetchStatus,
        ),
      ),
    );

    reply = <String, Object?>{..._readyStatus, 'deletion_state': 'purged'};
    await expectLater(
      gateway.complete(_request(ProfileGender.male)),
      throwsA(
        isA<AccountCompletionException>().having(
          (error) => error.code,
          'code',
          'invalid_response',
        ),
      ),
    );
  });

  test('a function error carries the public error code', () async {
    final gateway = ContractAccountCompletionGateway(
      SoolgyulApi(
        supabaseApiCall(client),
        server: Uri.parse('https://example.supabase.co'),
      ),
    );
    status = 401;
    reply = <String, Object?>{'error_code': 'authorization_required'};

    await expectLater(
      gateway.complete(_request()),
      throwsA(
        isA<AccountCompletionException>()
            .having(
              (error) => error.operation,
              'operation',
              AccountCompletionOperation.complete,
            )
            .having((error) => error.code, 'code', 'authorization_required'),
      ),
    );
  });

  ContractAccountCompletionGateway gatewayFor() =>
      ContractAccountCompletionGateway(
        SoolgyulApi(
          supabaseApiCall(client),
          server: Uri.parse('https://example.supabase.co'),
        ),
      );

  test('the status tells the versions in force and a terms update', () async {
    reply = <String, Object?>{
      ..._readyStatus,
      'profile_complete': false,
      'terms_version': null,
      'policies': <String, Object?>{
        'terms_version': 'soolgyul-terms-v2',
        'privacy_version': 'soolgyul-privacy-v1',
        'changes': '환불 조항이 바뀌었어요.',
      },
      'policy_update_required': true,
    };

    final result = await gatewayFor().fetchStatus();

    expect(result.policyUpdateRequired, isTrue);
    expect(result.policies.termsVersion, 'soolgyul-terms-v2');
    expect(result.policies.changes, '환불 조항이 바뀌었어요.');
  });

  test('without a change the status tells the versions alone', () async {
    final result = await gatewayFor().fetchStatus();

    expect(result.policyUpdateRequired, isFalse);
    expect(result.policies.termsVersion, AccountPolicyVersions.terms);
    expect(result.policies.changes, isNull);
  });

  test('agreeing to new terms sends the versions shown', () async {
    final result = await gatewayFor().acceptPolicyUpdate(
      const AccountPolicies(
        termsVersion: 'soolgyul-terms-v2',
        privacyVersion: 'soolgyul-privacy-v1',
      ),
    );

    expect(
      requests.single.url.path,
      '/rest/v1/rpc/soolgyul_accept_policy_update',
    );
    expect(jsonDecode(requests.single.body), <String, Object?>{
      'p_terms_version': 'soolgyul-terms-v2',
      'p_privacy_version': 'soolgyul-privacy-v1',
    });
    expect(result.isReady, isTrue);
  });

  test('a refused agreement carries the public error code', () async {
    status = 400;
    reply = <String, Object?>{'message': 'policy_version_invalid'};

    await expectLater(
      gatewayFor().acceptPolicyUpdate(AccountPolicies.app),
      throwsA(
        isA<AccountCompletionException>()
            .having(
              (error) => error.operation,
              'operation',
              AccountCompletionOperation.acceptPolicyUpdate,
            )
            .having((error) => error.code, 'code', 'policy_version_invalid'),
      ),
    );
  });

  test('sign-up agrees to the versions the server gave', () async {
    await gatewayFor().complete(
      CompleteAccountRequest.fromDraft(
        idempotencyKey: createUuidV4(),
        displayName: '민지',
        draft: _draft(),
        policies: const AccountPolicies(
          termsVersion: 'soolgyul-terms-v2',
          privacyVersion: 'soolgyul-privacy-v2',
        ),
      ),
    );

    final body = jsonDecode(requests.single.body) as Map<String, Object?>;
    expect(body['terms_version'], 'soolgyul-terms-v2');
    expect(body['privacy_version'], 'soolgyul-privacy-v2');
  });

  test('a refused status read is a fetchStatus failure', () async {
    final gateway = ContractAccountCompletionGateway(
      SoolgyulApi(
        supabaseApiCall(client),
        server: Uri.parse('https://example.supabase.co'),
      ),
    );
    status = 403;
    reply = <String, Object?>{
      'code': '42501',
      'message': 'active_account_required',
    };

    await expectLater(
      gateway.fetchStatus(),
      throwsA(
        isA<AccountCompletionException>().having(
          (error) => error.operation,
          'operation',
          AccountCompletionOperation.fetchStatus,
        ),
      ),
    );
  });
}
