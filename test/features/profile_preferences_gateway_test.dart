import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/core/contract/api.g.dart' as wire;
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:soolgyul/src/features/profile/data/contract_profile_preferences_gateway.dart';
import 'package:soolgyul/src/features/profile/data/profile_preferences_gateway.dart';

typedef _Call = ({String name, Map<String, Object?> body});

/// A gateway over a server that answers each operation through [answer].
ContractProfilePreferencesGateway _gateway(
  List<_Call> calls,
  Object? Function(String name) answer,
) => ContractProfilePreferencesGateway(
  wire.SoolgyulApi((route, body, {query = const <String, String>{}}) async {
    calls.add((name: route.name, body: body));
    return answer(route.name);
  }, server: Uri.parse('https://example.supabase.co')),
);

void main() {
  test('fetch reads the profile into typed interests', () async {
    final calls = <_Call>[];
    final gateway = _gateway(
      calls,
      (_) => <String, Object?>{
        'display_name': '서버민지',
        'gender': 'female',
        'interest_group_keys': <String>['wine', 'sake', 'whisky'],
      },
    );

    final preferences = await gateway.fetchProfilePreferences();

    expect(preferences.displayName, '서버민지');
    expect(preferences.gender, ProfileGender.female);
    expect(preferences.interests, <DrinkType>{
      DrinkType.wine,
      DrinkType.sake,
      DrinkType.whisky,
    });
    expect(calls.single.name, 'soolgyul_get_my_profile_preferences');
    expect(calls.single.body, isEmpty);
  });

  test('a missing gender reads as none and an unknown one fails', () async {
    Object? gender;
    final gateway = _gateway(
      <_Call>[],
      (_) => <String, Object?>{
        'display_name': '민지',
        'gender': gender,
        'interest_group_keys': <String>['wine'],
      },
    );
    expect((await gateway.fetchProfilePreferences()).gender, isNull);
    gender = 'unknown';
    await expectLater(
      gateway.fetchProfilePreferences(),
      throwsA(isA<ProfilePreferencesException>()),
    );
  });

  test('changes send the 주종 keys in the app order', () async {
    final calls = <_Call>[];
    final gateway = _gateway(
      calls,
      (name) => switch (name) {
        'soolgyul_update_my_display_name' => <String, Object?>{
          'display_name': '정규화닉네임',
        },
        'soolgyul_replace_my_drink_interests' => <String, Object?>{
          'interest_group_keys': <String>['wine', 'sake', 'whisky'],
        },
        _ => throw StateError(name),
      },
    );

    expect((await gateway.updateDisplayName(' 새닉네임 ')).displayName, '정규화닉네임');
    expect(
      await gateway.replaceDrinkInterests(<DrinkType>{
        DrinkType.whisky,
        DrinkType.sake,
        DrinkType.wine,
      }),
      <DrinkType>{DrinkType.wine, DrinkType.sake, DrinkType.whisky},
    );

    expect(calls[0].name, 'soolgyul_update_my_display_name');
    expect(calls[0].body, <String, Object?>{'p_display_name': ' 새닉네임 '});
    expect(calls[1].name, 'soolgyul_replace_my_drink_interests');
    expect(calls[1].body, <String, Object?>{
      'p_interest_group_keys': <String>['wine', 'whisky', 'sake'],
    });
  });

  test('a read leaves out an interest the app does not know yet', () async {
    // The server may add an interest after this app shipped.
    final gateway = _gateway(
      <_Call>[],
      (_) => <String, Object?>{
        'display_name': '민지',
        'gender': null,
        'interest_group_keys': <Object?>['wine', 'new_group'],
      },
    );

    expect((await gateway.fetchProfilePreferences()).interests, {
      DrinkType.wine,
    });
  });

  test('no interest is never sent', () async {
    final calls = <_Call>[];
    await expectLater(
      _gateway(calls, (_) => null).replaceDrinkInterests(<DrinkType>{}),
      throwsA(
        isA<ProfilePreferencesException>().having(
          (error) => error.operation,
          'operation',
          ProfilePreferencesOperation.replaceDrinkInterests,
        ),
      ),
    );
    expect(calls, isEmpty);
  });
}
