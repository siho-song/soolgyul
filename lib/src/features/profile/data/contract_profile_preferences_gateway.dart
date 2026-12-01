import 'dart:async';

import '../../../core/catalog/drink_type.dart';
import '../../../core/contract/api.g.dart' as wire;
import '../../../core/kept_first.dart';
import '../../../core/saved_views.dart';
import 'account_completion_draft.dart';
import 'profile_preferences_gateway.dart';

/// The profile through the contract's getMyProfilePreferences,
/// updateMyDisplayName and replaceMyDrinkInterests.
class ContractProfilePreferencesGateway
    implements ProfilePreferencesGateway, KeepsLast<ProfilePreferences> {
  ContractProfilePreferencesGateway(this._api, {this.saved});

  final wire.SoolgyulApi _api;

  /// Where the last profile is kept for the next launch; `null` keeps none.
  final SavedViews? saved;
  static const _savedName = 'profile';

  @override
  Future<ProfilePreferences?> kept() async {
    final copy = await saved?.read(_savedName);
    if (copy is! Map) return null;
    try {
      return _preferences(
        wire.ProfilePreferences.fromJson(Map<String, Object?>.from(copy)),
      );
    } on Object {
      // A copy kept in another shape is read again from the server.
      return null;
    }
  }

  @override
  Future<ProfilePreferences> fetchProfilePreferences() async {
    try {
      final answer = await _api.getMyProfilePreferences();
      unawaited(saved?.write(_savedName, answer.toJson()));
      return _preferences(answer);
    } catch (error) {
      throw ProfilePreferencesException(
        ProfilePreferencesOperation.fetch,
        cause: error,
      );
    }
  }

  @override
  Future<String> updateDisplayName(String displayName) async {
    try {
      return (await _api.updateMyDisplayName(
        displayName: displayName,
      )).displayName;
    } catch (error) {
      throw ProfilePreferencesException(
        ProfilePreferencesOperation.updateDisplayName,
        cause: error,
      );
    }
  }

  @override
  Future<Set<DrinkType>> replaceDrinkInterests(Set<DrinkType> interests) async {
    if (interests.isEmpty) {
      throw const ProfilePreferencesException(
        ProfilePreferencesOperation.replaceDrinkInterests,
      );
    }
    try {
      final answer = await _api.replaceMyDrinkInterests(
        interestGroupKeys: <String>[
          for (final interest in DrinkType.values)
            if (interests.contains(interest)) interest.key,
        ],
      );
      return _interests(answer.interestGroupKeys);
    } catch (error) {
      throw ProfilePreferencesException(
        ProfilePreferencesOperation.replaceDrinkInterests,
        cause: error,
      );
    }
  }

  static ProfilePreferences _preferences(wire.ProfilePreferences answer) =>
      ProfilePreferences(
        displayName: answer.displayName,
        interests: _interests(answer.interestGroupKeys),
        gender: switch (answer.gender) {
          null => null,
          final gender => ProfileGender.values.byName(gender.wire),
        },
      );

  /// An interest added on the server after this app shipped is left out.
  static Set<DrinkType> _interests(List<String> keys) =>
      Set<DrinkType>.unmodifiable(<DrinkType>{
        for (final key in keys) ?DrinkType.fromKey(key),
      });
}
