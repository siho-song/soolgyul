import '../../features/records/data/tasting_note_gateway.dart';
import '../../features/taste_card/data/taste_card_gateway.dart';
import '../../features/taste_card/data/taste_card_wire_requests.dart';
import '../../features/taste_card/data/taste_card_result.dart';
import '../../navigation/app_route.dart';
import '../state/sensory_session.dart';
import '../state/taste_card_flow_state.dart';
import 'app_gateways.dart';
import 'flow_host.dart';
import '../../core/ids.dart';
import '../../core/errors/connection_failure.dart';
import '../../core/errors/error_report.dart';

/// Which record the result route currently shows.
enum TasteCardViewContext { firstOnboarding, repeatRecord }

/// Builds the request of one submission. [look] is the colour and texture
/// to send with it: a visitor's, whose card has no account to save its note
/// afterwards; empty for a member.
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
  TasteCardCoordinator(this._host, this._gateways, {this.onRecordSaved});

  final FlowHost _host;
  final AppGateways _gateways;

  /// Called when a new record lands in the account (made or claimed).
  final void Function()? onRecordSaved;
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
    // A visitor's look is sent with the answers, so a look changed is
    // another request, as an answer changed is. A member's is saved apart.
    final fingerprint = session.currentFingerprint(
      withLook: !(_gateways.tasteCard?.isAuthenticated ?? false),
    );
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
  /// colour and texture). A member's are saved to the record before its
  /// card is shown. A visitor's card is no account's record yet, so they
  /// go with the request and the server keeps them with the card: they are
  /// on its note whenever and wherever it is claimed.
  Future<void> submit({
    required TasteCardViewContext context,
    required bool requireAuthenticated,
    required TasteCardRequestBuilder buildRequest,
    Map<String, String> note = const {},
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
    _lastSubmission = () => submit(
      context: context,
      requireAuthenticated: requireAuthenticated,
      buildRequest: buildRequest,
      note: note,
    );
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
          look: visitor ? note : const <String, String>{},
        ),
      );
      if (!_host.mounted || revision != _inputRevision) return;
      if (outcome case TasteCardFinalOutcome(:final result)) {
        // A member's note is saved now; a visitor's went with the request.
        if (result.isSaved) {
          await _saveNote(result.recordId, note);
          if (!_host.mounted || revision != _inputRevision) return;
        }
      }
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
        if (result.isSaved) onRecordSaved?.call();
      }
    } catch (error, stack) {
      // The server's refusal of a visitor past the day's cards is no fault
      // to report, and no retry gets past it.
      final atLimit =
          error is TasteCardGatewayException && error.code == _visitorLimitCode;
      if (!atLimit) reportError(error, stack, where: 'card');
      if (_host.mounted && revision == _inputRevision) {
        _host.refresh(atLimit ? state.markVisitorLimit : _markNotMade(error));
      }
    }
  }

  /// How the result route says a card was not made or not read: a dead
  /// connection as the wait to try again, which the server's own "try
  /// again" already is, with the same request kept for the retry; anything
  /// else as the failure.
  void Function() _markNotMade(Object error) =>
      isConnectionFailure(error) ? state.markRetryable : state.markFailure;

  /// What the server answers a visitor without an account who has made
  /// every card it allows for now: one answer for each of its limits (the
  /// visitor's, the address's, everyone's).
  static const _visitorLimitCode = 'anonymous_generation_limit_reached';

  /// Keeps [note] on the record's 테이스팅 노트. A failure leaves the card
  /// as it is: the same choices stay open on its note.
  Future<void> _saveNote(String? recordId, Map<String, String> note) async {
    final gateway = _gateways.tastingNote;
    if (recordId == null || note.isEmpty || gateway == null) return;
    try {
      await gateway.save(
        recordId,
        TastingNotePatch(
          appearance: switch (note['appearance']) {
            final key? => ToSet(key),
            null => null,
          },
          appearanceTexture: switch (note['appearance_texture']) {
            final key? => ToSet(key),
            null => null,
          },
        ),
      );
    } catch (error, stack) {
      reportError(error, stack, where: 'card note');
    }
  }

  /// Once the card is made, the search and questions behind its result are
  /// taken out: back leads to where the record began, not to answers
  /// already sent, which sent again with a change would make a second card.
  /// Until then they stay, so a failed record can go back and send again.
  void _dropQuestionsBehindResult() {
    if (_host.router.currentRoute != AppRoute.onboardingResult) return;
    _host.router.dropStepsBelowTop((route) => route.leadsToNewCard);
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
      // Unreachable server: the kept card stays. A card the server no longer
      // has does not.
      if (!shownFromPhone || error.code == 'result_not_found') {
        _host.refresh(_markNotMade(error));
      }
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
  /// route shows it as saved, or the retry when the claim failed.
  Future<void> claim(TasteCardPendingConversion ticket) async {
    final gateway = _gateways.tasteCard;
    if (gateway == null || !gateway.isAuthenticated) return;
    _lastSubmission = () => claim(ticket);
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
      if (!_host.mounted || revision != _inputRevision) return;
      if (saved.resultId != ticket.resultId ||
          saved.snapshotRef != ticket.snapshotRef ||
          !saved.isSaved) {
        throw const TasteCardGatewayException(
          TasteCardGatewayOperation.convert,
          code: 'converted_snapshot_mismatch',
        );
      }
      _host.refresh(() => state.markFinal(saved));
      _gateways.analytics.event('card_claimed');
      onRecordSaved?.call();
    } catch (error, stack) {
      reportError(error, stack, where: 'card');
      if (_host.mounted && revision == _inputRevision) {
        _host.refresh(_markNotMade(error));
      }
    }
  }

  /// The primary action on a saved result: home. The web's anonymous card
  /// has no save; its result sends the visitor to the app instead.
  void save() {
    if (state.result?.isSaved == true) {
      _host.router.replaceRoot(AppRoute.home);
    }
  }
}
