import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../catalog/data/catalog_drink.dart';
import 'taste_fit_verdict.dart';

/// Where the photos of a judgment came from: a bottle's label through the
/// label camera, a menu through the menu camera, or a photo from the album.
enum FitJudgmentSource {
  bottle('bottle', '술병'),
  menu('menu', '메뉴판'),
  album('album', '앨범');

  const FitJudgmentSource(this.wire, this.label);

  final String wire;
  final String label;

  static FitJudgmentSource? fromWire(Object? wire) {
    for (final source in values) {
      if (source.wire == wire) return source;
    }
    return null;
  }
}

/// One camera or album judgment: the drinks it found, in the order found.
class FitJudgment {
  const FitJudgment({
    required this.id,
    required this.source,
    required this.judgedAt,
    required this.drinks,
  });

  final String id;
  final FitJudgmentSource source;
  final DateTime judgedAt;
  final List<CatalogDrink> drinks;
}

class FitJudgmentsPage {
  const FitJudgmentsPage({required this.judgments, required this.total});
  final List<FitJudgment> judgments;
  final int total;
}

/// 최근 판정한 술, kept on the account: the saved drinks gateway carries it,
/// as one more list of the member's bottles.
abstract interface class FitJudgments {
  /// Newest first; [source] keeps one kind.
  Future<FitJudgmentsPage> judgments({
    FitJudgmentSource? source,
    int offset = 0,
    int limit = 20,
  });

  /// Keeps [drinkIds] as a new judgment, or as [judgmentId]'s grown list.
  /// The judgment's id; `null` when none of them could be kept.
  Future<String?> keepJudgment(
    FitJudgmentSource source,
    List<String> drinkIds, {
    String? judgmentId,
  });

  Future<void> deleteJudgments(List<String> judgmentIds);

  Future<void> clearJudgments();
}

/// The member's judgments as the screens share them: [changes] goes up
/// whenever one is kept, taken out or all are cleared, so a list on screen
/// loads again.
class FitJudgmentLog {
  FitJudgmentLog(this.gateway);

  final FitJudgments gateway;
  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// The record of one judgment from [source], kept as its list grows.
  FitJudgmentRecord start(FitJudgmentSource source) =>
      FitJudgmentRecord._(this, source);

  Future<void> delete(List<String> judgmentIds) async {
    await gateway.deleteJudgments(judgmentIds);
    changes.value++;
  }

  Future<void> clear() async {
    await gateway.clearJudgments();
    changes.value++;
  }
}

/// One judgment being made: every time its list grows, the whole list is
/// kept under the same judgment. The writes run one after another; one that
/// fails is let go, and the next carries the whole list again.
class FitJudgmentRecord {
  FitJudgmentRecord._(this._log, this.source);

  final FitJudgmentLog _log;
  final FitJudgmentSource source;
  String? _id;
  Future<void> _writing = Future<void>.value();

  /// Keeps the drinks of [finds], the judgment's whole list in the order
  /// found, that [fit] gave a face: the ones its ranking shows.
  void keep(List<CatalogDrink> finds, TasteFitResponse? fit) {
    final ids = <String>[
      for (final drink in finds)
        if (fit != null && fit.hasCards)
          if (fit.verdictFor(drink.id)?.badge case final badge?
              when badge != TasteFitBadge.noInfo)
            drink.id,
    ];
    if (ids.isEmpty) return;
    _writing = _writing.then((_) async {
      try {
        final id = await _log.gateway.keepJudgment(
          source,
          ids,
          judgmentId: _id,
        );
        if (id == null) return;
        _id = id;
        _log.changes.value++;
      } catch (_) {
        // The judgment on screen goes on; it is kept with the next find.
      }
    });
    unawaited(_writing);
  }
}
