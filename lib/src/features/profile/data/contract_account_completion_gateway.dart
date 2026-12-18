import '../../../core/contract/api.g.dart' as wire;
import 'account_completion_draft.dart';
import 'account_completion_gateway.dart';

/// Signing up through the contract's getMyProfileStatus and
/// completeMyProfile, and agreeing to new versions of the terms through
/// acceptMyPolicyUpdate.
class ContractAccountCompletionGateway implements AccountCompletionGateway {
  ContractAccountCompletionGateway(this._api);

  final wire.SoolgyulApi _api;

  @override
  Future<AccountCompletionStatus> fetchStatus() async {
    try {
      return _status(await _api.getMyProfileStatus());
    } catch (error) {
      throw AccountCompletionException(
        AccountCompletionOperation.fetchStatus,
        cause: error,
      );
    }
  }

  @override
  Future<AccountCompletionStatus> complete(
    CompleteAccountRequest request,
  ) async {
    final gender = request.genderConsentAccepted ? request.gender : null;
    final AccountCompletionStatus status;
    try {
      status = _status(
        await _api.completeMyProfile(
          idempotencyKey: request.idempotencyKey,
          displayName: request.displayName,
          birthYear: request.birthYear,
          birthDate: request.birthDate,
          gender: gender == null ? null : wire.Gender.fromWire(gender.name),
          genderConsentAccepted: gender != null,
          age19OrOverConfirmed: request.adultAgeConfirmed,
          termsVersion: request.policies.termsVersion,
          privacyVersion: request.policies.privacyVersion,
          marketingVersion: AccountPolicyVersions.marketing,
          termsAccepted: request.termsAccepted,
          privacyAccepted: request.privacyAccepted,
          marketingOptIn: request.marketingOptIn,
        ),
      );
    } on wire.ApiFailure catch (error) {
      throw AccountCompletionException(
        AccountCompletionOperation.complete,
        code: error.code,
      );
    } catch (error) {
      throw AccountCompletionException(
        AccountCompletionOperation.complete,
        cause: error,
      );
    }
    if (!status.isReady ||
        status.displayName == null ||
        !status.adultAgeConfirmed ||
        status.termsVersion == null ||
        status.privacyVersion == null) {
      throw const AccountCompletionException(
        AccountCompletionOperation.complete,
        code: 'invalid_response',
      );
    }
    return status;
  }

  @override
  Future<AccountCompletionStatus> acceptPolicyUpdate(
    AccountPolicies policies,
  ) async {
    final AccountCompletionStatus status;
    try {
      status = _status(
        await _api.acceptMyPolicyUpdate(
          termsVersion: policies.termsVersion,
          privacyVersion: policies.privacyVersion,
        ),
      );
    } on wire.ApiFailure catch (error) {
      throw AccountCompletionException(
        AccountCompletionOperation.acceptPolicyUpdate,
        code: error.code,
      );
    } catch (error) {
      throw AccountCompletionException(
        AccountCompletionOperation.acceptPolicyUpdate,
        cause: error,
      );
    }
    if (!status.isReady) {
      throw const AccountCompletionException(
        AccountCompletionOperation.acceptPolicyUpdate,
        code: 'invalid_response',
      );
    }
    return status;
  }

  @override
  Future<bool> nicknameAvailable(String nickname) async =>
      (await _api.checkNickname(nickname: nickname)).available;

  static AccountCompletionStatus _status(wire.ProfileStatus status) =>
      AccountCompletionStatus(
        profileComplete: status.profileComplete,
        displayName: status.displayName,
        adultAgeConfirmed: status.age19OrOverConfirmed,
        termsVersion: status.termsVersion,
        privacyVersion: status.privacyVersion,
        marketingOptIn: status.marketingOptIn,
        deletionState: status.deletionState.wire,
        policies: AccountPolicies(
          termsVersion: status.policies.termsVersion,
          privacyVersion: status.policies.privacyVersion,
          changes: switch (status.policies.changes?.trim()) {
            final changes? when changes.isNotEmpty => changes,
            _ => null,
          },
        ),
        policyUpdateRequired: status.policyUpdateRequired,
      );
}
