import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/app_config.dart';
import 'social_auth_contract.dart';
import '../../../core/answered_after_return.dart';
import '../../../core/errors/error_report.dart';

abstract interface class SocialAuthPlatformAdapter {
  bool get isWeb;

  TargetPlatform get targetPlatform;

  Future<SocialAuthResult> signInWithOAuth(SocialAuthProvider provider);

  Future<SocialAuthResult> signInWithKakao();

  Future<SocialAuthResult> signInWithGoogle();

  Future<SocialAuthResult> signInWithApple();

  Future<void> signOut();

  bool isCancellation(Object error);
}

class PluginSocialAuthPlatformAdapter implements SocialAuthPlatformAdapter {
  PluginSocialAuthPlatformAdapter(this._client);

  final SupabaseClient _client;

  final RetryableInitializer _googleInitializer = RetryableInitializer();
  String? _googleRawNonce;

  /// How long the login buttons wait for KakaoTalk's answer once the member
  /// is back. An approval is one short request away from its answer; the
  /// rare slower one still signs in, see [signInWithKakao].
  static const _kakaoTalkWait = Duration(seconds: 3);

  /// Counts the logins started. A KakaoTalk answer that arrives late counts
  /// only while no other login was started after its own.
  int _loginsStarted = 0;

  @override
  bool get isWeb => kIsWeb;

  @override
  TargetPlatform get targetPlatform => defaultTargetPlatform;

  @override
  Future<SocialAuthResult> signInWithOAuth(SocialAuthProvider provider) async {
    _loginsStarted++;
    final didLaunch = await _client.auth.signInWithOAuth(
      _toSupabaseProvider(provider),
      redirectTo: _oauthRedirectUrl,
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
    );

    if (!didLaunch) {
      throw SocialAuthException(
        provider,
        cause: 'the provider page did not open',
      );
    }
    return SocialAuthResult.redirectStarted;
  }

