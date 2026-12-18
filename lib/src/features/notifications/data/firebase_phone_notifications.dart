import 'package:app_settings/app_settings.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../../../core/contract/api.g.dart';
import '../../friends/data/notice_tap.dart';

import 'phone_notification_access.dart';

/// [PhoneNotifications] through Firebase Cloud Messaging.
class FirebasePhoneNotifications implements PhoneNotifications {
  FirebaseMessaging? _started;

  Future<FirebaseMessaging> _messaging() async {
    final started = _started;
    if (started != null) return started;
    await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    // An iPhone shows nothing while the app is open unless told to.
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
    return _started = messaging;
  }

  /// An Android phone that refused once still shows its question again;
  /// only after the second refusal are the settings the one way left.
  PhonePermission _read(NotificationSettings settings) =>
      switch (settings.authorizationStatus) {
        AuthorizationStatus.authorized ||
        AuthorizationStatus.provisional => PhonePermission.allowed,
        AuthorizationStatus.notDetermined => PhonePermission.notAsked,
        AuthorizationStatus.denied =>
          defaultTargetPlatform == TargetPlatform.android
              ? PhonePermission.notAsked
              : PhonePermission.refused,
        AuthorizationStatus.deniedPermanently => PhonePermission.refused,
      };

  @override
  Future<PhonePermission> permission() async =>
      _read(await (await _messaging()).getNotificationSettings());

  @override
  Future<PhonePermission> ask() async =>
      _read(await (await _messaging()).requestPermission());

  @override
  Future<String> address() async {
    final messaging = await _messaging();
    // An iPhone has no address at Firebase before Apple gave it one.
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        await messaging.getAPNSToken() == null) {
      throw const PhoneAddressNotReady();
    }
    final token = await messaging.getToken();
    if (token == null) throw const PhoneAddressNotReady();
    return token;
  }

  @override
  Stream<String> get addressChanges async* {
    yield* (await _messaging()).onTokenRefresh;
  }

  @override
  Future<void> openSettings() =>
      AppSettings.openAppSettings(type: AppSettingsType.notification);

  @override
  Future<void> dropAddress() async => (await _messaging()).deleteToken();
}

/// [PushDeviceRegistry] through the contract's registerMyPushDevice and
/// forgetMyPushDevice.
class ContractPushDeviceRegistry implements PushDeviceRegistry {
  ContractPushDeviceRegistry(this._api);

  final SoolgyulApi _api;

  PushPlatform get _platform => defaultTargetPlatform == TargetPlatform.iOS
      ? PushPlatform.ios
      : PushPlatform.android;

  @override
  Future<void> register(String address) =>
      _api.registerMyPushDevice(token: address, platform: _platform);

  @override
  Future<void> forget(String address) =>
      _api.forgetMyPushDevice(token: address);
}

/// What the notifications the member taps carry to open (their `open` data):
/// the one that started the app and every one tapped while it runs. Ends
/// without a word where Firebase is not there.
Stream<NoticeTap> firebaseNoticeTaps() async* {
  try {
    await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    final first = await messaging.getInitialMessage();
    if (first != null) {
      if (NoticeTap.fromData(first.data) case final tap?) yield tap;
    }
    yield* FirebaseMessaging.onMessageOpenedApp
        .map((message) => NoticeTap.fromData(message.data))
        .where((tap) => tap != null)
        .cast<NoticeTap>();
  } catch (_) {}
}
