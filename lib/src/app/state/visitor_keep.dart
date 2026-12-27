import 'dart:math';

import '../../core/browser_keep.dart';
import '../../core/sensory/sensory_question_flow.dart';
import '../../features/catalog/data/catalog_drink.dart';
import '../../features/taste_card/data/taste_card_result.dart';
import '../../core/contract/api.g.dart' as wire;
import '../../features/taste_card/data/taste_card_wire.dart';
import '../../navigation/app_route.dart';

/// What a web visitor has answered so far: the drink, the answers by their
/// stored ids and the page they were on, and the colour and texture.
class KeptAnswers {
  const KeptAnswers({
    required this.drink,
    required this.onQuestions,
    this.answers,
    this.page,
    this.look = const <String, String>{},
    this.idempotencyKey,
    this.anonymousSessionId,
  });

  final CatalogDrink drink;

  /// Whether the visitor was on the questions; otherwise on the drink
  /// search, come back from them.
  final bool onQuestions;

  /// `null` before the questions were first shown.
  final List<String>? answers;
  final SensoryPage? page;
  final Map<String, String> look;

  /// The key and the visitor's session the answers were last sent under,
  /// while their card has not arrived; both `null` before they were sent.
  /// Sent again unchanged under them, the server gives back the card it
  /// already made rather than making, and counting, a second one.
  final String? idempotencyKey;
  final String? anonymousSessionId;
}

/// Where a web page load picks up from.
sealed class VisitorResume {
  const VisitorResume();

  /// The pages it opens on, the last on top.
  List<AppRoute> get stack;
}

/// The answers the visitor was giving, on the page they were on.
final class ResumeAnswers extends VisitorResume {
  const ResumeAnswers(this.kept);

  final KeptAnswers kept;

  @override
  List<AppRoute> get stack => <AppRoute>[
    AppRoute.onboardingWelcome,
    AppRoute.onboardingSearch,
    if (kept.onQuestions) AppRoute.onboardingQuestions,
  ];
}

/// The card the visitor was looking at.
final class ResumeCard extends VisitorResume {
  const ResumeCard(this.card);

  final TasteCardResult card;

  @override
  List<AppRoute> get stack => const <AppRoute>[
    AppRoute.onboardingWelcome,
    AppRoute.onboardingResult,
  ];
}

/// A web visitor's answers and card, kept in their own browser so a page
/// loaded anew (a refresh, a tab closed and opened again) goes on from
/// where they were. The answers are kept as they change until the card is
/// made; the card is kept for [cardKeptFor] after it was made, with the
/// ticket that takes it into the app. Nothing else of the visitor is kept.
class VisitorKeep {
  VisitorKeep(this._keep, {this.now = DateTime.now});

  final BrowserKeep _keep;
  final DateTime Function() now;

  // One fair draw per browser. The server pins it on the first view of
  // each card, so another device opening the QR cannot switch the group.
  late final bool withSearch = _assignSearch();
  bool _assignSearch() {
    const key = 'ranking_search_v1';
    if (_keep.read(key) case final bool saved) return saved;
    final value = Random().nextBool();
    _keep.write(key, value);
    return value;
  }

  static const cardKeptFor = Duration(hours: 24);

  static const _answersName = 'answers';
  static const _cardName = 'card';
  static const _cardMadeName = 'card_made_at';
  static const _onCardName = 'on_card';
  static const _openedAppName = 'opened_app';

  // Retry only for the matching card while its existing ticket is kept.
  static const _unsent = 'unsent_store_click';
  void rememberClick(String id) => _keep.write(_unsent, id);
  void clearClick(String id) {
    if (_keep.read(_unsent) == id) _keep.remove(_unsent);
  }

  TasteCardPendingConversion? pendingClick() {
    final id = _keep.read(_unsent);
    if (id is! String) return null;
    final ticket = readCard()?.pendingConversion;
    if (ticket?.resultId == id) return ticket;
    clearClick(id);
    return null;
  }

  /// An iPhone returning from the store can open this card without pasting.
  bool get openedApp => _cardFresh() && _keep.read(_openedAppName) == true;
  void markOpenedApp() => _keep.write(_openedAppName, true);

  /// Where this page load goes on from: the answers being given, else the
  /// card the visitor was looking at; `null` starts at the intro.
  VisitorResume? resume() {
    if (_readAnswers() case final kept?) return ResumeAnswers(kept);
    if (_keep.read(_onCardName) == true) {
      if (readCard() case final card?) return ResumeCard(card);
    }
    return null;
  }

