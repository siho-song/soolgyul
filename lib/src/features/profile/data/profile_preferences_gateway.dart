import '../../../core/errors/connection_failure.dart';
import '../../../core/catalog/drink_type.dart';
import 'account_completion_draft.dart';

class ProfilePreferences {
  ProfilePreferences({
    required this.displayName,
    required Iterable<DrinkType> interests,
    this.gender,
    this.displayNameChangeableAt,
  }) : interests = Set<DrinkType>.unmodifiable(interests);

  final String? displayName;

  /// When the nickname can next be changed; null when it can now.
  final DateTime? displayNameChangeableAt;
  final Set<DrinkType> interests;

  /// The gender given at sign-up; `null` when none is stored.
  final ProfileGender? gender;
}

/// What a nickname change stored: the name and when it can next change.
typedef DisplayNameChange = ({String displayName, DateTime? changeableAt});

abstract interface class ProfilePreferencesGateway {
  Future<ProfilePreferences> fetchProfilePreferences();

  Future<DisplayNameChange> updateDisplayName(String displayName);

  Future<Set<DrinkType>> replaceDrinkInterests(Set<DrinkType> interests);
}

enum ProfilePreferencesOperation {
  fetch,
  updateDisplayName,
  replaceDrinkInterests,
}

class ProfilePreferencesException implements Exception, RewordedFailure {
  const ProfilePreferencesException(this.operation, {this.cause});

  final ProfilePreferencesOperation operation;

  /// What the call failed with.
  @override
  final Object? cause;
}
