import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../data/tasting_note_gateway.dart';
import '../../../../widgets/failure_words.dart';

/// What the member entered on the 테이스팅 노트 of the record a saved card
/// shows: the look, the way it was drunk, the occasion, the price and the
/// 총평. It reads the note once when made, for the card, its note and its ⋮
/// menu alike; the note's form keeps its changes at once on 완료.
class TastingNoteEditor extends ChangeNotifier {
  TastingNoteEditor({
    required this.recordId,
    required this.gateway,
    this.onListedSaved,
  }) {
    unawaited(_load());
  }

  final String recordId;
  final TastingNoteGateway gateway;

  /// Called after a save that changed what lists of records show (the
  /// price, where it was bought, the 총평, with whom and where, the pairing
  /// and the stars), so they reload.
  final VoidCallback? onListedSaved;

  /// The fields of the note a list of records shows.
  static const _listed = {
    'price_won',
    'purchase_place',
    'memo',
    'companion_place',
    'pairing',
    'rating',
  };

  /// The note as the server last gave it; null before it has answered.
  TastingNote? get note => _note;
  TastingNote? _note;

  /// The read on its way, so a change made meanwhile waits for that one.
  Future<bool>? _reading;
  bool _disposed = false;

  /// The ways it was drunk, as chosen; none with nothing entered.
  List<String> get servings => _note?.serving ?? const <String>[];

  /// Whether the note has been read, so a blank field is known to be blank.
  bool get settled => _note != null;

  /// Whether the first read has ended, read or failed: until then the card
  /// shows no price line, so a stored price never flashes as empty.
  bool get readEnded => _readEnded;
  bool _readEnded = false;

  /// Reads the note when it has not been read; false when it could not be.
  Future<bool> read() async => _note != null || await _load();

  Future<bool> _load() => _reading ??= _read().whenComplete(() {
    _reading = null;
    // A failed read is told once it has ended.
    if (!_disposed) notifyListeners();
  });

  /// What the last read failed with; null when it went through.
  Object? get readError => _loadError;
  Object? _loadError;

  /// What the note failed to be read with, while it is not read and no
  /// read is on its way; null otherwise.
  Object? get loadError =>
      _note != null || _reading != null ? null : _loadError;

  /// Reads the note again: after a failed read, or once it was kept from
  /// elsewhere.
  void reload() {
    _loadError = null;
    final reading = _load();
    notifyListeners();
    unawaited(reading);
  }

  /// Reads the note when it has not been read; gives what that failed
  /// with, or null once it is read.
  Future<Object?> ensureRead() async {
    if (_note != null) return null;
    return await _load() ? null : _loadError ?? StateError('not read');
  }

  Future<bool> _read() async {
    try {
      final note = await gateway.load(recordId);
      if (_disposed) return false;
      _note = note;
      _loadError = null;
      return true;
    } catch (error) {
      // The next change, or the note's 다시 시도, reads it again.
      _loadError = error;
      return false;
    } finally {
      if (!_disposed) {
        _readEnded = true;
        notifyListeners();
      }
    }
  }

  /// Keeps every field [patch] sets at once. Returns what went wrong, or
  /// null: a note that could not be read first worded by [readFailed], a
  /// save by [failed] (a dead connection by its own words). On success the
  /// note is what the server kept.
  Future<String?> save(
    TastingNotePatch patch, {
    String failed = '테이스팅 노트를 저장하지 못했어요. 다시 시도해 주세요.',
    String readFailed = '테이스팅 노트를 불러오지 못했어요. 다시 시도해 주세요.',
  }) async {
    if (_disposed || patch.isEmpty) return null;
    if (!await read()) return failureLine(_loadError, readFailed);
    try {
      final kept = await gateway.save(recordId, patch);
      if (_disposed) return null;
      _note = kept;
    } on TastingNoteException catch (error) {
      return error.message;
    } catch (error) {
      return failureLine(error, failed);
    }
    notifyListeners();
    if (patch.toJson().keys.any(_listed.contains)) onListedSaved?.call();
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
