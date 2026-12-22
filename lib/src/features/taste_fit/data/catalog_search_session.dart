import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../core/errors/error_report.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import '../../catalog/data/discovery_events.dart';
import '../presentation/widgets/label_photo_flow.dart';
import 'label_photo_finder.dart';
import 'label_text_recognizer.dart';

/// The catalog results of one search screen: a typed name searched after a
/// short pause and paged as the list nears its end, or the lines read off a
/// label photo. Every new search outdates the one before, and a late answer
/// to an outdated search is dropped. A search that finds nothing and every
/// label read are reported to [events] as seen from [surface].
class CatalogSearchSession extends ChangeNotifier {
  CatalogSearchSession(
    this._gateway, {
    this.onPage,
    this.pageOf,
    this.events,
    this.surface = DiscoverySurface.record,
    this.kind,
  });

  final CatalogSearchGateway? Function() _gateway;
  final DiscoveryEventGateway? Function()? events;
  final DiscoverySurface surface;

  /// The 주종 a typed name is searched in, read at each page; null searches
  /// every 주종. A label read is never kept to one.
  final DrinkType? Function()? kind;

  /// Each page that arrives (the first, a label's, one more) with the search
  /// it answers; [isCurrent] tells whether that search still stands. When it
  /// returns a future, the page shows only once that has completed, so what
  /// it fetched for the page comes with it; the spinner stays meanwhile.
  final FutureOr<void> Function(List<CatalogDrink> page, int search)? onPage;

  /// Asks for a page of a typed name in place of the catalog's own search,
  /// for a screen whose server answers more with each drink.
  final Future<CatalogMatches> Function(String query, int offset)? pageOf;

  Future<CatalogMatches> _page(
    CatalogSearchGateway gateway,
    String query,
    int offset,
  ) => switch (pageOf) {
    final ask? => ask(query, offset),
    null => gateway.search(query, offset: offset, kind: kind?.call()),
  };

  List<CatalogDrink> matches = const <CatalogDrink>[];

  /// From the moment a name is typed until its results arrive.
  bool searching = false;

  /// Only while a request is on the wire, not during the typing pause, so a
  /// spinner does not flash on every key.
  bool requestInFlight = false;

  /// What the search failed with; null while it has not failed.
  Object? failure;
  bool get failed => failure != null;
  bool hasMore = false;

  /// The line the server says to show with the answer on screen.
  String? note;
  bool loadingMore = false;

  /// The label lines the matches came from; empty for a typed search.
  List<String> labelQueries = const <String>[];

  bool labelScanning = false;
  String? labelHint;

  /// The last label read was a back label that named no drink found, so the
  /// reader is asked for the front instead of told the drink is missing.
  bool labelBackSide = false;

  /// What [retry] repeats: the name last typed, or the lines last read off a
  /// label when that came after it.
  String _lastQuery = '';
  LabelPhotoRead? _lastLabelRead;
  ScanPhoto? _lastScanPhoto;

  Timer? _debounce;
  int _search = 0;
  bool _disposed = false;

  bool isCurrent(int search) => !_disposed && search == _search;

  /// The search the results on screen answer, as [onPage] is given it.
  int get current => _search;

  void _update() {
    if (!_disposed) notifyListeners();
  }

  void _drop() {
    matches = const <CatalogDrink>[];
    searching = false;
    requestInFlight = false;
    failure = null;
    hasMore = false;
    note = null;
    loadingMore = false;
    labelQueries = const <String>[];
    labelHint = null;
    labelScanning = false;
    labelBackSide = false;
  }

  /// Drops every result and outdates whatever is still running.
  void clear() {
    _debounce?.cancel();
    _search += 1;
    _drop();
    _update();
  }

  /// Searches [query] after a short pause, or at once when [immediate]. With
  /// [keepShown] the list on screen, and the spinner of a request still on
  /// the wire, stay until the new results come; otherwise the list empties.
  void search(String query, {bool immediate = false, bool keepShown = false}) {
    final gateway = _gateway();
    if (gateway == null || query.isEmpty) {
      clear();
      return;
    }
    _debounce?.cancel();
    _lastQuery = query;
    _lastLabelRead = null;
    _lastScanPhoto = null;
    final search = ++_search;
    final (shown, shownNote, onTheWire) = (matches, note, requestInFlight);
    _drop();
    if (keepShown) {
      matches = shown;
      note = shownNote;
      requestInFlight = onTheWire;
    }
    searching = true;
    _update();
    _debounce = Timer(
      immediate ? Duration.zero : const Duration(milliseconds: 250),
      () async {
        if (!isCurrent(search)) return;
        requestInFlight = true;
        _update();
        try {
          final found = await _page(gateway, query, 0);
          if (!isCurrent(search)) return;
          await _hold(found, search);
          if (!isCurrent(search)) return;
          matches = found;
          searching = false;
          requestInFlight = false;
          hasMore = found.hasMore;
          note = found.note;
          _update();
          if (found.isEmpty) {
            events?.call()?.record(
              DiscoveryEvent.searchEmpty,
              surface,
              query: query,
            );
          }
        } catch (error, stack) {
          if (!isCurrent(search)) return;
          if (error is! CatalogSearchException) {
            reportError(error, stack, where: 'catalog search');
          }
          matches = const <CatalogDrink>[];
          searching = false;
          requestInFlight = false;
          failure = error;
          _update();
        }
      },
    );
  }

