import '../../../core/errors/connection_failure.dart';
import 'account_completion_draft.dart';

enum AccountCompletionOperation { fetchStatus, complete, acceptPolicyUpdate }

class AccountCompletionException implements Exception, RewordedFailure {
  const AccountCompletionException(this.operation, {this.code, this.cause});

  final AccountCompletionOperation operation;
  final String? code;

  /// What the call failed with, when it was not a refusal with a [code].
  @override
  final Object? cause;
}

class CompleteAccountRequest {
  const CompleteAccountRequest({
    required this.idempotencyKey,
    required this.displayName,
    required this.birthYear,
    required this.birthDate,
    required this.adultAgeConfirmed,
    required this.termsAccepted,
    required this.privacyAccepted,
    required this.marketingOptIn,
    this.gender,
    this.genderConsentAccepted = false,
    this.policies = AccountPolicies.app,
  });

  /// [policies] are the versions the server last said are in force.
  factory CompleteAccountRequest.fromDraft({
    required String idempotencyKey,
    required String displayName,
    required AccountCompletionDraft draft,
    AccountPolicies policies = AccountPolicies.app,
  }) {
    final birthYear = draft.birthYear;
    if (birthYear == null || !draft.canComplete) {
      throw const AccountCompletionException(
        AccountCompletionOperation.complete,
        code: 'account_completion_invalid',
      );
    }
    return CompleteAccountRequest(
      idempotencyKey: idempotencyKey,
      displayName: displayName,
      birthYear: birthYear,
      birthDate: draft.birthDate!,
      adultAgeConfirmed: draft.adultAgeConfirmed,
      termsAccepted: draft.termsAccepted,
      privacyAccepted: draft.privacyAccepted,
      marketingOptIn: draft.marketingOptIn,
      gender: draft.genderConsentAccepted ? draft.gender : null,
      genderConsentAccepted:
          draft.genderConsentAccepted && draft.gender != null,
      policies: policies,
    );
  }

  final String idempotencyKey;
  final String displayName;
  final int birthYear;
  final DateTime birthDate;
  final ProfileGender? gender;
  final bool genderConsentAccepted;
  final bool adultAgeConfirmed;
  final bool termsAccepted;
  final bool privacyAccepted;
  final bool marketingOptIn;
  final AccountPolicies policies;
}

/// The versions of the terms and the privacy policy in force, and the line
/// or two on what changed in them that the server gives with a new version.
class AccountPolicies {
  const AccountPolicies({
    required this.termsVersion,
    required this.privacyVersion,
    this.changes,
  });

  /// The versions this app was built with, until the server says others.
  static const app = AccountPolicies(
    termsVersion: AccountPolicyVersions.terms,
    privacyVersion: AccountPolicyVersions.privacy,
  );

  final String termsVersion;
  final String privacyVersion;
  final String? changes;
}

class AccountCompletionStatus {
  const AccountCompletionStatus({
    required this.profileComplete,
    required this.displayName,
    required this.adultAgeConfirmed,
    required this.termsVersion,
    required this.privacyVersion,
    required this.marketingOptIn,
    required this.deletionState,
    this.policies = AccountPolicies.app,
    this.policyUpdateRequired = false,
  });

  final bool profileComplete;
  final String? displayName;
  final bool adultAgeConfirmed;
  final String? termsVersion;
  final String? privacyVersion;
  final bool marketingOptIn;
  final String deletionState;
  final AccountPolicies policies;

  /// The member signed up under an earlier version of the terms or the
  /// privacy policy, and has only to agree to [policies].
  final bool policyUpdateRequired;

  bool get isReady => profileComplete && deletionState == 'active';
}

abstract interface class AccountCompletionGateway {
  Future<AccountCompletionStatus> fetchStatus();

  Future<AccountCompletionStatus> complete(CompleteAccountRequest request);

  /// Records a signed-up member's agreement to [policies], the versions the
  /// app showed, and answers the status that follows.
  Future<AccountCompletionStatus> acceptPolicyUpdate(AccountPolicies policies);

  /// Whether nobody else has [nickname]; the member's own name is free.
  Future<bool> nicknameAvailable(String nickname);
}
