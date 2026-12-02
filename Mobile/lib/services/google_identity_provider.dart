import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'supabase_auth_service.dart';

class GoogleIdCredentials {
  const GoogleIdCredentials({
    required this.idToken,
    required this.accessToken,
    required this.nonce,
  });

  final String idToken;
  final String accessToken;
  final String nonce;
}

abstract interface class GoogleIdentityProvider {
  /// Devuelve credenciales de Google o `null` si el usuario canceló.
  Future<GoogleIdCredentials?> requestCredentials();

  /// Cierra la sesión local de Google cuando corresponde, sin bloquear logout.
  Future<void> signOut();
}

class UnavailableGoogleIdentityProvider implements GoogleIdentityProvider {
  const UnavailableGoogleIdentityProvider();

  @override
  Future<GoogleIdCredentials?> requestCredentials() async {
    throw const AuthServiceException(AuthFailure.googleConfiguration);
  }

  @override
  Future<void> signOut() async {}
}

class NativeGoogleIdentityProvider implements GoogleIdentityProvider {
  NativeGoogleIdentityProvider({
    required this._serverClientId,
    this._googleSignIn,
    this._random,
  });

  static const _scopes = <String>['email', 'profile'];

  final String _serverClientId;
  final GoogleSignIn? _googleSignIn;
  final Random? _random;

  Future<void>? _initFuture;
  bool _initialized = false;
  String? _rawNonce;

  GoogleSignIn get _client => _googleSignIn ?? GoogleSignIn.instance;

  Future<void> _ensureInitialized() {
    if (_initialized) return Future<void>.value();
    final existing = _initFuture;
    if (existing != null) return existing;

    final rawNonce = _rawNonce ??= generateRawNonce(_random);
    final hashedNonce = sha256Hex(rawNonce);
    final future = () async {
      try {
        await _client.initialize(
          serverClientId: _serverClientId,
          nonce: hashedNonce,
        );
        _initialized = true;
      } catch (error) {
        _initFuture = null;
        rethrow;
      }
    }();
    _initFuture = future;
    return future;
  }

  @override
  Future<GoogleIdCredentials?> requestCredentials() async {
    try {
      await _ensureInitialized();
      if (!_client.supportsAuthenticate()) {
        throw const AuthServiceException(AuthFailure.unavailable);
      }
      final account = await _client.authenticate(scopeHint: _scopes);
      final idToken = account.authentication.idToken;
      final authorization =
          await account.authorizationClient.authorizationForScopes(_scopes) ??
          await account.authorizationClient.authorizeScopes(_scopes);
      final accessToken = authorization.accessToken;
      final rawNonce = _rawNonce;
      if (idToken == null ||
          idToken.trim().isEmpty ||
          accessToken.trim().isEmpty ||
          rawNonce == null ||
          rawNonce.isEmpty) {
        throw const AuthServiceException(AuthFailure.googleAuth);
      }
      return GoogleIdCredentials(
        idToken: idToken,
        accessToken: accessToken,
        nonce: rawNonce,
      );
    } on AuthServiceException {
      rethrow;
    } on GoogleSignInException catch (error) {
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
        case GoogleSignInExceptionCode.interrupted:
          return null;
        case GoogleSignInExceptionCode.clientConfigurationError:
        case GoogleSignInExceptionCode.providerConfigurationError:
          throw const AuthServiceException(AuthFailure.googleConfiguration);
        case GoogleSignInExceptionCode.uiUnavailable:
          throw const AuthServiceException(AuthFailure.unavailable);
        case GoogleSignInExceptionCode.unknownError:
        case GoogleSignInExceptionCode.userMismatch:
          throw const AuthServiceException(AuthFailure.googleAuth);
      }
    } on TimeoutException {
      throw const AuthServiceException(AuthFailure.network);
    } catch (_) {
      throw const AuthServiceException(AuthFailure.googleAuth);
    }
  }

  @override
  Future<void> signOut() async {
    if (!_initialized) return;
    try {
      await _client.signOut();
    } catch (_) {
      // El cierre de sesión de Google es best-effort para no impedir logout.
    }
  }
}

/// Genera un nonce aleatorio seguro de 32 bytes codificado en Base64URL sin relleno.
String generateRawNonce([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = Uint8List(32);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = source.nextInt(256);
  }
  return base64UrlEncode(bytes).replaceAll('=', '');
}

/// Calcula el resumen SHA-256 en hexadecimal minúscula para el texto UTF-8.
String sha256Hex(String input) => sha256.convert(utf8.encode(input)).toString();
