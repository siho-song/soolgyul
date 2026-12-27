import 'dart:async';

import '../../features/taste_card/data/taste_card_gateway.dart';
import '../../features/taste_card/data/taste_card_result.dart';
import '../../navigation/app_route.dart';
import '../state/sensory_session.dart';
import '../state/taste_card_flow_state.dart';
import 'app_gateways.dart';
import 'flow_host.dart';
import 'record_keeper.dart';
import '../../core/ids.dart';
import '../../core/errors/connection_failure.dart';
import '../../core/errors/error_report.dart';

/// Which record the result route currently shows.
enum TasteCardViewContext { firstOnboarding, repeatRecord }

/// Builds the request of one submission. [look] is the colour and texture
/// to send with it, which the server keeps on the record's note with the
/// card.
typedef TasteCardRequestBuilder =
    CreateTasteCardResultRequest Function({
      required String idempotencyKey,
      String? anonymousSessionId,
      required Map<String, String> look,
    });

/// Owns one taste card submission at a time: creating it, retrying it and
/// claiming a web card's ticket for the account. Onboarding and repeat
/// records both submit through here.
class TasteCardCoordinator {
  TasteCardCoordinator(
    this._host,
    this._gateways, {
    this.onRecordSaved,
    this.onRecordGone,
    this.onSessionEnded,
    this.isVisitor,
    this.onVisitorCard,
  });

  final FlowHost _host;
  final AppGateways _gateways;

  /// Called when a new record lands in the account (made or claimed).
  final void Function()? onRecordSaved;

  /// Called when a saved card opened again turns out to be deleted, so the
  /// lists that still show its record read again.
  final void Function()? onRecordGone;

  /// Called when a record in the app could not be saved because the
  /// member's login has ended: [context] is the record left waiting, its
  /// answers kept, for the member to save once logged in again.
  final void Function(TasteCardViewContext context)? onSessionEnded;

  /// Whether the record is a visitor's in the app, who has not logged in
  /// yet: theirs is sent without an account.
  final bool Function()? isVisitor;

  /// Called when such a visitor's card is made.
  final void Function(TasteCardResult card)? onVisitorCard;
  final TasteCardFlowState state = TasteCardFlowState();
  TasteCardViewContext viewContext = TasteCardViewContext.firstOnboarding;

  /// Whether the result route shows a card opened from a list of saved ones
  /// (not one just made), which its owner may delete.
  bool showsSavedCard = false;

  /// Bumped whenever user input changes so a stale response is dropped.
  int _inputRevision = 0;
  Future<void> Function()? _lastSubmission;

  TasteCardGateway? get gateway => _gateways.tasteCard;

  /// Whether a new card is being made (or a web card claimed) right now.
  /// The result route then offers no way back: answers changed behind a
  /// request already sent would send a second one, and the first cannot be
  /// taken back.
  bool get isMakingCard => !showsSavedCard && state.isBusy;

  /// Whether the result route says a new card could not be made, or waits
  /// to be tried again. Its header then leads back, to correct the answers
  /// or leave the record.
  bool get newCardFailed =>
      !showsSavedCard &&
      !state.isBusy &&
      state.phase != TasteCardFlowPhase.finalResult;

  /// Starts a fresh submission for [context]; call inside `refresh`.
  void startNew(TasteCardViewContext context) {
    _inputRevision++;
    state.startNewSubmission();
    viewContext = context;
    showsSavedCard = false;
  }

  /// Forgets the current submission without changing the view context.
  void reset() {
    _inputRevision++;
    state.startNewSubmission();
  }

  /// Marks the current input as changed so an in-flight result is ignored.
  void invalidateInput() {
    _inputRevision++;
    if (state.idempotencyKey != null) state.startNewSubmission();
  }

  void noteSensoryAnswersChanged(SensorySession session) {
    // The look is sent with the answers, so a look changed is another
    // request, as an answer changed is.
    final fingerprint = session.currentFingerprint();
    _host.refresh(() {
      if (session.fingerprint != fingerprint) invalidateInput();
      session.fingerprint = fingerprint;
    });
  }