  @override
  Future<SocialAuthResult> signInWithGoogle() async {
    _loginsStarted++;
    await _ensureGoogleInitialized();

    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    final rawNonce = _googleRawNonce;
    if (idToken == null || rawNonce == null) {
      throw SocialAuthException(
        SocialAuthProvider.google,
        cause: idToken == null ? 'no ID token returned' : 'no nonce prepared',
      );
    }

    await _client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      nonce: rawNonce,
    );
    return SocialAuthResult.authenticated;
  }

  Future<void> _ensureGoogleInitialized() {
    return _googleInitializer.run(_initializeGoogle);
  }

  Future<void> _initializeGoogle() async {
    final rawNonce = _client.auth.generateRawNonce();
    _googleRawNonce = rawNonce;

    await GoogleSignIn.instance.initialize(
      clientId: defaultTargetPlatform == TargetPlatform.iOS
          ? AppConfig.googleIosClientId
          : null,
      serverClientId: AppConfig.googleWebClientId,
      nonce: _sha256(rawNonce),
    );
  }

  @override
  Future<SocialAuthResult> signInWithKakao() async {
    final login = ++_loginsStarted;
    final rawNonce = _client.auth.generateRawNonce();
    final hashedNonce = _sha256(rawNonce);

    OAuthToken token;
    if (await isKakaoTalkInstalled()) {
      try {
        // KakaoTalk answers only when the member approves there; one who
        // comes back without approving would leave the buttons waiting.
        // They are let go after a short wait, as for a login that was
        // closed. An approval that answers later than that still signs in,
        // and the app opens as it does for any new session, unless the
        // member has started another login by then.
        token = await answeredOrGivenUpAfterReturn(
          UserApi.instance.loginWithKakaoTalk(nonce: hashedNonce),
          giveUp: () => const SocialAuthCancelledException(),
          wait: _kakaoTalkWait,
          onLate: (token) {
            if (login != _loginsStarted) return;
            _signInWithKakaoToken(token, rawNonce).then<void>(
              (_) {},
              onError: (Object error, StackTrace stack) =>
                  reportError(error, stack, where: 'login'),
            );
          },
        );
      } on SocialAuthCancelledException {
        rethrow;
      } catch (error) {
        if (isCancellation(error)) {
          throw const SocialAuthCancelledException();
        }
        token = await UserApi.instance.loginWithKakaoAccount(
          nonce: hashedNonce,
        );
      }
    } else {
      token = await UserApi.instance.loginWithKakaoAccount(nonce: hashedNonce);
    }
    await _signInWithKakaoToken(token, rawNonce);
    return SocialAuthResult.authenticated;
  }

  Future<void> _signInWithKakaoToken(OAuthToken token, String rawNonce) async {
    final idToken = token.idToken;
    if (idToken == null) {
      throw const SocialAuthException(
        SocialAuthProvider.kakao,
        cause: 'no ID token returned',
      );
    }

    await _client.auth.signInWithIdToken(
      provider: OAuthProvider.kakao,
      idToken: idToken,
      accessToken: token.accessToken,
      nonce: rawNonce,
    );
  }

  @override
  Future<SocialAuthResult> signInWithApple() async {
    _loginsStarted++;
    final rawNonce = _client.auth.generateRawNonce();
    final credential = await SignInWithApple.getAppleIDCredential(
      scopes: const <AppleIDAuthorizationScopes>[
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: _sha256(rawNonce),
    );

    final idToken = credential.identityToken;
    if (idToken == null) {
      throw const SocialAuthException(
        SocialAuthProvider.apple,
        cause: 'no identity token returned',
      );
    }

    await _client.auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
      nonce: rawNonce,
    );
    await saveAppleNameIfProvided(credential);
    return SocialAuthResult.authenticated;
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  /// Fresh provider proof is used only by the account-deletion endpoint.
  /// Never log or persist this map in app state or preferences.
  Future<Map<String, dynamic>> prepareDeletionProof() async {
    final providers =
        _client.auth.currentUser?.identities
            ?.map((identity) => identity.provider)
            .toSet() ??
        <String>{};
    if (providers.isEmpty) throw StateError('no signed-in user');
    final proofs = <String, dynamic>{};
    for (final provider in providers) {
      proofs[provider] = await _prepareProviderDeletionProof(provider);
    }
    return {'providers': proofs};
  }

  Future<Map<String, dynamic>> _prepareProviderDeletionProof(
    String provider,
  ) async {
    final session = _client.auth.currentSession;
    if (kIsWeb ||
        (provider == 'apple' && targetPlatform != TargetPlatform.iOS)) {
      if ((_client.auth.currentUser?.identities?.length ?? 0) != 1) {
        throw StateError(
          'several linked providers are unlinked in the mobile app only',
        );
      }
      if (provider == 'apple' && session?.providerRefreshToken != null) {
        return {
          'refresh_token': session!.providerRefreshToken,
          'apple_client': 'web',
        };
      }
      if (session?.providerToken != null) {
        return {'access_token': session!.providerToken};
      }
      throw StateError('unlinking needs a fresh social sign-in');
    }
    if (provider == 'google') {
      await _ensureGoogleInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      const scopes = ['openid', 'email'];
      final authorization =
          await account.authorizationClient.authorizationForScopes(scopes) ??
          await account.authorizationClient.authorizeScopes(scopes);
      return {'access_token': authorization.accessToken};
    }
    if (provider == 'kakao') {
      final token = await UserApi.instance.loginWithKakaoAccount();
      return {'access_token': token.accessToken};
    }
    if (provider == 'apple') {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [],
      );
      return {
        'authorization_code': credential.authorizationCode,
        'apple_client': 'native',
      };
    }
    throw StateError('unsupported sign-in provider');
  }

  /// The name Apple hands over on the first login is written to the
  /// account once the login is done. A failure to write it is no failed
  /// login: the member is in, and is not told otherwise.
  @visibleForTesting
  Future<void> saveAppleNameIfProvided(
    AuthorizationCredentialAppleID credential,
  ) async {
    try {
      await _writeAppleName(credential);
    } catch (error, stack) {
      reportError(error, stack, where: 'apple name');
    }
  }

  Future<void> _writeAppleName(
    AuthorizationCredentialAppleID credential,
  ) async {
    final givenName = credential.givenName?.trim();
    final familyName = credential.familyName?.trim();
    final fullName = <String?>[
      familyName,
      givenName,
    ].whereType<String>().where((part) => part.isNotEmpty).join(' ');

    if (fullName.isEmpty) {
      return;
    }

    await _client.auth.updateUser(
      UserAttributes(
        data: <String, dynamic>{
          'full_name': fullName,
          if (givenName != null && givenName.isNotEmpty)
            'given_name': givenName,
          if (familyName != null && familyName.isNotEmpty)
            'family_name': familyName,
        },
      ),
    );
  }

  @override
  bool isCancellation(Object error) {
    return (error is GoogleSignInException &&
            (error.code == GoogleSignInExceptionCode.canceled ||
                error.code == GoogleSignInExceptionCode.interrupted)) ||
        (error is SignInWithAppleAuthorizationException &&
            error.code == AuthorizationErrorCode.canceled) ||
        (error is KakaoClientException &&
            error.reason == ClientErrorCause.cancelled) ||
        (error is KakaoAuthException &&
            error.error == AuthErrorCause.accessDenied) ||
        (error is PlatformException &&
            (error.code.toUpperCase() == 'CANCELED' ||
                error.code.toUpperCase() == 'CANCELLED'));
  }

  OAuthProvider _toSupabaseProvider(SocialAuthProvider provider) {
    return switch (provider) {
      SocialAuthProvider.kakao => OAuthProvider.kakao,
      SocialAuthProvider.apple => OAuthProvider.apple,
      SocialAuthProvider.google => OAuthProvider.google,
    };
  }

  String get _oauthRedirectUrl {
    if (!kIsWeb) {
      return AppConfig.authRedirectUrl;
    }

    return Uri.parse(AppConfig.webUrl).resolve('/auth/callback').toString();
  }

  String _sha256(String input) {
    return sha256.convert(utf8.encode(input)).toString();
  }
}

@visibleForTesting
final class RetryableInitializer {
  Future<void>? _cachedAttempt;

  Future<void> run(Future<void> Function() initialize) {
    final cachedAttempt = _cachedAttempt;
    if (cachedAttempt != null) {
      return cachedAttempt;
    }

    late final Future<void> guardedAttempt;
    guardedAttempt = Future<void>.sync(initialize).onError((
      Object error,
      StackTrace stackTrace,
    ) {
      if (identical(_cachedAttempt, guardedAttempt)) {
        _cachedAttempt = null;
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
    _cachedAttempt = guardedAttempt;
    return guardedAttempt;
  }
}
