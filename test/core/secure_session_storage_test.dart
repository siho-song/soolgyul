import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soolgyul/src/core/secure_session_storage.dart';

void main() {
  const key = 'sb-project-auth-token';
  const storage = SecureSessionStorage(persistSessionKey: key);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{
      'session.installed': true,
    });
  });

  test('nothing is kept before a sign-in', () async {
    await storage.initialize();

    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
  });

  test('a persisted session is read back from secure storage', () async {
    await storage.persistSession('{"refresh_token":"r1"}');

    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), '{"refresh_token":"r1"}');
    expect(
      await const FlutterSecureStorage().read(key: key),
      '{"refresh_token":"r1"}',
    );
  });

  test('a session kept by an earlier launch is found', () async {
    FlutterSecureStorage.setMockInitialValues({key: 'earlier'});

    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), 'earlier');
  });

  test('a session an earlier launch of this install kept stays', () async {
    FlutterSecureStorage.setMockInitialValues({key: 'earlier'});
    await storage.initialize();

    expect(await storage.accessToken(), 'earlier');
  });

  // An iPhone keeps its Keychain when the app is deleted; the app's own
  // preferences go with it.
  test('a session left by a deleted copy of the app is thrown away on the '
      'first launch after installing, and only then', () async {
    FlutterSecureStorage.setMockInitialValues({key: 'before-reinstall'});
    SharedPreferences.setMockInitialValues(<String, Object>{});

    await storage.initialize();
    expect(await storage.hasAccessToken(), isFalse);

    await storage.persistSession('signed-in-again');
    await storage.initialize();
    expect(await storage.accessToken(), 'signed-in-again');
  });

  test(
    'a pending card survives a login restart and is cleared in order and on reinstall',
    () async {
      final pending = PendingCardStorage(storage);
      await pending.save('card-link');
      expect(await PendingCardStorage(storage).read(), 'card-link');
      await Future.wait([pending.save('new-card'), pending.save(null)]);
      expect(await pending.read(), isNull);
      await pending.save('old-card');
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await storage.initialize();
      expect(await pending.read(), isNull);
    },
  );

  test('a removed session is gone', () async {
    await storage.persistSession('session');
    await storage.removePersistedSession();

    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
  });

  test('each project keeps its session under its own key', () {
    final storage = SecureSessionStorage.forProject(
      'https://abcdefgh.supabase.co',
    );

    expect(storage.persistSessionKey, 'sb-abcdefgh-auth-token');
  });

  test('the PKCE verifier is kept, read back and removed', () async {
    const pkce = SecurePkceStorage();

    await pkce.setItem(key: 'verifier', value: 'v1');
    expect(await pkce.getItem(key: 'verifier'), 'v1');

    await pkce.removeItem(key: 'verifier');
    expect(await pkce.getItem(key: 'verifier'), isNull);
  });
}
