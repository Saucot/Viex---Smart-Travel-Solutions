import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/user_profile.dart';
import '../services/supabase_auth_service.dart';

enum AuthStatus {
  unauthenticated,
  loading,
  authenticated,
  error,
  profileMissing,
}

class AuthController extends ChangeNotifier {
  AuthController(this._service) {
    _subscription = _service.userChanges.listen(
      _onUserChanged,
      onError: (Object error, StackTrace stack) {
        if (_disposed || !_acceptEvents) return;
        final failure = safeAuthException(error, fallback: AuthFailure.session);
        if (_preserveSessionOnNetworkFailure(failure)) return;
        ++_version;
        _clear();
        _status = AuthStatus.error;
        _message = safeAuthException(
          error,
          fallback: AuthFailure.session,
        ).message;
        notifyListeners();
      },
    );
    final user = _service.currentUser;
    if (user != null) unawaited(_loadProfile(user, ++_version));
  }

  final AuthService _service;
  late final StreamSubscription<AuthUser?> _subscription;
  AuthStatus _status = AuthStatus.unauthenticated;
  AuthUser? _user;
  UserProfile? _profile;
  String? _message;
  int _version = 0;
  bool _disposed = false;
  bool _loginPending = false;
  bool _signingOut = false;
  bool _acceptEvents = true;

  AuthStatus get status => _status;
  AuthUser? get user => _user;
  UserProfile? get profile => _profile;
  String? get message => _message;
  bool get isLoading => _status == AuthStatus.loading || _signingOut;

  /// Cambia al invalidar el contexto de sesión, no durante una renovación válida.
  int get sessionRevision => _version;

  UserProfile? get confirmedProfile =>
      !isLoading &&
          _status == AuthStatus.authenticated &&
          _profile?.authId == _user?.id
      ? _profile
      : null;

  Future<void> signIn({required String email, required String password}) async {
    if (_disposed || _loginPending || isLoading) return;
    final version = ++_version;
    _acceptEvents = true;
    _loginPending = true;
    _clear();
    _status = AuthStatus.loading;
    notifyListeners();
    try {
      final user = await _service.signIn(
        email: email.trim(),
        password: password,
      );
      if (_isCurrent(version)) await _loadProfile(user, version);
    } catch (error) {
      if (_isCurrent(version)) _fail(error);
    } finally {
      _loginPending = false;
    }
  }

  void _onUserChanged(AuthUser? user) {
    if (_disposed || !_acceptEvents || _signingOut) return;
    if (user == null) {
      ++_version;
      _clear();
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    } else if (!_loginPending) {
      // Un refresh del mismo usuario no descarta un perfil ya comprobado.
      if (_user?.id == user.id && _status == AuthStatus.authenticated) return;
      unawaited(_loadProfile(user, ++_version));
    }
  }

  Future<void> _loadProfile(AuthUser user, int version) async {
    if (!_isCurrent(version)) return;
    _clear();
    _user = user;
    _status = AuthStatus.loading;
    notifyListeners();
    try {
      final profile = await _service.getOwnProfile(user.id);
      if (!_isCurrent(version)) return;
      if (_service.currentUser?.id != user.id ||
          (profile != null && profile.authId != user.id)) {
        throw const AuthServiceException(AuthFailure.session);
      }
      _profile = profile;
      _status = profile == null
          ? AuthStatus.profileMissing
          : AuthStatus.authenticated;
      _message = profile == null
          ? 'Tu sesión es válida, pero no hay un perfil propio disponible. '
                'Contacta al equipo; la aplicación no creará uno automáticamente.'
          : null;
      notifyListeners();
    } catch (error) {
      if (_isCurrent(version)) _fail(error);
    }
  }

  /// No se cachea el token en el controlador ni se entrega sin perfil propio.
  Future<String?> validAccessToken({bool forceRefresh = false}) async {
    if (_disposed || _status != AuthStatus.authenticated) return null;
    final version = _version;
    try {
      final token = await _service.validAccessToken(forceRefresh: forceRefresh);
      if (!_isCurrent(version)) return null;
      if (token == null || _service.currentUser?.id != _user?.id) {
        throw const AuthServiceException(AuthFailure.session);
      }
      if (_message != null) {
        _message = null;
        notifyListeners();
      }
      return token;
    } catch (error) {
      if (_isCurrent(version)) {
        final failure = safeAuthException(error, fallback: AuthFailure.session);
        if (_preserveSessionOnNetworkFailure(failure)) throw failure;
        ++_version;
        _fail(error);
      }
      return null;
    }
  }

  bool _preserveSessionOnNetworkFailure(AuthServiceException failure) {
    if (failure.kind != AuthFailure.network ||
        _status != AuthStatus.authenticated ||
        _user == null ||
        _service.currentUser?.id != _user!.id) {
      return false;
    }
    _message = failure.message;
    notifyListeners();
    return true;
  }

  Future<void> signOut() async {
    if (_disposed || _signingOut) return;
    ++_version;
    _acceptEvents = false;
    _signingOut = true;
    _clear();
    _status = AuthStatus.unauthenticated;
    notifyListeners();
    try {
      await _service.signOut();
    } catch (_) {
      if (!_disposed) {
        _message =
            'Sesión cerrada en este dispositivo. No se pudo confirmar '
            'la revocación remota; vuelve a intentarlo cuando tengas conexión.';
      }
    } finally {
      _signingOut = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _clear() {
    _user = null;
    _profile = null;
    _message = null;
  }

  void _fail(Object error) {
    _clear();
    _status = AuthStatus.error;
    _message = safeAuthException(error).message;
    notifyListeners();
  }

  bool _isCurrent(int version) => !_disposed && version == _version;

  @override
  void dispose() {
    _disposed = true;
    ++_version;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
