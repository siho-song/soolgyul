import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/contract/api.g.dart';

/// Apple Ads: once a member is in, the iPhone hands the server the token
/// Apple's AdServices made for this install, and the server asks Apple
/// whether an Apple Ads ad brought it. Nothing about the member goes to
/// Apple, and no tracking permission is involved. The phone sends again at
/// each landing until the server says the answer is kept for this account
/// (it keeps nothing while it is turned off there).
class AppleAdsAttribution {
  AppleAdsAttribution(this._api, {required this.account});

  static const _channel = MethodChannel('soolgyul/apple-ads');
  final SoolgyulApi _api;

  /// The signed-in member's id; null for a visitor.
  final String? Function() account;

  /// Only a counted iPhone build hands the token over.
  static AppleAdsAttribution? start(
    SoolgyulApi api, {
    required bool counted,
    required String? Function() account,
  }) => !kIsWeb && counted && defaultTargetPlatform == TargetPlatform.iOS
      ? AppleAdsAttribution(api, account: account)
      : null;

  /// Hands this install's token over for the signed-in account, unless the
  /// server already kept its answer. A failure (offline, no token on this
  /// phone, Apple not ready) waits for the next landing.
  Future<void> keepOnce() async {
    final accountId = account();
    if (accountId == null) return;
    final key = 'apple-ads.kept.$accountId';
    try {
      final preferences = await SharedPreferences.getInstance();
      if (preferences.getBool(key) ?? false) return;
      final token = await _channel.invokeMethod<String>('attributionToken');
      if (token == null || token.isEmpty) return;
      final answer = await _api.keepMyAppleAdsAttribution(token: token);
      if (answer.kept) await preferences.setBool(key, true);
    } catch (_) {
      // Tried again at the next landing.
    }
  }
}
