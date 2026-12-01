import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../data/tasting_note_gateway.dart';
import '../../../../widgets/failure_words.dart';

/// What the member entered on the 테이스팅 노트 tab of the record a saved
/// card shows: the look, the way it was drunk, the occasion. It reads them
/// once when made; the note's form keeps its changes at once on 완료.
class TastingNoteEditor extends ChangeNotifier {
  TastingNoteEditor({required this.recordId, required this.gateway}) {
    unawaited(_load());
  }

  final String recordId;
  final TastingNoteGateway gateway;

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

  Future<bool> _load() =>
      _reading ??= _read().whenComplete(() => _reading = null);

  /// What the last read failed with; null when it went through.
  Object? _loadError;

  Future<bool> _read() async {
    try {
      final note = await gateway.load(recordId);
      if (_disposed) return false;
      _note = note;
      _loadError = null;
      notifyListeners();
      return true;
    } catch (error) {
      // The next change reads it again.
      _loadError = error;
      return false;
    }
  }

  /// Keeps every field [patch] sets at once. Returns what went wrong, or
  /// null; on success the note is what the server kept.
  Future<String?> save(TastingNotePatch patch) async {
    if (_disposed || patch.isEmpty) return null;
    if (_note == null && !await _load()) {
      return failureLine(_loadError, '테이스팅 노트를 불러오지 못했어요. 다시 시도해 주세요.');
    }
    try {
      final kept = await gateway.save(recordId, patch);
      if (_disposed) return null;
      _note = kept;
    } on TastingNoteException catch (error) {
      return error.message;
    } catch (error) {
      return failureLine(error, '테이스팅 노트를 저장하지 못했어요. 다시 시도해 주세요.');
    }
    notifyListeners();
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
