import '../../core/kept_draft.dart';
import '../../core/saved_views.dart';
import '../../core/sensory/sensory_question_flow.dart';
import '../../features/catalog/data/catalog_drink.dart';
import '../state/sensory_session.dart';
import '../state/taste_card_flow_state.dart';

/// How far a kept record's answers got toward a card.
enum KeptRecordSend {
  /// On their way when the app closed: whether the card was made is not
  /// known.
  sending,

  /// The server asked to be tried again, or the connection failed.
  retryable,

  /// The card could not be made.
  failed,
}

/// A record a member was answering, as the phone keeps it: the drink, the
/// answers so far and the page they stood on, the colour and texture, and,
/// once they were sent, the key they were sent under. Sent again under that
/// key, they make no second card.
class KeptRecord {
  const KeptRecord({
    required this.first,
    required this.drink,
    required this.answers,
    required this.page,
    required this.look,
    this.idempotencyKey,
    this.send,
  });

  /// Whether the first record's pages asked it (a member with no card yet).
  final bool first;
  final DrinkSelection drink;

  /// The chosen options, as the questionnaire stores them.
  final List<String> answers;
  final SensoryPage page;
  final Map<String, String> look;
  final String? idempotencyKey;

  /// Null while the answers were not sent.
  final KeptRecordSend? send;

  Map<String, Object?> toJson() => <String, Object?>{
    'first': first,
    'drink': _drinkToJson(drink.catalogDrink),
    'answers': answers,
    'page': page.name,
    'look': look,
    'key': ?(send == null ? null : idempotencyKey),
    'send': ?send?.name,
  };

  /// The record kept as [json]; null for anything that is not one.
  static KeptRecord? fromJson(Object? json) {
    if (json is! Map) return null;
    final drink = _drinkFromJson(json['drink']);
    final answers = json['answers'];
    final page = SensoryPage.values.asNameMap()[json['page']];
    final look = json['look'];
    if (drink == null || answers is! List || page == null) return null;
    final key = json['key'];
    return KeptRecord(
      first: json['first'] == true,
      drink: DrinkSelection.catalogMatch(drink),
      answers: <String>[...answers.whereType<String>()],
      page: page,
      look: <String, String>{
        if (look is Map)
          for (final MapEntry(:key, :value) in look.entries)
            if (key is String && value is String) key: value,
      },
      idempotencyKey: key is String ? key : null,
      send: key is String
          ? KeptRecordSend.values.asNameMap()[json['send']]
          : null,
    );
  }
}

Map<String, Object?> _drinkToJson(CatalogDrink drink) => <String, Object?>{
  'id': drink.id,
  'name': drink.displayName,
  'category': drink.category.name,
  'category_key': drink.categoryKey,
  'style_key': drink.styleKey,
  'style_label': drink.styleLabel,
  'abv': drink.abvPercent,
  'name_en': drink.nameEn,
  'photo_url': drink.photoUrl,
  'country': drink.countryCode,
  'region': drink.region,
  'traits': <String, String>{
    for (final MapEntry(:key, :value) in drink.traitEvidence.entries)
      key.name: value.name,
  },
};

CatalogDrink? _drinkFromJson(Object? json) {
  if (json is! Map) return null;
  final id = json['id'];
  final name = json['name'];
  if (id is! String || name is! String || name.trim().isEmpty) return null;
  String? text(String key) => json[key] is String ? json[key] as String : null;
  final abv = json['abv'];
  final traits = json['traits'];
  return CatalogDrink(
    id: id,
    displayName: name,
    category:
        DrinkCategory.values.asNameMap()[json['category']] ??
        DrinkCategory.other,
    categoryKey: text('category_key'),
    styleKey: text('style_key'),
    styleLabel: text('style_label'),
    abvPercent: abv is num ? abv.toDouble() : null,
    nameEn: text('name_en'),
    photoUrl: text('photo_url'),
    countryCode: text('country'),
    region: text('region'),
    traitEvidence: <DrinkTrait, DrinkTraitEvidence>{
      if (traits is Map)
        for (final MapEntry(:key, :value) in traits.entries)
          ?DrinkTrait.values.asNameMap()[key]: ?DrinkTraitEvidence.values
              .asNameMap()[value],
    },
  );
}

/// Keeps the record being answered on the phone as it changes, and gives
/// it back when the app starts again. One record is kept at a time: the
/// first record's pages and the record's own write the same one.
class RecordKeeper {
  RecordKeeper(SavedViews? phone) : _draft = KeptDraft(phone, 'record_draft');

  final KeptDraft _draft;

  /// Keeps the record as it stands: [drink] and the answers in [sensory],
  /// and how far [card] got with them. A card made ends the record, and
  /// nothing is kept.
  void keep({
    required bool first,
    required DrinkSelection? drink,
    required SensorySession sensory,
    required TasteCardFlowState card,
  }) {
    if (drink == null) return;
    if (card.phase == TasteCardFlowPhase.finalResult) return forget();
    final send = switch (card.phase) {
      TasteCardFlowPhase.submitting => KeptRecordSend.sending,
      TasteCardFlowPhase.retryable => KeptRecordSend.retryable,
      TasteCardFlowPhase.failure => KeptRecordSend.failed,
      _ => null,
    };
    final key = card.idempotencyKey;
    _draft.keep(
      KeptRecord(
        first: first,
        drink: drink,
        answers: sensory.keptAnswers,
        page: sensory.keptPage,
        look: Map.of(sensory.look),
        idempotencyKey: key,
        send: key == null ? null : send,
      ).toJson(),
    );
  }

  /// The record is finished with a card, or given up.
  void forget() => _draft.forget();

  /// The record kept for the signed-in account, if any.
  Future<KeptRecord?> read() async => KeptRecord.fromJson(await _draft.read());
}