  /// Submits a record and shows the result route while it is pending.
  ///
  /// With no gateway the result route shows the local fixture (onboarding)
  /// or the flow returns home (repeat record). [requireAuthenticated]
  /// records fail closed for anonymous sessions instead of submitting.
  /// [note] holds 테이스팅 노트 fields answered with the questions (the
  /// colour and texture). They go with the request, and the server keeps
  /// them on the record's note in the same write as the card: a visitor's
  /// are on its note whenever and wherever it is claimed. [retry] is what
  /// 다시 시도 does; by default this same submission again.
  Future<void> submit({
    required TasteCardViewContext context,
    required bool requireAuthenticated,
    required TasteCardRequestBuilder buildRequest,
    Map<String, String> note = const {},
    Future<void> Function()? retry,
  }) async {
    final gateway = _gateways.tasteCard;
    if (gateway == null) {
      if (requireAuthenticated) {
        _host.router.replaceRoot(AppRoute.home);
      } else {
        _host.router.push(AppRoute.onboardingResult);
      }
      return;
    }
    _lastSubmission =
        retry ??
        () => submit(
          context: context,
          requireAuthenticated: requireAuthenticated,
          buildRequest: buildRequest,
          note: note,
        );
    // A member without a session has lost it, and logs in again rather than
    // being sent as a visitor.
    if (!gateway.isAuthenticated && _endSession(context)) return;
    if (requireAuthenticated && !gateway.isAuthenticated) {
      _host.refresh(() {
        viewContext = context;
        state.markFailure();
      });
      _host.router.push(AppRoute.onboardingResult);
      return;
    }
    final started = state.beginSubmission(
      createId: createUuidV4,
      isAuthenticated: gateway.isAuthenticated,
    );
    final revision = _inputRevision;
    _host.refresh(() => viewContext = context);
    if (_host.router.currentRoute != AppRoute.onboardingResult) {
      _host.router.push(AppRoute.onboardingResult);
    }
    // The same answers are already on their way: the result route waits
    // for that request, and no second one is sent.
    if (!started) return;
    final visitor = !gateway.isAuthenticated;
    try {
      final outcome = await gateway.create(
        buildRequest(
          idempotencyKey: state.idempotencyKey!,
          anonymousSessionId: visitor ? state.anonymousSessionId : null,
          look: note,
        ),
      );
      if (!_host.mounted || revision != _inputRevision) return;
      _host.refresh(() {
        switch (outcome) {
          case TasteCardFinalOutcome(:final result):
            state.markFinal(result);
          case TasteCardRetryableOutcome():
            state.markRetryable();
        }
      });
      if (outcome case TasteCardFinalOutcome(:final result)) {
        _dropQuestionsBehindResult();
        _gateways.analytics.event('card_created', <String, Object>{
          'record': context == TasteCardViewContext.firstOnboarding
              ? 'first'
              : 'repeat',
        });
        result.isSaved ? onRecordSaved?.call() : onVisitorCard?.call(result);
      }
    } catch (error, stack) {
      // The server's refusal of a visitor past the day's cards is no fault
      // to report, and no retry gets past it.
      final code = error is TasteCardGatewayException ? error.code : null;
      // In the app a refused login, or a visitor's limit, which only a
      // request without the login meets, is the member's login ended.
      if (_sessionEndedCodes.contains(code) &&
          _host.mounted &&
          revision == _inputRevision &&
          _endSession(context)) {
        return;
      }
      final atLimit = code == _visitorLimitCode;
      if (!atLimit) reportError(error, stack, where: 'card');
      if (_host.mounted && revision == _inputRevision) {
        _host.refresh(
          atLimit
              ? () => state.markVisitorLimit(
                  (error as TasteCardGatewayException).retryAt,
                )
              : _markNotMade(error),
        );
      }
    }
  }

  /// Leaves the record for the login when the member's login has ended in
  /// the app; false for a visitor, who records without one.
  bool _endSession(TasteCardViewContext context) {
    final ended = onSessionEnded;
    if (_gateways.isWeb || ended == null || (isVisitor?.call() ?? false)) {
      return false;
    }
    _host.refresh(reset);
    ended(context);
    return true;
  }

  /// What the server answers a request whose login it did not accept, and
  /// one sent without a login past the visitors' limit.
  static const _sessionEndedCodes = <String>{
    'authorization_rejected',
    'authorization_required',
    _visitorLimitCode,
  };

  /// How the result route says a card was not made or not read: a dead
  /// connection as the wait to try again, which the server's own "try
  /// again" already is, with the same request kept for the retry; anything
  /// else as the failure.
  void Function() _markNotMade(Object error) =>
      isConnectionFailure(error) ? state.markRetryable : state.markFailure;

  /// What the server answers a visitor without an account who has made
  /// every card it allows for now: one answer for each of its limits (the
  /// visitor's, the address's), with when the next card may be made.
  static const _visitorLimitCode = 'anonymous_generation_limit_reached';

  /// What the server answers for a card that is not, or no longer, there.
  static const _cardGoneCode = 'result_not_found';

