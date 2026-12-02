import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../models/user_profile.dart';
import 'google_identity_provider.dart';
import 'supabase_session_storage.dart';

enum AuthFailure {
  configuration,
  googleConfiguration,
  credentials,
  emailUnconfirmed,
  invalidEmail,
  weakPassword,
  validation,
  rateLimited,
  unavailable,
  googleAuth,
  network,
  session,
  sessionExpired,
  sessionStorage,
  profile,
  other,
}

/// Solo contiene mensajes locales; nunca expone excepciones del SDK o cuerpos HTTP.
class AuthServiceException implements Exception {
  const AuthServiceException(this.kind);

  final AuthFailure kind;

  String get message => switch (kind) {
    AuthFailure.configuration =>
      'Falta configurar Supabase con una URL HTTPS y una clave pública cliente '
          '(SUPABASE_URL y SUPABASE_PUBLISHABLE_KEY o SUPABASE_ANON_KEY).',
    AuthFailure.googleConfiguration =>
      'Falta configurar el acceso con Google (GOOGLE_WEB_CLIENT_ID).',
    AuthFailure.credentials => 'Correo o contraseña incorrectos.',
    AuthFailure.emailUnconfirmed =>
      'Confirma tu correo electrónico antes de iniciar sesión.',
    AuthFailure.invalidEmail => 'Revisa el formato de tu correo electrónico.',
    AuthFailure.weakPassword => 'La contraseña no cumple los requisitos del servicio. Prueba con otra más segura.',
    AuthFailure.validation =>
      'Revisa los datos del formulario e inténtalo de nuevo.',
    AuthFailure.rateLimited => 'Hay demasiadas solicitudes. Espera un momento antes de intentarlo de nuevo.',
    AuthFailure.unavailable =>
      'El servicio de autenticación no está disponible. Inténtalo más tarde.',
    AuthFailure.googleAuth =>
      'No se pudo completar el acceso con Google. Inténtalo de nuevo o usa tu correo.',
    AuthFailure.network => 'No se pudo conectar con Supabase. Revisa tu conexión e inténtalo de nuevo.',
    AuthFailure.session => 'La sesión no es válida. Inicia sesión de nuevo.',
    AuthFailure.sessionExpired => 'Tu sesión expiró. Inicia sesión de nuevo.',
    AuthFailure.sessionStorage => 'No pudimos confirmar que la sesión se eliminó del dispositivo. Intenta cerrar sesión de nuevo.',
    AuthFailure.profile => 'No se pudo consultar tu perfil. Inténtalo de nuevo o contacta al equipo.',
    AuthFailure.other =>
      'No se pudo completar la autenticación. Inténtalo de nuevo.',
  };

  @override
  String toString() => 'AuthServiceException(${kind.name}): $message';
}

abstract interface class AuthService {
  AuthUser? get currentUser;
  Stream<AuthUser?> get userChanges;
  Future<AuthUser?> restoreSession();
  Future<AuthUser> signIn({required String email, required String password});

  /// Devuelve el usuario si se autenticó con Google, o null si canceló.
  Future<AuthUser?> signInWithGoogle();

  /// Devuelve el usuario solo si ya hay sesión. Un resultado nulo requiere
  /// confirmar el correo o iniciar sesión tras una respuesta ambigua del alta.
  Future<AuthUser?> signUp({
    required String email,
    required String password,
    required String name,
    required String lastNames,
  });
  Future<UserProfile?> getOwnProfile(String authUserId);
  Future<String?> validAccessToken({bool forceRefresh = false});
  Future<void> signOut();
}

class UnavailableAuthService implements AuthService {
  const UnavailableAuthService();

  @override
  AuthUser? get currentUser => null;
  @override
  Stream<AuthUser?> get userChanges => const Stream.empty();
  @override
  Future<AuthUser?> restoreSession() async => null;
  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    throw const AuthServiceException(AuthFailure.configuration);
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    throw const AuthServiceException(AuthFailure.configuration);
  }

  @override
  Future<AuthUser?> signUp({
    required String email,
    required String password,
    required String name,
    required String lastNames,
  }) async {
    throw const AuthServiceException(AuthFailure.configuration);
  }

  @override
  Future<UserProfile?> getOwnProfile(String authUserId) async => null;
  @override
  Future<String?> validAccessToken({bool forceRefresh = false}) async => null;
  @override
  Future<void> signOut() async {}
}

/// El cliente SDK pertenece al punto de entrada, no a este adaptador.
class SupabaseAuthService implements AuthService {
  SupabaseAuthService(
    this._client, [
    this._sessionStorage,
    GoogleIdentityProvider? googleProvider,
  ]) : _googleProvider =
           googleProvider ?? const UnavailableGoogleIdentityProvider();

