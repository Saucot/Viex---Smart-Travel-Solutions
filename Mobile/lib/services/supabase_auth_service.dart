import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../models/user_profile.dart';

enum AuthFailure {
  configuration,
  credentials,
  network,
  session,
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
    AuthFailure.credentials => 'Correo o contraseña incorrectos.',
    AuthFailure.network => 'No se pudo conectar con Supabase. Revisa tu conexión e inténtalo de nuevo.',
    AuthFailure.session => 'La sesión no es válida. Inicia sesión de nuevo.',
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
  Future<AuthUser> signIn({required String email, required String password});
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
  Future<AuthUser> signIn({
    required String email,
    required String password,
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
  SupabaseAuthService(this._client);

  final SupabaseClient _client;
  int _sessionVersion = 0;
  Completer<void>? _pendingLogin;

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
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    if (_pendingLogin != null) {
      throw const AuthServiceException(AuthFailure.other);
    }
    final pending = Completer<void>();
    _pendingLogin = pending;
    final version = ++_sessionVersion;
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (version != _sessionVersion ||
          response.session == null ||
          response.user == null ||
          await validAccessToken() == null) {
        throw const AuthServiceException(AuthFailure.session);
      }
      return _user(response.user!);
    } catch (error) {
      throw safeAuthException(error);
    } finally {
      _pendingLogin = null;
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
          .select('id,auth_id,nombre,email')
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
      // Esperar al login pendiente evita que su respuesta restaure una sesión
      // después del logout. El controlador invalida sus datos inmediatamente.
      await _pendingLogin?.future;
      // SDK elimina primero la sesión en memoria, aun si falla la revocación.
      await _client.auth.signOut(scope: SignOutScope.local);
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
  if (error is TimeoutException ||
      error is http.ClientException ||
      error is AuthRetryableFetchException) {
    return const AuthServiceException(AuthFailure.network);
  }
  if (error is AuthException) {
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
