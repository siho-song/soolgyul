import '../../core/sensory/sensory_question_flow.dart';
import '../../features/catalog/data/catalog_drink.dart';
import '../../features/onboarding/data/onboarding_entry_draft.dart';
import '../../features/taste_card/data/taste_card_result.dart';
import '../../features/taste_card/data/taste_card_submission_mapper.dart';
import '../../navigation/app_route.dart';
import '../state/onboarding_flow_state.dart';
import '../state/taste_card_flow_state.dart';
import '../state/visitor_keep.dart';
import 'flow_host.dart';
import 'record_keeper.dart';
import 'taste_card_coordinator.dart';

/// The first-record flow: drink search, the sensory questionnaire (opening
/// with the revisit judgment) and the result. A first record takes no photo
/// or note; those belong to the app's record flow, after the card. A
/// member's first record is kept on the phone as the record's own is; a web
/// visitor's, kept by no account, in their browser.
class OnboardingCoordinator {
  OnboardingCoordinator(
    this._host,
    this._tasteCard,
    this._keeper, {
    this._visitor,
  });

  final FlowHost _host;
  final TasteCardCoordinator _tasteCard;
  final RecordKeeper _keeper;
  final OnboardingFlowState state = OnboardingFlowState.initial();

  /// On the web, the visitor's browser, which keeps the answers and the card
  /// for a page loaded anew; `null` in the app.
  final VisitorKeep? _visitor;

  DrinkSelection get selectedDrink {
    if (!state.entryDraft.canContinue) {
      throw StateError('onboarding continues only after a drink is chosen');
    }
    return state.entryDraft.drinkSelection!;
  }

  /// Opens the first record's drink search with nothing chosen: 기록하기
  /// in the app, 시작하기 on the web's welcome.
  void startFlow() {
    _host.refresh(state.startEntry);
    _host.router.push(AppRoute.onboardingSearch);
  }

  void continueWithDrinkSelection(DrinkSelection selection) {
    _host.refresh(() {
      state.startWith(OnboardingEntryDraft.fromDrinkSelection(selection));
      _tasteCard.startNew(TasteCardViewContext.firstOnboarding);
    });
    keep();
    _host.router.push(AppRoute.onboardingQuestions);
  }

  /// Keeps the record on the phone as it now stands.
  void keep() => _keeper.keep(
    first: true,
    drink: state.entryDraft.drinkSelection,
    sensory: state.sensory,
    card: _tasteCard.state,
  );

  /// The answers changed: kept on the phone for a member, and in the
  /// browser for a web visitor.
  void keepAnswers() {
    keep();
    keepVisitorProgress(AppRoute.onboardingQuestions);
  }

  /// Opens again the first record [kept] on the phone, over home.
  Future<void> resume(KeptRecord kept) {
    _host.refresh(() {
      state.startEntry();
      state.entryDraft = OnboardingEntryDraft.fromDrinkSelection(kept.drink);
      state.sensory.resumeWith(
        answers: kept.answers,
        page: kept.page,
        look: kept.look,
      );
    });
    return _tasteCard.resumeKept(
      kept: kept,
      context: TasteCardViewContext.firstOnboarding,
      session: state.sensory,
      stack: const <AppRoute>[
        AppRoute.home,
        AppRoute.onboardingSearch,
        AppRoute.onboardingQuestions,
      ],
      submit: submitTasteCard,
    );
  }

