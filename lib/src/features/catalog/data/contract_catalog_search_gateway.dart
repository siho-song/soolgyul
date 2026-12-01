import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/contract/api.g.dart';
import '../../../core/errors/error_report.dart';
import 'catalog_drink.dart';
import 'catalog_search_gateway.dart';

/// Asks the server's label judge: the function's body in, its answer out.
/// `null` when nobody is signed in, whom alone the function answers.
typedef LabelPickInvoker = Future<dynamic> Function(Map<String, dynamic> body);

/// The label judge through Supabase, for a signed-in member only.
LabelPickInvoker? Function() supabaseLabelPick(SupabaseClient client) =>
    () => client.auth.currentSession == null
    ? null
    : (body) async =>
          (await client.functions.invoke('label-pick', body: body)).data;

/// The catalog through the contract's operations: every drink comes as the
/// contract's Drink, and what to say about a search and whether more pages
/// follow come from the server.
class ContractCatalogSearchGateway
    implements
        CatalogSearchGateway,
        LabelWordSearch,
        LabelPhotoJudge,
        PhotoDrinksSearch {
  ContractCatalogSearchGateway(
    this._api, {
    LabelPickInvoker? Function()? labelPickInvoker,
  }) : _labelPickInvoker = labelPickInvoker ?? (() => null);

  final SoolgyulApi _api;
  final LabelPickInvoker? Function() _labelPickInvoker;

  /// How long a photo's drinks may take. A cart answers in three to five
  /// seconds, a long menu in up to fifteen.
  static const Duration _photoDrinksWait = Duration(seconds: 30);

  /// How long the judge may take before the label match's own answer
  /// stands. The judge mostly answers in two seconds, and in four to six
  /// when it also looks at the catalog's photo, at times in more.
  static const Duration _judgeWait = Duration(seconds: 12);

  CatalogDrink _drink(Drink drink, {Object? labelFacts}) => CatalogDrink.of(
    drink,
    _api,
    labelFacts: DrinkLabelFacts.fromJson(labelFacts),
  );

  @override
  Future<CatalogMatches> search(String query, {int offset = 0}) async {
    final words = query.trim();
    if (words.isEmpty) return CatalogMatches(const <CatalogDrink>[]);
    try {
      final answer = await _api.searchCatalog(
        query: words,
        offset: offset < 0 ? 0 : offset,
      );
      return CatalogMatches(
        [for (final drink in answer.drinks) _drink(drink)],
        note: answer.note,
        hasMore: answer.hasMore,
      );
    } catch (error, stack) {
      _failed(error, stack);
    }
  }

  @override
  Future<List<List<CatalogDrink>>> searchLabelLines(List<String> lines) async {
    final answers = List<List<CatalogDrink>>.generate(
      lines.length,
      (_) => <CatalogDrink>[],
    );
    if (lines.isEmpty) return answers;
    try {
      final found = await _api.findLabelLineDrinks(
        lines: lines
            .take(SoolgyulApi.findLabelLineDrinksLinesMaxItems)
            .toList(growable: false),
      );
      for (final row in found) {
        if (row.line >= answers.length) continue;
        answers[row.line].add(_drink(row.drink, labelFacts: row.labelFacts));
      }
      return answers;
    } catch (error, stack) {
      _failed(error, stack);
    }
  }

  @override
  Future<List<CatalogDrink>> suggestedDrinks({bool forEveryone = false}) async {
    try {
      final drinks = await _api.getSuggestedDrinks(forEveryone: forEveryone);
      return [for (final drink in drinks) _drink(drink)];
    } catch (error, stack) {
      _failed(error, stack);
    }
  }

  @override
  Future<List<LabelCandidate>> searchByLabelWords(
    List<String> words, {
    List<String> alsoIds = const <String>[],
    int most = LabelWordSearch.mostFound,
  }) async {
    if (words.isEmpty && alsoIds.isEmpty) return const <LabelCandidate>[];
    try {
      final found = await _api.findLabelWordDrinks(
        words: words,
        alsoIds: alsoIds,
        limit: most.clamp(
          SoolgyulApi.findLabelWordDrinksLimitMin,
          SoolgyulApi.findLabelWordDrinksLimitMax,
        ),
      );
      return <LabelCandidate>[
        for (final row in found)
          LabelCandidate(
            drink: _drink(row.drink, labelFacts: row.labelFacts),
            kind: row.drink.categoryKey,
            nameRarity: <String, double>{
              for (final MapEntry(:key, :value) in row.nameRarity.entries)
                key: value.toDouble(),
            },
            found: row.found.toDouble(),
          ),
      ];
    } catch (error, stack) {
      _failed(error, stack);
    }
  }

  @override
  Future<String?> pickByPhoto(
    Uint8List photo,
    List<String> candidateIds, {
    required bool appSure,
  }) async {
    final invoke = _labelPickInvoker();
    if (invoke == null || candidateIds.isEmpty) {
      throw const LabelPhotoJudgeException();
    }
    try {
      final answer = await invoke(<String, dynamic>{
        'photo': base64Encode(photo),
        'candidate_ids': candidateIds
            .take(LabelPhotoJudge.maxCandidates)
            .toList(growable: false),
        'app_sure': appSure,
      }).timeout(_judgeWait);
      if (answer is! Map || !answer.containsKey('drink_id')) {
        throw const FormatException('the label pick names no drink_id');
      }
      final drinkId = answer['drink_id'];
      return drinkId is String ? drinkId : null;
    } catch (error, stack) {
      // A refusal, a slow answer or a phone without a network is ordinary.
      if (error is! FunctionException &&
          error is! TimeoutException &&
          error is! AuthException) {
        reportError(error, stack, where: 'label pick');
      }
      throw const LabelPhotoJudgeException();
    }
  }

  @override
  Future<PhotoDrinks> drinksOnPhoto(
    List<PhotoLine> lines,
    PhotoList list,
  ) async {
    if (lines.isEmpty) throw const PhotoDrinksException();
    try {
      final answer = await _api
          .findDrinksOnPhoto(
            kind: list,
            lines: <PhotoLine>[
              for (final line in lines.take(
                SoolgyulApi.findDrinksOnPhotoLinesMaxItems,
              ))
                PhotoLine(
                  text: line.text.length > PhotoLine.textMaxLength
                      ? line.text.substring(0, PhotoLine.textMaxLength)
                      : line.text,
                  left: line.left.clamp(PhotoLine.leftMin, PhotoLine.leftMax),
                  top: line.top.clamp(PhotoLine.topMin, PhotoLine.topMax),
                ),
            ],
          )
          .timeout(_photoDrinksWait);
      return PhotoDrinks(
        found: [for (final drink in answer.found) _drink(drink)],
        missed: answer.missed,
      );
    } catch (error, stack) {
      // A refusal, a slow answer or a phone without a network is ordinary.
      if (error is! ApiFailure && error is! TimeoutException) {
        reportError(error, stack, where: 'photo drinks');
      }
      throw const PhotoDrinksException();
    }
  }

  /// A refusal from the server is ordinary; anything else (no network, an
  /// answer of another shape) is reported.
  static Never _failed(Object error, StackTrace stack) {
    if (error is! ApiFailure) {
      reportError(error, stack, where: 'catalog search');
    }
    throw CatalogSearchException(cause: error);
  }
}
