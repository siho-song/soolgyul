import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// What a web visitor's own browser keeps for them between page loads, as
/// JSON under a name. Nothing of it reaches the server. Reading and writing
/// never fail the page: a value that cannot be read is no value.
abstract interface class BrowserKeep {
  /// The value kept under [name], decoded; `null` when there is none.
  Object? read(String name);

  void write(String name, Object? json);

  void remove(String name);
}

/// [BrowserKeep] in the browser's local storage, which the preferences
/// plugin writes to on the web. The preferences are read once at start, so
/// reading is immediate.
class LocalBrowserKeep implements BrowserKeep {
  LocalBrowserKeep(this._preferences);

  final SharedPreferences _preferences;

  static String _key(String name) => 'visitor.$name';

  @override
  Object? read(String name) {
    final text = _preferences.getString(_key(name));
    if (text == null) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  @override
  void write(String name, Object? json) =>
      _quietly(_preferences.setString(_key(name), jsonEncode(json)));

  @override
  void remove(String name) => _quietly(_preferences.remove(_key(name)));

  /// A browser that refuses to keep (a private window, storage full) only
  /// means a page load starts over.
  static void _quietly(Future<bool> write) =>
      unawaited(write.then<void>((_) {}, onError: (Object _) {}));
}