  final SupabaseClient _client;
  final SupabaseSessionStorage? _sessionStorage;
  final GoogleIdentityProvider _googleProvider;
  int _sessionVersion = 0;
  Completer<void>? _pendingAuthentication;

  static AuthUser _user(User user) => AuthUser(id: user.id, email: user.email);

  @override
  AuthUser? get currentUser {
    final user = _client.auth.currentUser;
    return user == null ? null : _user(user);
  }

  @override
  Stream<AuthUser?> get userChanges => _client.auth.onAuthStateChange
      .where((event) => event.event != AuthChangeEvent.initialSession)
      .map(
        (event) => event.session == null ? null : _user(event.session!.user),
      );

  @override
  Future<AuthUser?> restoreSession() async {
    final stored = _client.auth.currentSession;
    if (stored == null) return null;
    final version = _sessionVersion;
    // initialize() ya leyó SharedPreferences y el SDK completa su recuperación
    // local en segundo plano. Dejamos terminar esas microtareas antes de renovar.
    // Si el SDK inició un refresh de una sesión expirada, GoTrue lo comparte.
    await Future<void>.delayed(Duration.zero);
    if (version != _sessionVersion) return null;
    final cached = _client.auth.currentSession;
    if (cached == null) {
      throw AuthServiceException(
        stored.isExpired ? AuthFailure.sessionExpired : AuthFailure.session,
      );
    }
    // Un JWT local aún vigente no demuestra que el servidor acepte su refresh token.
    try {
      return await _authenticate(() async {
        Session? renewed;
        final events = _client.auth.onAuthStateChange.listen(
          (event) {
            if (event.event == AuthChangeEvent.tokenRefreshed) {
              renewed = event.session;
            }
          },
          // refreshSession también devuelve el error a quien espera la operación.
          onError: (Object _) {},
        );
        try {
          final response = await _client.auth.refreshSession();
          // GoTrue puede devolver la sesión anterior sin emitir una renovación.
          if (renewed == null || !identical(renewed, response.session)) {
            throw const AuthServiceException(AuthFailure.session);
          }
          return response;
        } finally {
          await events.cancel();
        }
      });
    } on AuthServiceException catch (error) {
      if (error.kind == AuthFailure.session ||
          error.kind == AuthFailure.sessionExpired) {
        final current = _client.auth.currentSession;
        if (current == null || current.refreshToken == cached.refreshToken) {
          await signOut();
        }
      }
      rethrow;
    }
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    final user = await _authenticate(
      () => _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      ),
    );
    return user!;
  }

  @override
  Future<AuthUser?> signInWithGoogle() => _authenticateWithVersion(
    (version) async {
      final credentials = await _googleProvider.requestCredentials();
      if (credentials == null) return null;
      if (version != _sessionVersion) {
        throw const AuthServiceException(AuthFailure.session);
      }
      return _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: credentials.idToken,
        accessToken: credentials.accessToken,
        nonce: credentials.nonce,
      );
    },
    allowCancellation: true,
  );

  @override
  Future<AuthUser?> signUp({
    required String email,
    required String password,
    required String name,
    required String lastNames,
  }) => _authenticate(
    () => _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'nombre': name.trim(), 'apellidos': lastNames.trim()},
    ),
    signingUp: true,
  );

  Future<AuthUser?> _authenticate(
    Future<AuthResponse> Function() request, {
    bool signingUp = false,
  }) => _authenticateWithVersion(
    (_) => request(),
    signingUp: signingUp,
  );

  Future<AuthUser?> _authenticateWithVersion(
    Future<AuthResponse?> Function(int version) request, {
    bool signingUp = false,
    bool allowCancellation = false,
  }) async {
    if (_pendingAuthentication != null) {
      throw const AuthServiceException(AuthFailure.other);
    }
    final pending = Completer<void>();
    _pendingAuthentication = pending;
    final version = ++_sessionVersion;
    try {
      final response = await request(version);
      if (response == null && allowCancellation) {
        if (version != _sessionVersion) {
          throw const AuthServiceException(AuthFailure.session);
        }
        return null;
      }
      final user = response?.user;
      if (version != _sessionVersion || user == null) {
        throw const AuthServiceException(AuthFailure.session);
      }
      if (signingUp && response!.session == null) return null;
      if (response!.session?.user.id != user.id ||
          currentUser?.id != user.id ||
          await validAccessToken() == null) {
        throw const AuthServiceException(AuthFailure.session);
      }
      await _sessionStorage?.settled;
      if (version != _sessionVersion || currentUser?.id != user.id) {
        throw const AuthServiceException(AuthFailure.session);
      }
      return _user(user);
    } catch (error) {
      if (signingUp &&
          version == _sessionVersion &&
          error is AuthException &&
          (error.code == 'user_already_exists' ||
              error.code == 'email_exists')) {
        return null;
      }
      throw safeAuthException(error);
    } finally {
      _pendingAuthentication = null;
      pending.complete();
    }
  }

  @override
  Future<UserProfile?> getOwnProfile(String authUserId) async {
    final version = _sessionVersion;
    try {
      if (currentUser?.id != authUserId || await validAccessToken() == null) {
        throw const AuthServiceException(AuthFailure.session);
      }
      final json = await _client
          .from('usuarios')
          .select('id,auth_id,nombre,apellidos,email')
          .eq('auth_id', authUserId)
          .maybeSingle();
      if (version != _sessionVersion || currentUser?.id != authUserId) {
        throw const AuthServiceException(AuthFailure.session);
      }
      if (json == null) return null;
      final profile = UserProfile.fromJson(json);
      if (profile.authId != authUserId) {
        throw const AuthServiceException(AuthFailure.profile);
      }
      return profile;
    } catch (error) {
      throw safeAuthException(error, fallback: AuthFailure.profile);
    }
  }

  @override
  Future<String?> validAccessToken({bool forceRefresh = false}) async {
    final version = _sessionVersion;
    final userId = currentUser?.id;
    if (userId == null) return null;
    try {
      // getSession refresca una sesión vencida y comparte refresh simultáneos.
      final session = forceRefresh
          ? (await _client.auth.refreshSession()).session
          : await _client.auth.getSession();
      if (version != _sessionVersion || currentUser?.id != userId) return null;
      if (session == null ||
          session.user.id != userId ||
          session.expiresAt == null ||
          session.isExpired ||
          session.accessToken.isEmpty) {
        throw const AuthServiceException(AuthFailure.session);
      }
      return session.accessToken;
    } catch (error) {
      throw safeAuthException(error, fallback: AuthFailure.session);
    }
  }

  @override
  Future<void> signOut() async {
    ++_sessionVersion;
    try {
      // Esperar a Auth evita que una respuesta pendiente restaure una sesión
      // después del logout. El controlador invalida sus datos inmediatamente.
      await _pendingAuthentication?.future;
      try {
        // El SDK elimina primero la sesión en memoria, aun si falla la revocación.
        await _client.auth.signOut(scope: SignOutScope.local);
      } finally {
        try {
          await _googleProvider.signOut();
        } catch (_) {}
        if (_sessionStorage case final storage?) {
          try {
            await storage.removePersistedSession();
          } catch (_) {
            throw const AuthServiceException(AuthFailure.sessionStorage);
          }
        }
      }
    } catch (error) {
      throw safeAuthException(error);
    }
  }
}

