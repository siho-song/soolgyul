import '../../../core/contract/api.g.dart';
import '../../auth/data/social_auth_contract.dart';

class AccountDeletionStatus {
  const AccountDeletionStatus({
    required this.state,
    this.deadline,
    this.canRestore = false,
    this.providerRevoked = false,
  });

  factory AccountDeletionStatus.of(AccountDeletionState state) =>
      AccountDeletionStatus(
        state: state.deletionState.wire,
        deadline: state.scheduledDeletionAt,
        canRestore: state.restoreAvailable,
        providerRevoked: state.providerRevoked,
      );

  final String state;
  final DateTime? deadline;
  final bool canRestore;
  final bool providerRevoked;
}

abstract interface class AccountDeletionGateway {
  Future<AccountDeletionStatus> fetchStatus();
  Future<void> requestDeletion();
  Future<void> restore();

  /// Tells, on every call the server refused, that this phone's sign-in
  /// began before the account's deletion was asked for on another phone.
  Stream<void> get requestedElsewhere;

  /// After a sign-out the app did not ask for: whether the account is now
  /// set to be deleted. Asked with the token the ended session last held.
  Future<bool> scheduledAfterSignOut();
}

/// The withdrawal through the contract's getMyDeletionState,
/// requestMyAccountDeletion and restoreMyAccount.
class ContractAccountDeletionGateway implements AccountDeletionGateway {
  /// [refusedSessions] is what the app's server connection heard refused
  /// (see `RefusedSessionWatch`); [sessionTokens] the access token of each
  /// session the phone held, which is gone from the client once it ended.
  ContractAccountDeletionGateway(
    this._api, {
    required this.loadProviderProof,
    required this.signOutHere,
    Stream<void>? refusedSessions,
    Stream<String?>? sessionTokens,
  }) : requestedElsewhere = refusedSessions ?? const Stream<void>.empty() {
    sessionTokens?.listen((token) {
      if (token != null) _lastToken = token;
    }, onError: (Object _) {});
  }
  final SoolgyulApi _api;
  final Future<Map<String, dynamic>> Function() loadProviderProof;

  /// Drops this phone's copy of the session.
  final Future<void> Function() signOutHere;

  @override
  final Stream<void> requestedElsewhere;

  /// The access token of the last session the phone held.
  String? _lastToken;

  Future<AccountDeletionStatus> _changed(
    Future<AccountDeletionState> Function() change,
  ) async {
    try {
      return AccountDeletionStatus.of(await change());
    } on ApiFailure catch (error) {
      throw AccountDeletionException(switch (error.code) {
        final code?
            when code == FailureCode.restoreWindowClosed.wire ||
                code == FailureCode.accountRestoreUnavailable.wire =>
          '계정 복구 가능 기간이 만료되었어요.',
        final code?
            when code == FailureCode.providerConfigurationMissing.wire =>
          '로그인 연결을 끊지 못했어요. 문의하기로 알려 주세요.',
        final code? when code == FailureCode.providerIdentityMismatch.wire =>
          '현재 로그인된 소셜 계정과 일치하지 않아요.',
        final code?
            when code == FailureCode.linkedProviderReviewRequired.wire =>
          '여러 로그인 방법이 연결된 계정이라 바로 삭제할 수 없어요. 문의하기로 알려 주세요.',
        final code?
            when code == FailureCode.providerReauthenticationRequired.wire ||
                code == FailureCode.providerVerificationFailed.wire =>
          '본인 확인을 위해 한 번 더 로그인해 주세요.',
        _ => '계정 삭제를 완료하지 못했어요. 잠시 후 다시 시도해 주세요.',
      });
    }
  }

  @override
  Future<AccountDeletionStatus> fetchStatus() async {
    try {
      return AccountDeletionStatus.of(await _api.getMyDeletionState());
    } on ApiFailure {
      throw const AccountDeletionException('계정 상태를 확인하지 못했어요. 다시 시도해 주세요.');
    }
  }

  @override
  Future<void> requestDeletion() async {
    final previous = await fetchStatus();
    if (previous.state == DeletionState.purged.wire) {
      throw const AccountDeletionException('이미 삭제가 완료된 계정이에요.');
    }
    final proof = previous.providerRevoked
        ? <String, dynamic>{}
        : await _loadProof();
    await _changed(() => _api.requestMyAccountDeletion(proof: proof));
    // The server has ended every session; this phone's copy goes too. The
    // client drops it before it tells the server, so a refusal or a timeout
    // there changes nothing, and the withdrawal stays scheduled either way.
    try {
      await signOutHere();
    } catch (_) {}
  }

  /// The login window that confirms who asks. Closing it is no failure:
  /// nothing was asked of the server, and the member is told just that.
  Future<Map<String, dynamic>> _loadProof() async {
    try {
      return await loadProviderProof();
    } on SocialAuthCancelledException {
      throw const AccountDeletionException('본인 확인을 취소해서 계정 삭제를 요청하지 않았어요.');
    }
  }

  @override
  Future<void> restore() async {
    await _changed(_api.restoreMyAccount);
  }

  /// False when it cannot be told: no session was held, or the server did
  /// not answer.
  @override
  Future<bool> scheduledAfterSignOut() async {
    final token = _lastToken;
    if (token == null) return false;
    try {
      final answer = await _api.getDeletionStateAfterSignOut(
        accessToken: token,
      );
      return answer.deletionState == DeletionState.scheduled;
    } catch (_) {
      return false;
    }
  }
}

class AccountDeletionException implements Exception {
  const AccountDeletionException(this.message);
  final String message;
  @override
  String toString() => message;
}
