import 'saved_views.dart';

/// One piece of unfinished work (a record's answers, a note being written,
/// an inquiry) kept on the phone for the signed-in account under [name],
/// so that the phone closing the app in the background does not lose it.
///
/// Each change is written as it comes. Writes never overlap: of the changes
/// that wait for the write on its way, only the newest is written after it.
/// Like every [SavedViews] copy it belongs to one account and goes when the
/// account signs out; one that cannot be written is simply not kept.
class KeptDraft {
  KeptDraft(this._phone, this.name, {this.keepNewest});

  final SavedViews? _phone;
  final String name;

  /// With it, only that many drafts of [name]'s prefix stay, the newest.
  final int? keepNewest;

  Future<void> Function(SavedViews phone)? _next;
  Future<void>? _writing;

  /// Keeps [json] as the draft, in place of what was kept.
  void keep(Object? json) =>
      _schedule((phone) => phone.write(name, json, keepNewest: keepNewest));

  /// Forgets the draft: the work was finished, or given up.
  void forget() => _schedule((phone) => phone.remove(name));

  /// The draft kept, once the writes on their way have landed; null when
  /// nothing is kept.
  Future<Object?> read() async {
    final phone = _phone;
    if (phone == null) return null;
    await _writing;
    return phone.read(name);
  }

  void _schedule(Future<void> Function(SavedViews phone) write) {
    if (_phone == null) return;
    _next = write;
    _writing ??= _drain();
  }

  Future<void> _drain() async {
    for (var write = _next; write != null; write = _next) {
      _next = null;
      try {
        await write(_phone!);
      } catch (_) {
        // Not kept this time; the next change writes again.
      }
    }
    _writing = null;
  }
}
