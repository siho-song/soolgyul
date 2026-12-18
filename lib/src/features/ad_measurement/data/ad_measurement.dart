import 'dart:async';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:facebook_app_events/facebook_app_events.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How this phone answered whether ads may be measured with it.
enum AdConsent { unasked, agreed, refused }

/// Meta's ad measurement: the app opening and a saved record go to Meta,
/// with the phone's advertising ID, only from a phone whose member agreed.
/// An iPhone answers in the system's tracking question, Android in the
/// app's own sheet. Nothing reaches Meta before the answer, or after a no.
abstract interface class AdMeasurement {
  /// Whether the member answers in the app's own sheet (Android) rather
  /// than in the system's question (iPhone).
  bool get asksInApp;

  Future<AdConsent> consent();

  /// A sign-up finished on this phone. Only such a phone is asked on home:
  /// a member who joined before was not brought by an ad, and may still
  /// answer in 약관 및 정책.
  Future<void> signedUp();

  /// Whether home asks this phone: a sign-up finished on it.
  Future<bool> asksOnHome();

  /// iPhone: puts the system's question, once a phone.
  Future<AdConsent> askSystem();

  /// Android: keeps the answer to the app's sheet.
  Future<void> answer({required bool agreed});

  /// At launch: Meta starts when this phone has agreed.
  Future<void> resume();

  /// A record was saved: the conversion ads are judged by.
  void recordSaved();
}

/// The event Meta's ads are optimised for, named as Google Analytics
/// counts it.
const recordSavedEvent = 'record_saved';

class MetaAdMeasurement implements AdMeasurement {
  MetaAdMeasurement._();

  /// `null` when this build measures no ads: the web, a build that is not
  /// the released product, or one without a Meta app id.
  static AdMeasurement? start({required bool counted, required String appId}) {
    final phone =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    if (kIsWeb || !phone || !counted || appId.isEmpty) return null;
    return MetaAdMeasurement._();
  }

  static const _answerKey = 'ad-measurement.answer';
  static const _signedUpKey = 'ad-measurement.signed-up';
  final _meta = FacebookAppEvents();
  Future<bool>? _started;

  @override
  bool get asksInApp => defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<AdConsent> consent() async {
    if (!asksInApp) {
      return switch (await AppTrackingTransparency
          .trackingAuthorizationStatus) {
        TrackingStatus.notDetermined => AdConsent.unasked,
        TrackingStatus.authorized => AdConsent.agreed,
        _ => AdConsent.refused,
      };
    }
    final preferences = await SharedPreferences.getInstance();
    return switch (preferences.getBool(_answerKey)) {
      true => AdConsent.agreed,
      false => AdConsent.refused,
      null => AdConsent.unasked,
    };
  }

  @override
  Future<void> signedUp() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_signedUpKey, true);
  }

  @override
  Future<bool> asksOnHome() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_signedUpKey) ?? false;
  }

  @override
  Future<AdConsent> askSystem() async {
    await AppTrackingTransparency.requestTrackingAuthorization();
    await resume();
    return consent();
  }

  @override
  Future<void> answer({required bool agreed}) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_answerKey, agreed);
    // A no after a yes stops what this launch would still send; the SDK
    // itself has no off switch, and the next launch never starts it.
    if (!agreed) _started = null;
    await resume();
  }

  @override
  Future<void> resume() async {
    if (_started != null || await consent() != AdConsent.agreed) return;
    _started ??= _start();
    await _started;
  }

  Future<bool> _start() async {
    try {
      await _meta.initializeSdk();
      await _meta.activateApp();
      return true;
    } catch (_) {
      // Measurement nobody waits for: a phone that cannot reach Meta
      // is simply not counted.
      return false;
    }
  }

  @override
  void recordSaved() {
    final started = _started;
    if (started == null) return;
    unawaited(() async {
      try {
        if (await started) await _meta.logEvent(name: recordSavedEvent);
      } catch (_) {
        // A count nobody waits for.
      }
    }());
  }
}
