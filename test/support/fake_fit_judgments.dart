import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_fit/data/fit_judgments.dart';

/// Keeps judgments in memory, newest first, as the account would; the
/// drinks of a kept one are looked up in [catalog] by id.
class FakeFitJudgments implements FitJudgments {
  FakeFitJudgments({
    List<FitJudgment> stored = const <FitJudgment>[],
    this.catalog = const <CatalogDrink>[],
    this.shown,
  }) : stored = <FitJudgment>[...stored];

  final List<FitJudgment> stored;
  final List<CatalogDrink> catalog;

  /// The drinks the server's verdicts show, which alone a judgment keeps;
  /// `null` shows every drink.
  final Set<String>? shown;
  final List<FitJudgmentSource?> askedSources = <FitJudgmentSource?>[];
  final Map<String, List<String>> _ids = <String, List<String>>{};
  bool failLoad = false;
  bool failWrite = false;
  int _next = 0;

  List<String> drinkIdsOf(String id) =>
      _ids[id] ??
      <String>[
        for (final drink in stored.firstWhere((j) => j.id == id).drinks)
          drink.id,
      ];

  @override
  Future<FitJudgmentsPage> judgments({
    FitJudgmentSource? source,
    int offset = 0,
    int limit = 20,
  }) async {
    askedSources.add(source);
    if (failLoad) throw StateError('offline');
    final kept = <FitJudgment>[
      for (final judgment in stored)
        if (source == null || judgment.source == source) judgment,
    ];
    return FitJudgmentsPage(
      judgments: kept.skip(offset).take(limit).toList(),
      total: kept.length,
    );
  }

  @override
  Future<String?> keepJudgment(
    FitJudgmentSource source,
    List<String> drinkIds, {
    String? judgmentId,
  }) async {
    if (failWrite) throw StateError('offline');
    final kept = <String>[
      for (final drinkId in drinkIds)
        if (shown?.contains(drinkId) ?? true) drinkId,
    ];
    if (kept.isEmpty) return null;
    final id = judgmentId ?? 'judgment-${_next++}';
    _ids[id] = kept;
    final drinks = <CatalogDrink>[
      for (final drinkId in kept)
        catalog.firstWhere(
          (drink) => drink.id == drinkId,
          orElse: () => CatalogDrink(
            id: drinkId,
            displayName: drinkId,
            category: DrinkCategory.other,
          ),
        ),
    ];
    final judgment = FitJudgment(
      id: id,
      source: source,
      judgedAt: DateTime(2026, 11, 30),
      drinks: drinks,
    );
    final at = stored.indexWhere((one) => one.id == id);
    if (at >= 0) {
      stored[at] = judgment;
    } else {
      stored.insert(0, judgment);
    }
    return id;
  }

  @override
  Future<void> deleteJudgments(List<String> judgmentIds) async {
    if (failWrite) throw StateError('offline');
    stored.removeWhere((one) => judgmentIds.contains(one.id));
  }

  @override
  Future<void> clearJudgments() async {
    if (failWrite) throw StateError('offline');
    stored.clear();
  }
}
