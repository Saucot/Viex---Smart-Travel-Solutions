import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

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

const _primes64 = <int>[
  2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53,
  59, 61, 67, 71, 73, 79, 83, 89, 97, 101, 103, 107, 109, 113, 127, 131,
  137, 139, 149, 151, 157, 163, 167, 173, 179, 181, 191, 193, 197, 199, 211, 223,
  227, 229, 233, 239, 241, 251, 257, 263, 269, 271, 277, 281, 283, 293, 307, 311,
];

int _fracBits32(double value) {
  final frac = value - value.floorToDouble();
  return (frac * 4294967296.0).floor() & 0xffffffff;
}

final List<int> _sha256InitialH = List<int>.unmodifiable(
  _primes64.take(8).map((p) => _fracBits32(sqrt(p))),
);

final List<int> _sha256RoundK = List<int>.unmodifiable(
  _primes64.map((p) => _fracBits32(pow(p, 1.0 / 3.0).toDouble())),
);

int _rotr32(int value, int shift) =>
    ((value >>> shift) | (value << (32 - shift))) & 0xffffffff;

/// Calcula el resumen SHA-256 en hexadecimal minúscula para el texto UTF-8.
String sha256Hex(String input) {
  final raw = utf8.encode(input);
  final bitLength = raw.length * 8;
  final paddedLength = ((raw.length + 9 + 63) ~/ 64) * 64;
  final padded = Uint8List(paddedLength);
  padded.setRange(0, raw.length, raw);
  padded[raw.length] = 0x80;

  final lenBytes = ByteData(8)..setUint64(0, bitLength, Endian.big);
  padded.setRange(
    paddedLength - 8,
    paddedLength,
    lenBytes.buffer.asUint8List(),
  );

  final h = List<int>.from(_sha256InitialH);
  final w = List<int>.filled(64, 0);
  final data = ByteData.sublistView(padded);

  for (var offset = 0; offset < paddedLength; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = data.getUint32(offset + i * 4, Endian.big);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rotr32(w[i - 15], 7) ^ _rotr32(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = _rotr32(w[i - 2], 17) ^ _rotr32(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    var a = h[0];
    var b = h[1];
    var c = h[2];
    var d = h[3];
    var e = h[4];
    var f = h[5];
    var g = h[6];
    var hh = h[7];

    for (var i = 0; i < 64; i++) {
      final s1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (hh + s1 + ch + _sha256RoundK[i] + w[i]) & 0xffffffff;
      final s0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;

      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }

  final buffer = StringBuffer();
  for (final word in h) {
    buffer.write(word.toRadixString(16).padLeft(8, '0'));
  }
  return buffer.toString();
}