  /// Once the card is made, the search and questions behind its result are
  /// taken out: back leads to where the record began, not to answers
  /// already sent, which sent again with a change would make a second card.
  /// Until then they stay, so a failed record can go back and send again.
  void _dropQuestionsBehindResult() {
    if (_host.router.currentRoute != AppRoute.onboardingResult) return;
    _host.router.dropStepsBelowTop((route) => route.leadsToNewCard);
  }

  /// Opens again a record the phone kept, its drink and answers already in
  /// [session]: on [stack], its questions where they were left. Answers
  /// that had been sent go again under the key they were sent under, which
  /// makes no second card: at once when they were on their way as the app
  /// closed, on 다시 시도 of the failure they had ended in. [submit] sends
  /// them.
  Future<void> resumeKept({
    required KeptRecord kept,
    required TasteCardViewContext context,
    required SensorySession session,
    required List<AppRoute> stack,
    required Future<void> Function() submit,
  }) async {
    final key = kept.idempotencyKey;
    final send = kept.send;
    _host.refresh(() {
      startNew(context);
      // Sent again unchanged, the answers go under the same key.
      state.idempotencyKey = key;
    });
    _host.router.replaceStack(stack);
    if (key == null || send == null) return;
    // Sending again needs the questions the answers are read with; their
    // page waits for them meanwhile. Where they cannot be loaded, it says
    // so and loads them again.
    final ready = await session.ready(
      _gateways.sensoryQuestionnaireLoader,
      kept.drink,
    );
    if (!_host.mounted || !ready || _host.router.currentRoute != stack.last) {
      return;
    }
    if (send == KeptRecordSend.sending) {
      unawaited(submit());
      return;
    }
    _lastSubmission = submit;
    _host.refresh(
      send == KeptRecordSend.retryable
          ? state.markRetryable
          : state.markFailure,
    );
    _host.router.push(AppRoute.onboardingResult);
  }

  /// Puts [card], the one a web visitor made and their browser kept, on the
  /// result route as just made; call inside `refresh`, or before the first
  /// build.
  void showVisitorCard(TasteCardResult card) {
    startNew(TasteCardViewContext.firstOnboarding);
    state.markFinal(card);
  }

  /// Shows the card a visitor brought from the web on the result route,
  /// once [read] has it, which 다시 시도 calls again without a connection.
  /// [onUnread] is told what else kept it from being read, but for a card
  /// past its week, which the route itself says.
  Future<void> bring(
    Future<TasteCardResult> Function() read, {
    required void Function(TasteCardResult card) onRead,
    required void Function(Object error) onUnread,
  }) async {
    _lastSubmission = () => bring(read, onRead: onRead, onUnread: onUnread);
    _host.refresh(() {
      startNew(TasteCardViewContext.firstOnboarding);
      state.phase = TasteCardFlowPhase.submitting;
    });
    final revision = _inputRevision;
    if (_host.router.currentRoute != AppRoute.onboardingResult) {
      _host.router.push(AppRoute.onboardingResult);
    }
    try {
      final card = await read();
      if (!_host.mounted || revision != _inputRevision) return;
      onRead(card);
      _host.refresh(() => state.markFinal(card));
    } catch (error) {
      if (!_host.mounted || revision != _inputRevision) return;
      final code = error is TasteCardGatewayException ? error.code : null;
      if (code == _claimExpiredCode) {
        _host.refresh(state.markClaimExpired);
      } else if (isConnectionFailure(error)) {
        _host.refresh(state.markRetryable);
      } else {
        onUnread(error);
      }
    }
  }

  /// Shows a saved card of the signed-in account on the result route.
  Future<void> open(String resultId) async {
    final gateway = _gateways.tasteCard;
    if (gateway == null || !gateway.isAuthenticated) return;
    _lastSubmission = () => open(resultId);
    _host.refresh(() {
      startNew(TasteCardViewContext.repeatRecord);
      showsSavedCard = true;
      state.phase = TasteCardFlowPhase.submitting;
    });
    final revision = _inputRevision;
    if (_host.router.currentRoute != AppRoute.onboardingResult) {
      _host.router.push(AppRoute.onboardingResult);
    }
    // The copy the phone kept shows at once; the server is still asked, in
    // case the card was deleted or its answers corrected elsewhere.
    var shownFromPhone = false;
    if (gateway case final KeepsCards keeper) {
      final kept = await keeper.keptResult(resultId);
      if (!_host.mounted || revision != _inputRevision) return;
      if (kept != null) {
        shownFromPhone = true;
        _host.refresh(() => state.markFinal(kept));
      }
    }
    try {
      final result = await gateway.fetchOwnedResult(resultId);
      if (!_host.mounted || revision != _inputRevision) return;
      _host.refresh(() => state.markFinal(result));
    } on TasteCardGatewayException catch (error) {
      if (!_host.mounted || revision != _inputRevision) return;
      // A card the server no longer has was deleted: no retry brings it
      // back, and the kept copy goes with it.
      if (error.code == _cardGoneCode) {
        _host.refresh(state.markDeleted);
        onRecordGone?.call();
        return;
      }
      // Unreachable server: the kept card stays.
      if (!shownFromPhone) _host.refresh(_markNotMade(error));
    } catch (error, stack) {
      reportError(error, stack, where: 'card');
      if (_host.mounted && revision == _inputRevision && !shownFromPhone) {
        _host.refresh(_markNotMade(error));
      }
    }
  }

