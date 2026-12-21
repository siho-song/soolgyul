import 'package:shared_preferences/shared_preferences.dart';

/// Remembers, on this phone and per account, that the member was told once,
/// over their first verdict, that more records sharpen it.
abstract interface class FirstVerdictNoteMemory {
  /// Whether the note was shown; `null` when nobody is signed in.
  Future<bool?> shown();

  /// The note was shown now.
  Future<void> rememberShown();
}

class DeviceFirstVerdictNoteMemory implements FirstVerdictNoteMemory {
  DeviceFirstVerdictNoteMemory({required this.accountId});

  /// The signed-in account, or `null`.
  final String? Function() accountId;

  String? get _key => switch (accountId()) {
    final id? => 'first-verdict-note.$id.shown',
    null => null,
  };

  @override
  Future<bool?> shown() async {
    final key = _key;
    if (key == null) return null;
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(key) ?? false;
  }

  @override
  Future<void> rememberShown() async {
    final key = _key;
    if (key == null) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key, true);
  }
}
