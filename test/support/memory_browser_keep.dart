import 'dart:convert';

import 'package:soolgyul/src/core/browser_keep.dart';

/// A browser's local storage in memory: values go through JSON text, as
/// they do there.
class MemoryBrowserKeep implements BrowserKeep {
  final Map<String, String> values = <String, String>{};

  @override
  Object? read(String name) => switch (values[name]) {
    final text? => jsonDecode(text),
    null => null,
  };

  @override
  void write(String name, Object? json) => values[name] = jsonEncode(json);

  @override
  void remove(String name) => values.remove(name);
}
