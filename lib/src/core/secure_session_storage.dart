import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// The session holds a long-lived refresh token, so on a phone it lives in the
// Keychain / Keystore-encrypted storage instead of plain preferences.
const _secureStorage = FlutterSecureStorage(
  // Readable after the first unlock so a background start still finds the
  // session, and bound to this device so it never travels in a backup.
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  ),
  // The package defaults (RSA-OAEP wrapped AES-GCM) are its recommended setup;
  // a store whose key was lost is reset instead of failing every read.
  aOptions: AndroidOptions(),
);

/// Keeps the Supabase session in the platform's secure storage.
class SecureSessionStorage extends LocalStorage {
  const SecureSessionStorage({required this.persistSessionKey});

  /// Same key shape as the package default, so each project has its own slot.
  factory SecureSessionStorage.forProject(String supabaseUrl) {
    final project = Uri.parse(supabaseUrl).host.split('.').first;
    return SecureSessionStorage(persistSessionKey: 'sb-$project-auth-token');
  }

  final String persistSessionKey;

  String get pendingCardKey => '$persistSessionKey-pending-card';

  /// Set on the first launch of this install. The app's preferences go with
  /// the app; an iPhone's Keychain does not.
  static const _installedKey = 'session.installed';

  /// On the first launch after the app was installed, a session left in
  /// the Keychain by a deleted copy of the app is thrown away: a reinstall
  /// opens on the login screen.
  @override
  Future<void> initialize() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_installedKey) ?? false) return;
    try {
      await removePersistedSession();
      await _secureStorage.delete(key: pendingCardKey);
    } on PlatformException {
      // Unreadable before the first unlock: tried again on the next launch.
      return;
    }
    await preferences.setBool(_installedKey, true);
  }

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  @override
  Future<String?> accessToken() async {
    try {
      return await _secureStorage.read(key: persistSessionKey);
    } on PlatformException {
      // Supabase reads this during startup without a guard. Storage that
      // cannot be read right now (a locked phone before its first unlock)
      // means signed out for this launch, not an app that fails to start.
      return null;
    }
  }

  @override
  Future<void> removePersistedSession() =>
      _secureStorage.delete(key: persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _secureStorage.write(key: persistSessionKey, value: persistSessionString);
}

/// The web card link grants access to the card. Keep it beside the session
/// while a social login or profile setup can take the app out of memory.
class PendingCardStorage {
  PendingCardStorage(SecureSessionStorage session)
    : _key = session.pendingCardKey;

  final String _key;
  Future<void> _writing = Future.value();

  Future<String?> read() async {
    await _writing;
    try {
      return await _secureStorage.read(key: _key);
    } on PlatformException {
      return null;
    }
  }

  // A late write must never put a card back after sign-out.
  Future<void> save(String? link) {
    return _writing = _writing.then((_) async {
      try {
        if (link == null) {
          await _secureStorage.delete(key: _key);
        } else {
          await _secureStorage.write(key: _key, value: link);
        }
      } on PlatformException {
        // The in-memory ticket can still complete this sign-in.
      }
    });
  }
}

/// Keeps the PKCE code verifier of a sign-in in progress beside the session.
class SecurePkceStorage extends GotrueAsyncStorage {
  const SecurePkceStorage();

  @override
  Future<String?> getItem({required String key}) =>
      _secureStorage.read(key: key);

  @override
  Future<void> setItem({required String key, required String value}) =>
      _secureStorage.write(key: key, value: value);

  @override
  Future<void> removeItem({required String key}) =>
      _secureStorage.delete(key: key);
}
