import '../../catalog/data/catalog_drink.dart';
import 'sensory_questionnaire_data.dart';

/// Asks for a drink's questions before their page opens, so that the page has
/// them, or waits less: while a wine is being confirmed, and on the web while
/// a visitor still chooses, which also wakes a server that slept.
class QuestionsAhead {
  QuestionsAhead(this._load);

  final SensoryQuestionnaireLoader _load;
  String? _drinkId;
  Future<SensoryQuestionnaireData>? _asked;

  /// Asks for the questions of [drink], the last one asked ahead being the
  /// one kept. A failure is told to the page that takes it.
  void ask(DrinkSelection drink) {
    if (_drinkId == drink.catalogId) return;
    _drinkId = drink.catalogId;
    _asked = Future.sync(() => _load(drink))..ignore();
  }

  /// The questions of [drink]: those asked ahead, taken once, else asked for
  /// now.
  Future<SensoryQuestionnaireData> take(DrinkSelection drink) {
    final asked = _drinkId == drink.catalogId ? _asked : null;
    _drinkId = null;
    _asked = null;
    return asked ?? Future.sync(() => _load(drink));
  }
}
