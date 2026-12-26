import 'dart:js_interop';

@JS('soolgyulDismissSplash')
external JSFunction? get _dismissSplash;

/// The browser shell can finish even if Flutter's DOM event is intercepted.
void dismissWebSplash() => _dismissSplash?.callAsFunction();
