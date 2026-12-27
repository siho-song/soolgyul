import 'dart:async';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:facebook_app_events/facebook_app_events.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How an iPhone answered the system's tracking question.
enum AdConsent { unasked, agreed, refused }

/// Meta's ad measurement: the app opening and a saved record go to Meta
/// from every phone, from launch, so an install is counted whether or not
/// its member signs up. An iPhone sends the phone's advertising ID only
/// once the system's tracking question was allowed; before that, or after
/// a no, the same events go marked as not tracked. Android sends the
/// phone's advertising ID, which the member can delete in the phone's
/// settings.
abstract interface class AdMeasurement {
  /// Whether this phone puts the system's tracking question (an iPhone).
  bool get asksSystem;

  /// The iPhone's answer to the tracking question.
  Future<AdConsent> consent();

  /// A sign-up finished on this phone. Only such a phone is asked on home:
  /// a member who joined before was not brought by an ad, and is not asked.
  Future<void> signedUp();

  /// Whether home asks this phone: a sign-up finished on it.
  Future<bool> asksOnHome();

  /// iPhone: puts the system's question, once a phone, and tells Meta the
  /// answer.
  Future<AdConsent> askSystem();

  /// At launch: Meta starts, once a launch.
  Future<void> launch();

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

  static const _signedUpKey = 'ad-measurement.signed-up';
  final _meta = FacebookAppEvents();
  Future<bool>? _started;

  @override
  bool get asksSystem => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<AdConsent> consent() async {
    if (!asksSystem) return AdConsent.unasked;
    return switch (await AppTrackingTransparency.trackingAuthorizationStatus) {
      TrackingStatus.notDetermined => AdConsent.unasked,
      TrackingStatus.authorized => AdConsent.agreed,
      _ => AdConsent.refused,
    };
  }

  @override
  Future<void> signedUp() async {
    _log(FacebookAppEvents.eventNameCompletedRegistration);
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
    final answer = await consent();
    try {
      await _tellTracking(answer);
    } catch (_) {
      // Measurement nobody waits for.
    }
    return answer;
  }

  @override
  Future<void> launch() => _started ??= _start();

  Future<bool> _start() async {
    try {
      if (asksSystem) await _tellTracking(await consent());
      await _meta.initializeSdk();
      await _meta.activateApp();
      return true;
    } catch (_) {
      // Measurement nobody waits for: a phone that cannot reach Meta
      // is simply not counted.
      return false;
    }
  }

  /// iPhone: the advertising ID goes with the events only when tracking
  /// was allowed. Meta's SDK reads the tracking answer itself and marks
  /// the events from a phone that did not allow it.
  Future<void> _tellTracking(AdConsent answer) =>
      _meta.setAdvertiserIdCollectionEnabled(answer == AdConsent.agreed);

  @override
  void recordSaved() => _log(recordSavedEvent);

  void _log(String event) {
    final started = _started ??= _start();
    unawaited(() async {
      try {
        if (await started) await _meta.logEvent(name: event);
      } catch (_) {
        // A count nobody waits for.
      }
    }());
  }
}
