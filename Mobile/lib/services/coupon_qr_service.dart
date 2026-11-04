import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/coupon_validation.dart';
import 'supabase_auth_config.dart';
import 'supabase_auth_service.dart';

enum CouponQrFailure {
  session,
  http,
  timeout,
  network,
  invalidResponse,
  unavailable,
  unexpected,
}

/// No conserva cuerpos HTTP, códigos QR, JWT ni excepciones del proveedor.
class CouponQrException implements Exception {
  const CouponQrException(this.kind, {this.statusCode});
  final CouponQrFailure kind;
  final int? statusCode;

  String get message => switch (kind) {
    CouponQrFailure.session => 'Inicia sesión para validar el cupón.',
    CouponQrFailure.http => switch (statusCode) {
      401 => 'La sesión fue rechazada. Inicia sesión de nuevo.',
      403 => 'Tu cuenta no está autorizada para validar este cupón.',
      500 => 'El servidor no pudo validar el cupón. Inténtalo más tarde.',
      _ => 'El servidor rechazó la solicitud de validación.',
    },
    CouponQrFailure.timeout => 'La validación excedió el tiempo de espera.',
    CouponQrFailure.network => 'No se pudo conectar. Revisa tu conexión.',
    CouponQrFailure.invalidResponse =>
      'No se pudo interpretar la respuesta de validación.',
    CouponQrFailure.unavailable => 'El servicio de validación está cerrado.',
    CouponQrFailure.unexpected => 'No se pudo completar la validación.',
  };

  @override
  String toString() => 'CouponQrException(${kind.name}, $statusCode): $message';
}

/// Consulta de turista. Reutiliza Auth y no consume el cupón.
class CouponQrService {
  CouponQrService({
    required SupabaseAuthConfig config,
    required AuthService authService,
    http.Client? client,
    Duration timeout = const Duration(seconds: 20),
  }) : _config = config,
       _auth = authService,
       _client = client ?? http.Client(),
       _ownsClient = client == null,
       _timeout = timeout {
    if (!config.isValid || timeout <= Duration.zero) {
      if (_ownsClient) _client.close();
      throw ArgumentError(
        'Se requiere configuración pública y timeout válidos.',
      );
    }
    endpoint = Uri.parse(config.url).resolve('/functions/v1/validar-cupon-qr');
  }

  final SupabaseAuthConfig _config;
  final AuthService _auth;
  final http.Client _client;
  final bool _ownsClient;
  final Duration _timeout;
  late final Uri endpoint;
  bool _closed = false;

  Future<CouponValidation> validate({required String code}) async {
    if (_closed) throw const CouponQrException(CouponQrFailure.unavailable);
    final normalizedCode = code.trim();
    if (normalizedCode.isEmpty) {
      throw ArgumentError('Se requiere un código de cupón no vacío.');
    }
    final userId = _auth.currentUser?.id;
    if (userId == null) {
      throw const CouponQrException(CouponQrFailure.session);
    }

    var invalidated = false;
    StreamSubscription<dynamic>? subscription;
    void checkSession() {
      if (_closed) throw const CouponQrException(CouponQrFailure.unavailable);
      if (invalidated || _auth.currentUser?.id != userId) {
        throw const CouponQrException(CouponQrFailure.session);
      }
    }

    late final CouponValidation result;
    try {
      subscription = _auth.userChanges.listen((user) {
        // Un logout seguido de login del mismo usuario también invalida la consulta.
        if (user?.id != userId) invalidated = true;
      }, onError: (Object _, StackTrace _) => invalidated = true);
      final token = await _auth.validAccessToken().timeout(_timeout);
      checkSession();
      if (token == null || token.isEmpty || RegExp(r'\s').hasMatch(token)) {
        throw const CouponQrException(CouponQrFailure.session);
      }
      final response = await _client
          .post(
            endpoint,
            headers: {
              'apikey': _config.publicKey,
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'codigo_qr': normalizedCode}),
          )
          .timeout(_timeout);
      checkSession();
      if (response.statusCode != 200) {
        // El contrato de errores no está fijado: se utiliza solo el código HTTP.
        throw CouponQrException(
          CouponQrFailure.http,
          statusCode: response.statusCode,
        );
      }
      result = CouponValidation.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)),
      );
    } on CouponQrException {
      rethrow;
    } on AuthServiceException catch (error) {
      checkSession();
      throw CouponQrException(
        error.kind == AuthFailure.network
            ? CouponQrFailure.network
            : CouponQrFailure.session,
      );
    } on TimeoutException {
      checkSession();
      throw const CouponQrException(CouponQrFailure.timeout);
    } on http.ClientException {
      checkSession();
      throw const CouponQrException(CouponQrFailure.network);
    } on FormatException {
      throw const CouponQrException(CouponQrFailure.invalidResponse);
    } catch (_) {
      checkSession();
      throw const CouponQrException(CouponQrFailure.unexpected);
    } finally {
      await subscription?.cancel();
    }
    // La limpieza también puede ejecutar callbacks que invaliden la sesión.
    checkSession();
    return result;
  }

  /// El cliente inyectado y Auth siguen perteneciendo al llamador.
  void close() {
    if (_closed) return;
    _closed = true;
    if (_ownsClient) _client.close();
  }
}