  /// Sends the answers, and keeps on the phone how far they got, as the
  /// record's own does.
  Future<void> submitTasteCard() async {
    final sending = _tasteCard.submit(
      context: TasteCardViewContext.firstOnboarding,
      requireAuthenticated: false,
      retry: submitTasteCard,
      note: Map.of(state.sensory.look),
      buildRequest:
          ({required idempotencyKey, anonymousSessionId, required look}) =>
              TasteCardSubmissionMapper.fromSensoryFlow(
                idempotencyKey: idempotencyKey,
                anonymousSessionId: anonymousSessionId,
                selection: selectedDrink,
                flow: state.sensory.flow!,
                registry: state.sensory.data!.registry,
                questionnaireVersion: state.sensory.data!.version,
                look: look,
              ),
    );
    final key = _tasteCard.state.idempotencyKey;
    keep();
    // A visitor's answers keep the key they went under, so that sent again
    // after the page loads anew they make no second card.
    if (_visitor != null && _tasteCard.state.anonymousSessionId != null) {
      _keepVisitorAnswers(onQuestions: true);
    }
    await sending;
    if (_tasteCard.state.idempotencyKey == key) keep();
    // A visitor's card is kept in their browser in place of its answers.
    if (_visitorCard() case final card? when card.wire != null) {
      _visitor?.keepCard(card.wire!);
    }
  }

  void resetAfterSignOut() {
    state.resetEntry();
  }

  /// Takes up the answers a web visitor gave before the page loaded anew;
  /// call before the first build.
  void resumeAnswers(KeptAnswers kept) {
    state.startWith(
      OnboardingEntryDraft.fromDrinkSelection(
        DrinkSelection.catalogMatch(kept.drink),
      ),
    );
    if (kept.answers case final answers?) {
      state.sensory.resumeWith(
        answers: answers,
        page: kept.page ?? SensoryPage.revisit,
        look: kept.look,
      );
    } else {
      state.sensory.look.addAll(kept.look);
    }
    _tasteCard.startNew(TasteCardViewContext.firstOnboarding);
    // Answers already sent go again under the same key and session.
    _tasteCard.state
      ..idempotencyKey = kept.idempotencyKey
      ..anonymousSessionId = kept.anonymousSessionId;
  }

  /// Keeps in a web visitor's browser what stands on [route], the page now
  /// shown: the drink and the answers on the search and the questions; on
  /// the intro, nothing to go on from; on the result, whether it shows the
  /// visitor's card.
  void keepVisitorProgress(AppRoute route) {
    final visitor = _visitor;
    if (visitor == null) return;
    visitor.onCard =
        route == AppRoute.onboardingResult && _visitorCard() != null;
    switch (route) {
      case AppRoute.onboardingSearch || AppRoute.onboardingQuestions:
        _keepVisitorAnswers(onQuestions: route == AppRoute.onboardingQuestions);
      case AppRoute.onboardingWelcome:
        visitor.forgetAnswers();
      default:
        break;
    }
  }

  /// Keeps in the visitor's browser the drink and the answers as they
  /// stand, with the key they were sent under while it holds.
  void _keepVisitorAnswers({required bool onQuestions}) {
    final visitor = _visitor;
    if (visitor == null) return;
    final drink = state.entryDraft.drinkSelection;
    if (drink == null) {
      visitor.forgetAnswers();
      return;
    }
    final sensory = state.sensory;
    final answered = sensory.hasAnswers;
    final card = _tasteCard.state;
    visitor.keepAnswers(
      KeptAnswers(
        drink: drink.catalogDrink,
        onQuestions: onQuestions,
        answers: answered ? sensory.keptAnswers : null,
        page: answered ? sensory.keptPage : null,
        look: Map.of(sensory.look),
        idempotencyKey: card.idempotencyKey,
        anonymousSessionId: card.anonymousSessionId,
      ),
    );
  }

  /// Whether the web visitor's browser keeps a card made within the day.
  bool get hasVisitorCard => _visitor?.hasCard ?? false;

  /// Opens the card the web visitor's browser kept; one that has meanwhile
  /// grown too old takes its button away instead.
  void reopenVisitorCard() {
    final card = _visitor?.readCard();
    if (card == null) {
      _host.refresh(() {});
      return;
    }
    _host.refresh(() => _tasteCard.showVisitorCard(card));
    _host.router.push(AppRoute.onboardingResult);
  }

  /// The visitor's card on the result route, made without an account.
  TasteCardResult? _visitorCard() {
    final cardState = _tasteCard.state;
    final card = cardState.result;
    return cardState.phase == TasteCardFlowPhase.finalResult &&
            card != null &&
            !card.isSaved
        ? card
        : null;
  }
}