  /// Repeats the search that failed: the label lines already read, so the
  /// reader is not sent back to the camera, or the typed name. Completes
  /// when a label's results are in, as [scanLabel] does.
  Future<void> retry() async {
    if (_lastLabelRead case final read?) {
      final scanPhoto = _lastScanPhoto;
      await _searchLabel((finder, _) {
        _lastLabelRead = read;
        _lastScanPhoto = scanPhoto;
        return finder.find(read, scanPhoto: scanPhoto);
      });
    } else {
      search(_lastQuery, immediate: true);
    }
  }

  /// Appends the next page of [query]'s matches; a failed page leaves the
  /// rows shown and the next scroll tries again.
  Future<void> loadMore(String query) async {
    final gateway = _gateway();
    if (gateway == null ||
        query.isEmpty ||
        !hasMore ||
        loadingMore ||
        searching) {
      return;
    }
    final search = _search;
    loadingMore = true;
    _update();
    CatalogMatches page;
    try {
      page = await _page(gateway, query, matches.length);
    } catch (_) {
      if (isCurrent(search)) {
        loadingMore = false;
        _update();
      }
      return;
    }
    if (!isCurrent(search)) return;
    final shown = {for (final drink in matches) drink.id};
    final added = page.where((drink) => !shown.contains(drink.id)).toList();
    await _hold(added, search);
    if (!isCurrent(search)) return;
    matches = List<CatalogDrink>.unmodifiable(<CatalogDrink>[
      ...matches,
      ...added,
    ]);
    hasMore = page.hasMore;
    loadingMore = false;
    _update();
  }

  /// Reads [photo]'s label with [recognizer] and finds its drinks
  /// ([LabelPhotoFinder]); an unreadable label leaves a hint instead.
  Future<void> scanLabel(
    LabelTextRecognizer recognizer,
    XFile photo, {
    ScanPhoto? scanPhoto,
  }) => _searchLabel(
    (finder, current) => finder.readAndFind(
      recognizer,
      photo.path,
      current: current,
      scanPhoto: scanPhoto,
      onRead: (read) {
        _lastLabelRead = read;
        _lastScanPhoto = scanPhoto;
      },
    ),
  );

  /// Finds a label's drinks with [find] and shows them.
  Future<void> _searchLabel(
    Future<LabelDrinks> Function(
      LabelPhotoFinder finder,
      bool Function() current,
    )
    find,
  ) async {
    final gateway = _gateway();
    if (gateway == null) return;
    final finder = LabelPhotoFinder(gateway);
    _debounce?.cancel();
    final search = ++_search;
    _drop();
    labelScanning = true;
    _update();
    try {
      final label = await find(finder, () => isCurrent(search));
      if (!isCurrent(search)) return;
      _lastScanPhoto = null;
      final found = label.drinks;
      final queries = label.queries;
      if (queries.isNotEmpty) {
        await _hold(found, search);
        if (!isCurrent(search)) return;
      }
      labelScanning = false;
      labelBackSide = label.backSide && found.isEmpty;
      if (queries.isEmpty) {
        labelHint = labelBackSide
            ? tasteFitLabelBackSideHint
            : tasteFitLabelUnreadableHint;
        _update();
        return;
      }
      labelQueries = queries;
      matches = found;
      // The label names a brand and not which bottle of it.
      if (label.tied) labelHint = tasteFitLabelTiedHint;
      _update();
      final sink = events?.call();
      if (found.isNotEmpty) {
        sink?.record(
          DiscoveryEvent.labelMatch,
          surface,
          drinkId: found.first.id,
          query: queries.join(' '),
        );
      } else {
        sink?.record(
          DiscoveryEvent.labelMiss,
          surface,
          query: labelQueries.join(' '),
        );
      }
    } on CatalogSearchException catch (error) {
      if (!isCurrent(search)) return;
      labelScanning = false;
      failure = error;
      _update();
    } catch (error, stack) {
      if (!isCurrent(search)) return;
      reportError(error, stack, where: 'label scan');
      labelScanning = false;
      labelHint = tasteFitLabelUnreadableHint;
      _update();
    }
  }

  /// Hands [page] to [onPage] and waits for what it returns. A failure
  /// there is reported and the page still shows.
  Future<void> _hold(List<CatalogDrink> page, int search) async {
    try {
      await onPage?.call(page, search);
    } catch (error, stack) {
      reportError(error, stack, where: 'catalog search page');
    }
  }

  /// Reports [drinkId] as the drink the reader chose among what the label
  /// photo on screen found, with the lines that found it; nothing when no
  /// label is on screen.
  void recordLabelPick(String drinkId) {
    if (labelQueries.isEmpty) return;
    events?.call()?.record(
      DiscoveryEvent.labelPick,
      surface,
      drinkId: drinkId,
      query: labelQueries.join(' '),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
