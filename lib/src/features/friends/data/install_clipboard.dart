import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The clipboard's text on the first run of a fresh iPhone install, where the
/// intro site's page left the link the member came from (an App Store install
/// carries nothing else into the app).
///
/// It is asked on that one run only, and never again: the answer is marked
/// before the clipboard is looked at. The iPhone side (see AppDelegate) asks
/// the clipboard only what kind of content it holds, which shows no
/// "paste from another app" question, and reads the text only when it holds
/// a web address; an install with none is never asked. An update of an
/// installed app is not a fresh install there.
class InstallClipboard {
  const InstallClipboard();

  static const _channel = MethodChannel('soolgyul/install-link');
  static const _doneKey = 'install_clipboard_checked';

  /// Whether this phone can have such a link: an iPhone, not the web.
  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// The text once, `null` on every later run and when there is none.
  Future<String?> readOnce() async {
    try {
      final memory = await SharedPreferences.getInstance();
      if (memory.getBool(_doneKey) ?? false) return null;
      await memory.setBool(_doneKey, true);
      return await _channel.invokeMethod<String>('clipboardText');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
