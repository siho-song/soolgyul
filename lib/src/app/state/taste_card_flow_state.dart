import '../../features/taste_card/data/taste_card_result.dart';

enum TasteCardFlowPhase {
  idle,
  submitting,
  retryable,
  finalResult,
  failure,

  /// A visitor without an account has made every card a day allows: trying
  /// again would be refused again.
  visitorLimit,

  /// A saved card opened again that the server no longer has: its record
  /// was deleted, on this phone or another.
  deleted,

  /// A web card's link was opened after another account had taken the card
  /// into the app; it will not be taken again.
  claimTaken,

  /// A web card's link was opened after the week in which it may be taken
  /// into the app.
  claimExpired,
}

class TasteCardFlowState {
  TasteCardFlowPhase phase = TasteCardFlowPhase.idle;
  String? idempotencyKey;
  String? anonymousSessionId;
  TasteCardResult? result;

  /// When a visitor past the limit may make a card again; null when the
  /// server did not say.
  DateTime? visitorRetryAt;

  bool get isBusy => phase == TasteCardFlowPhase.submitting;

  bool beginSubmission({
    required String Function() createId,
    required bool isAuthenticated,
  }) {
    if (isBusy) {
      return false;
    }
    idempotencyKey ??= createId();
    if (!isAuthenticated) {
      anonymousSessionId ??= createId();
    }
    phase = TasteCardFlowPhase.submitting;
    return true;
  }

  void markRetryable() {
    phase = TasteCardFlowPhase.retryable;
  }

  void markFinal(TasteCardResult value) {
    result = value;
    phase = TasteCardFlowPhase.finalResult;
  }

  void markFailure() {
    phase = TasteCardFlowPhase.failure;
  }

  void markVisitorLimit(DateTime? retryAt) {
    visitorRetryAt = retryAt;
    phase = TasteCardFlowPhase.visitorLimit;
  }

  void markDeleted() {
    phase = TasteCardFlowPhase.deleted;
  }

  void markClaimTaken() {
    phase = TasteCardFlowPhase.claimTaken;
  }

  void markClaimExpired() {
    phase = TasteCardFlowPhase.claimExpired;
  }

  void startNewSubmission() {
    phase = TasteCardFlowPhase.idle;
    idempotencyKey = null;
    anonymousSessionId = null;
    result = null;
  }
}