  void keepAnswers(KeptAnswers kept) => _keep.write(_answersName, {
    'drink': _drinkJson(kept.drink),
    'on_questions': kept.onQuestions,
    'answers': kept.answers,
    'page': kept.page?.name,
    'look': kept.look,
    if (kept.idempotencyKey case final key?)
      if (kept.anonymousSessionId case final session?)
        'send': {'key': key, 'session': session},
  });

  void forgetAnswers() => _keep.remove(_answersName);

  /// The card was made: it is kept from now on, the answers it was made
  /// from are not, and the visitor is on it.
  void keepCard(Object wire) {
    _keep
      ..remove(_unsent)
      ..remove(_openedAppName)
      ..write(_cardName, wire)
      ..write(_cardMadeName, now().toUtc().toIso8601String())
      ..write(_onCardName, true);
    forgetAnswers();
  }

  /// Whether the visitor is looking at the kept card.
  set onCard(bool value) =>
      value ? _keep.write(_onCardName, true) : _keep.remove(_onCardName);

  /// Whether a card made within [cardKeptFor] is kept.
  bool get hasCard => _cardFresh();

  /// The card made within [cardKeptFor]; `null` when there is none, or it
  /// is older and forgotten now.
  TasteCardResult? readCard() {
    if (!_cardFresh()) {
      _forgetCard();
      return null;
    }
    try {
      return TasteCardWire.result(
        wire.TasteCard.fromJson(
          Map<String, Object?>.from(_keep.read(_cardName)! as Map),
        ),
      );
    } catch (_) {
      // A card of a format this page no longer reads is no card.
      _forgetCard();
      return null;
    }
  }

  bool _cardFresh() {
    final made = _keep.read(_cardMadeName);
    final at = made is String ? DateTime.tryParse(made) : null;
    return at != null && now().difference(at) < cardKeptFor;
  }

  void _forgetCard() {
    _keep
      ..remove(_unsent)
      ..remove(_openedAppName)
      ..remove(_cardName)
      ..remove(_cardMadeName)
      ..remove(_onCardName);
  }

  KeptAnswers? _readAnswers() {
    final value = _keep.read(_answersName);
    final kept = value is Map ? _answersOf(value) : null;
    if (kept == null && value != null) forgetAnswers();
    return kept;
  }

  static KeptAnswers? _answersOf(Map<dynamic, dynamic> value) {
    final drink = _drinkOf(value['drink']);
    if (drink == null) return null;
    final answers = value['answers'];
    final page = value['page'];
    final look = value['look'];
    final send = value['send'];
    final key = send is Map ? send['key'] : null;
    final session = send is Map ? send['session'] : null;
    final sent = key is String && session is String;
    return KeptAnswers(
      drink: drink,
      onQuestions: value['on_questions'] == true,
      answers: answers is List ? answers.whereType<String>().toList() : null,
      page: page is String ? SensoryPage.values.asNameMap()[page] : null,
      look: <String, String>{
        if (look is Map)
          for (final MapEntry(:key, :value) in look.entries)
            if (key is String && value is String) key: value,
      },
      idempotencyKey: sent ? key : null,
      anonymousSessionId: sent ? session : null,
    );
  }

  static Map<String, Object?> _drinkJson(CatalogDrink drink) => {
    'id': drink.id,
    'name': drink.displayName,
    'category': drink.category.name,
    'name_en': drink.nameEn,
    'photo_url': drink.photoUrl,
    'country': drink.countryCode,
    'region': drink.region,
    'category_key': drink.categoryKey,
    'style_key': drink.styleKey,
    'style_label': drink.styleLabel,
    'abv': drink.abvPercent,
  };

  static CatalogDrink? _drinkOf(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final name = value['name'];
    final category = DrinkCategory.values.asNameMap()[value['category']];
    if (id is! String || name is! String || name.trim().isEmpty) return null;
    if (category == null) return null;
    String? text(String key) => switch (value[key]) {
      final String text => text,
      _ => null,
    };
    final abv = value['abv'];
    return CatalogDrink(
      id: id,
      displayName: name,
      category: category,
      nameEn: text('name_en'),
      photoUrl: text('photo_url'),
      countryCode: text('country'),
      region: text('region'),
      categoryKey: text('category_key'),
      styleKey: text('style_key'),
      styleLabel: text('style_label'),
      abvPercent: abv is num ? abv.toDouble() : null,
    );
  }
}