  /// Shows [card], the card on screen written again from corrected answers
  /// or read again; a card that is no longer the one on screen is left
  /// alone.
  void showRewritten(TasteCardResult card) {
    if (!_host.mounted ||
        state.phase != TasteCardFlowPhase.finalResult ||
        state.result?.resultId != card.resultId) {
      return;
    }
    _host.refresh(() => state.markFinal(card));
  }

  /// Deletes the record behind the saved card on screen. Throws when the
  /// server refuses; the card stays on screen then. The card stays on
  /// screen after a delete too, while its popup closes: the caller forgets
  /// it with [startNew] once the result route has gone.
  Future<void> deleteShownCard() async {
    final gateway = _gateways.tasteCard;
    final resultId = state.result?.resultId;
    if (gateway == null || resultId == null || state.result?.isSaved != true) {
      return;
    }
    await gateway.deleteOwnedResult(resultId);
  }

  /// Retries the last submission from the result route.
  Future<void> retry() async {
    await _lastSubmission?.call();
  }

  /// Claims a card made on the web for the signed-in account; the result
  /// route shows it as saved, or the retry when the claim failed. True when
  /// the card came in.
  Future<bool> claim(
    TasteCardPendingConversion ticket, {
    void Function()? onResolved,
    bool fromWeb = false,
  }) async {
    final gateway = _gateways.tasteCard;
    if (gateway == null || !gateway.isAuthenticated) return false;
    _lastSubmission = () =>
        claim(ticket, onResolved: onResolved, fromWeb: fromWeb);
    _host.refresh(() {
      startNew(TasteCardViewContext.firstOnboarding);
      state.beginSubmission(createId: createUuidV4, isAuthenticated: true);
    });
    final revision = _inputRevision;
    try {
      final saved = await gateway.convert(
        AnonymousTasteCardConversionRequest(
          anonymousSessionId: ticket.anonymousSessionId,
          resultId: ticket.resultId,
          conversionToken: ticket.conversionToken,
          idempotencyKey: state.idempotencyKey!,
        ),
      );
      if (!_host.mounted || revision != _inputRevision) return false;
      // The server claims the ticket's own card or refuses.
      _host.refresh(() => state.markFinal(saved));
      onResolved?.call();
      _gateways.analytics.event('card_claimed');
      if (fromWeb) _gateways.analytics.event('web_card_saved');
      onRecordSaved?.call();
      return true;
    } catch (error, stack) {
      // A card another account took, or one past its week, is no fault to
      // report, and no retry gets past it.
      final refused = switch (error) {
        TasteCardGatewayException(code: _claimTakenCode) =>
          state.markClaimTaken,
        TasteCardGatewayException(code: _claimExpiredCode) =>
          state.markClaimExpired,
        _ => null,
      };
      if (refused == null) reportError(error, stack, where: 'card');
      if (_host.mounted && revision == _inputRevision) {
        _host.refresh(refused ?? _markNotMade(error));
        // A malformed paste must not reopen on every subsequent launch.
        final code = error is TasteCardGatewayException ? error.code : null;
        final rejected =
            refused != null ||
            code == 'result_not_found' ||
            code == 'request_invalid' ||
            (code?.startsWith('conversion_token_') ?? false);
        if (fromWeb) {
          _gateways.analytics.event(
            rejected ? 'web_card_save_rejected' : 'web_card_save_failed',
          );
        }
        if (rejected) {
          onResolved?.call();
        }
      }
      return false;
    }
  }

  /// What the server answers a claim of a web card another account has
  /// already taken into the app.
  static const _claimTakenCode = 'anonymous_result_claimed';

  /// What the server answers a claim made after the week in which a web card
  /// may be taken into the app.
  static const _claimExpiredCode = 'anonymous_result_expired';

  /// The primary action on a saved result: home. The web's anonymous card
  /// has no save; its result sends the visitor to the app instead.
  void save() {
    if (state.result?.isSaved == true) {
      _host.router.replaceRoot(AppRoute.home);
    }
  }
}
