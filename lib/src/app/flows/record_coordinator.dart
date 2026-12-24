import '../../features/catalog/data/catalog_drink.dart';
import '../../features/taste_card/data/taste_card_submission_mapper.dart';
import '../../navigation/app_route.dart';
import '../state/record_flow_state.dart';
import 'flow_host.dart';
import 'record_keeper.dart';
import 'taste_card_coordinator.dart';

/// The signed-in repeat record flow: drink search, the sensory questionnaire
/// and the submitted result. The photo and the one-line note are added from
/// the result card, after the record exists. The record is kept on the
/// phone as it is answered, until its card is made or it is given up.
class RecordCoordinator {
  RecordCoordinator(this._host, this._tasteCard, this._keeper);

  final FlowHost _host;
  final TasteCardCoordinator _tasteCard;
  final RecordKeeper _keeper;
  final RecordFlowState state = RecordFlowState.initial();

  /// Starts a new record from home, where 기록하기 is, and returns there on
  /// completion.
  void startFlow() {
    _host.refresh(() {
      state.reset();
      _tasteCard.startNew(TasteCardViewContext.repeatRecord);
    });
    _host.router.replaceStack(<AppRoute>[AppRoute.home, AppRoute.recordSearch]);
  }

  /// Starts a record of [drink] from its own page, over it: the drink is
  /// chosen already, so the questions come at once.
  void startWith(CatalogDrink drink) {
    _host.refresh(() {
      state.reset();
      _tasteCard.startNew(TasteCardViewContext.repeatRecord);
    });
    continueWithDrinkSelection(DrinkSelection.catalogMatch(drink));
  }

  void continueWithDrinkSelection(DrinkSelection selection) {
    _host.refresh(() {
      _tasteCard.invalidateInput();
      state.continueWithDrinkSelection(selection);
    });
    keep();
    _host.router.push(AppRoute.recordQuestions);
  }

  /// Keeps the record on the phone as it now stands.
  void keep() => _keeper.keep(
    first: false,
    drink: state.drinkSelection,
    sensory: state.sensory,
    card: _tasteCard.state,
  );

  /// Opens again the record [kept] on the phone, over home.
  Future<void> resume(KeptRecord kept) {
    _host.refresh(() {
      state.reset();
      state.drinkSelection = kept.drink;
      state.sensory.resumeWith(
        answers: kept.answers,
        page: kept.page,
        look: kept.look,
      );
    });
    return _tasteCard.resumeKept(
      kept: kept,
      context: TasteCardViewContext.repeatRecord,
      session: state.sensory,
      stack: const <AppRoute>[
        AppRoute.home,
        AppRoute.recordSearch,
        AppRoute.recordQuestions,
      ],
      submit: submitTasteCard,
    );
  }

  /// Sends the answers, and keeps on the phone how far they got: sent, not
  /// made, or (with the card made) nothing at all.
  Future<void> submitTasteCard() async {
    final sending = _tasteCard.submit(
      context: TasteCardViewContext.repeatRecord,
      requireAuthenticated: true,
      retry: submitTasteCard,
      note: Map.of(state.sensory.look),
      buildRequest:
          ({required idempotencyKey, anonymousSessionId, required look}) =>
              TasteCardSubmissionMapper.fromSensoryFlow(
                idempotencyKey: idempotencyKey,
                anonymousSessionId: null,
                selection: state.drinkSelection!,
                flow: state.sensory.flow!,
                registry: state.sensory.data!.registry,
                questionnaireVersion: state.sensory.data!.version,
                look: look,
              ),
    );
    final key = _tasteCard.state.idempotencyKey;
    keep();
    await sending;
    // Another card took the result route meanwhile (a web card claimed):
    // what was sent stays kept as sent.
    if (_tasteCard.state.idempotencyKey == key) keep();
  }

  void resetAfterSignOut() {
    state.reset();
  }
}