AuthServiceException safeAuthException(
  Object error, {
  AuthFailure fallback = AuthFailure.other,
}) {
  if (error is AuthServiceException) return error;
  if (error is TimeoutException || error is http.ClientException) {
    return const AuthServiceException(AuthFailure.network);
  }
  if (error is AuthException) {
    if (error is AuthWeakPasswordException || error.code == 'weak_password') {
      return const AuthServiceException(AuthFailure.weakPassword);
    }
    final status = int.tryParse(error.statusCode ?? '');
    switch (error.code) {
      case 'session_expired':
        return const AuthServiceException(AuthFailure.sessionExpired);
      case 'bad_jwt':
      case 'session_missing':
        return const AuthServiceException(AuthFailure.session);
      case 'email_not_confirmed':
        return const AuthServiceException(AuthFailure.emailUnconfirmed);
      case 'email_address_invalid':
        return const AuthServiceException(AuthFailure.invalidEmail);
      case 'validation_failed':
      case 'email_address_not_authorized':
        return const AuthServiceException(AuthFailure.validation);
      case 'over_request_rate_limit':
      case 'over_email_send_rate_limit':
        return const AuthServiceException(AuthFailure.rateLimited);
      case 'unexpected_failure':
      case 'signup_disabled':
      case 'email_provider_disabled':
      case 'provider_disabled':
        return const AuthServiceException(AuthFailure.unavailable);
    }
    if (status == 429) {
      return const AuthServiceException(AuthFailure.rateLimited);
    }
    if (status != null && status >= 500 && status <= 599) {
      return const AuthServiceException(AuthFailure.unavailable);
    }
    if (error is AuthRetryableFetchException) {
      return const AuthServiceException(AuthFailure.network);
    }
    if (error.code == 'invalid_credentials' ||
        error.code == 'invalid_login_credentials') {
      return const AuthServiceException(AuthFailure.credentials);
    }
    if (error is AuthSessionMissingException ||
        error.statusCode == '401' ||
        error.statusCode == '403' ||
        error.code == 'refresh_token_not_found' ||
        error.code == 'refresh_token_already_used' ||
        error.code == 'session_not_found') {
      return const AuthServiceException(AuthFailure.session);
    }
  }
  return AuthServiceException(fallback);
}
