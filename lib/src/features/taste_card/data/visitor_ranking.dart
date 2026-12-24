import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/catalog/drink_type.dart';
import '../../taste_fit/data/taste_fit_gateway.dart';

/// Asks the server for the price bands a visitor may pick, and with [band]
/// for the best fitting bottles of that band: of the recorded drink's 주종,
/// or of [kind].
typedef VisitorRankingAsk =
    Future<VisitorRankingView> Function({DrinkType? kind, String? band});

/// One 주종's bands and the rankings already read of them.
class _Shelf {
  List<PriceBand> bands = const <PriceBand>[];
  String? band;

  /// The bands are being asked for.
  bool opening = false;

  /// The bands could not be had.
  bool unread = false;
  final rankings = <String, VisitorRankingView>{};
  final asking = <String>{};
  final failed = <String>{};
}

/// The bottles that fit a visitor's one record, by 주종 and price band. It
/// opens on the recorded drink's own 주종, in the band the server opens on,
/// and keeps what it has read, so going back to a band shows it at once.
class VisitorRanking extends ChangeNotifier {
  VisitorRanking(this._ask, {required this.ownKind}) : _kind = ownKind {
    unawaited(_open(ownKind));
    _patience = Timer(longestWait, _settle);
  }

  final VisitorRankingAsk _ask;

  /// The recorded drink's 주종: only its bottles are judged by the record;
  /// the others are guessed from it.
  final DrinkType ownKind;

  /// How long the page before the ranking waits for it at most.
  static const longestWait = Duration(seconds: 4);

  late final Timer _patience;
  final _shelves = <DrinkType, _Shelf>{};
  DrinkType _kind;
  bool _disposed = false;

  /// Whether the first ranking has come, failed or been waited for long
  /// enough.
  bool settled = false;

  /// The 주종 chosen, and all of them with the record's own first.
  DrinkType get kind => _kind;
  late final List<DrinkType> kinds = <DrinkType>[
    ownKind,
    for (final kind in const <DrinkType>[
      DrinkType.whisky,
      DrinkType.wine,
      DrinkType.sake,
      DrinkType.koreanTraditional,
    ])
      if (kind != ownKind) kind,
  ];

  bool get guessing => _kind != ownKind;

  _Shelf get _shelf => _shelves[_kind] ??= _Shelf();

  /// Cheapest first, 상관없어요 last; empty until they come.
  List<PriceBand> get bands => _shelf.bands;
  String? get band => _shelf.band;

  /// The chosen band's bottles; null while they are asked for or when they
  /// could not be had.
  List<FitListRowView>? get rows => _shelf.rankings[_shelf.band]?.rows;

  /// What is chosen could not be had.
  bool get failed => _shelf.unread || _shelf.failed.contains(_shelf.band);

  void chooseKind(DrinkType kind) {
    if (kind == _kind && !failed) return;
    _kind = kind;
    if (_shelf.bands.isEmpty) {
      unawaited(_open(kind));
    } else if (_shelf.failed.contains(_shelf.band)) {
      unawaited(_read(kind, _shelf.band!));
    }
    notifyListeners();
  }

  void chooseBand(String band) {
    _shelf.band = band;
    unawaited(_read(_kind, band));
    notifyListeners();
  }

  void retry() => chooseKind(_kind);

  /// The record's own 주종 is not named: the server knows it.
  DrinkType? _named(DrinkType kind) => kind == ownKind ? null : kind;

  Future<void> _open(DrinkType kind) async {
    final shelf = _shelves[kind] ??= _Shelf();
    if (shelf.opening) return;
    shelf
      ..opening = true
      ..unread = false;
    try {
      final view = await _ask(kind: _named(kind));
      shelf
        ..bands = view.bands
        ..band = view.openingBand ?? view.bands.firstOrNull?.key
        ..unread = view.bands.isEmpty;
    } on Object {
      shelf.unread = true;
    }
    shelf.opening = false;
    if (_disposed) return;
    if (shelf.band case final band? when !shelf.unread) {
      unawaited(_read(kind, band));
    } else {
      _settle();
    }
    notifyListeners();
  }

  Future<void> _read(DrinkType kind, String band) async {
    final shelf = _shelves[kind]!;
    if (shelf.rankings.containsKey(band) || !shelf.asking.add(band)) return;
    shelf.failed.remove(band);
    try {
      shelf.rankings[band] = await _ask(kind: _named(kind), band: band);
    } on Object {
      shelf.failed.add(band);
    }
    shelf.asking.remove(band);
    if (_disposed) return;
    _settle();
    notifyListeners();
  }

  void _settle() {
    if (settled || _disposed) return;
    _patience.cancel();
    settled = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _patience.cancel();
    super.dispose();
  }
}
