import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/user_profile.dart';
import '../services/supabase_auth_service.dart';

enum AuthStatus {
  unauthenticated,
  restoring,
  loading,
  authenticated,
  error,
  sessionExpired,
  sessionInvalid,
  profileMissing,
}

enum RegistrationResult {
  confirmationPending,
  authenticated,
  failed,
  discarded,
}

class AuthController extends ChangeNotifier {
  AuthController(this._service) {
    _subscription = _service.userChanges.listen(
      _onUserChanged,
      onError: (Object error, StackTrace stack) {
        if (_disposed ||
            !_acceptEvents ||
            _restorationPending ||
            _retryRestoration) {
          return;
        }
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
    if (_service.currentUser != null) {
      _startupRestoration = true;
      unawaited(_restoreSession());
    }
  }

  final AuthService _service;
  late final StreamSubscription<AuthUser?> _subscription;
  AuthStatus _status = AuthStatus.unauthenticated;
  AuthUser? _user;
  UserProfile? _profile;
  String? _message;
  int _version = 0;
  bool _disposed = false;
  bool _authenticationPending = false;
  bool _restorationPending = false;
  bool _retryRestoration = false;
  bool _startupRestoration = false;
  bool _signingOut = false;
  bool _acceptEvents = true;

  AuthStatus get status => _status;
  AuthUser? get user => _user;
  UserProfile? get profile => _profile;
  String? get message => _message;
  bool get isLoading =>
      _status == AuthStatus.loading ||
      _status == AuthStatus.restoring ||
      _signingOut;
  bool get canRetryRestoration => _retryRestoration && !isLoading;
  bool get restoringAtStartup => _startupRestoration;
  bool get canRetryProfile =>
      _user != null &&
      !isLoading &&
      (_status == AuthStatus.profileMissing || _status == AuthStatus.error);

  /// Cambia al invalidar el contexto de sesión, no durante una renovación válida.
  int get sessionRevision => _version;

  UserProfile? get confirmedProfile =>
      !isLoading &&
          _status == AuthStatus.authenticated &&
          _profile?.authId == _user?.id
      ? _profile
      : null;

  Future<void> signIn({required String email, required String password}) async {
    await _authenticate(
      () => _service.signIn(email: email.trim(), password: password),
    );
  }

  Future<RegistrationResult> signInWithGoogle() => _authenticate(
    _service.signInWithGoogle,
    nullResult: RegistrationResult.discarded,
  );

  Future<RegistrationResult> signUp({
    required String email,
    required String password,
    required String name,
    required String lastNames,
  }) async {
    if (_user != null || _service.currentUser != null) {
      return RegistrationResult.discarded;
    }
    return _authenticate(
      () => _service.signUp(
        email: email.trim(),
        password: password,
        name: name.trim(),
        lastNames: lastNames.trim(),
      ),
    );
  }

  Future<void> retryRestoration() async {
    if (!_disposed && canRetryRestoration) await _restoreSession();
  }

  Future<void> _restoreSession() async {
    final version = ++_version;
    _restorationPending = true;
    _retryRestoration = false;
    _clear();
    _status = AuthStatus.restoring;
    notifyListeners();
    try {
      if (!_isCurrent(version)) return;
      final user = await _service.restoreSession();
      if (!_isCurrent(version)) return;
      _restorationPending = false;
      if (user == null) {
        _status = AuthStatus.unauthenticated;
        notifyListeners();
      } else {
        await _loadProfile(user, version);
      }
    } catch (error) {
      if (!_isCurrent(version)) return;
      final failure = safeAuthException(error, fallback: AuthFailure.session);
      _status = switch (failure.kind) {
        AuthFailure.sessionExpired => AuthStatus.sessionExpired,
        AuthFailure.session => AuthStatus.sessionInvalid,
        _ => AuthStatus.error,
      };
      _restorationPending = false;
      _retryRestoration =
          _status == AuthStatus.error && _service.currentUser != null;
      _message = failure.message;
      notifyListeners();
    } finally {
      if (_isCurrent(version)) _restorationPending = false;
    }
  }

  Future<RegistrationResult> _authenticate(
    Future<AuthUser?> Function() submit, {
    RegistrationResult nullResult = RegistrationResult.confirmationPending,
  }) async {
    if (_disposed || _authenticationPending || isLoading) {
      return RegistrationResult.discarded;
    }
    final version = ++_version;
    _acceptEvents = true;
    _retryRestoration = false;
    _startupRestoration = false;
    _authenticationPending = true;
    _clear();
    _status = AuthStatus.loading;
    notifyListeners();
    try {
      if (!_isCurrent(version)) return RegistrationResult.discarded;
      final user = await submit();
      if (!_isCurrent(version)) return RegistrationResult.discarded;
      if (user == null) {
        final current = _service.currentUser;
        if (current != null) {
          await _loadProfile(current, version);
          return RegistrationResult.discarded;
        }
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return _isCurrent(version)
            ? nullResult
            : RegistrationResult.discarded;
      }
      await _loadProfile(user, version);
      if (!_isCurrent(version)) return RegistrationResult.discarded;
      return confirmedProfile != null
          ? RegistrationResult.authenticated
          : RegistrationResult.failed;
    } catch (error) {
      if (!_isCurrent(version)) return RegistrationResult.discarded;
      _fail(error);
      return _isCurrent(version)
          ? RegistrationResult.failed
          : RegistrationResult.discarded;
    } finally {
      _authenticationPending = false;
    }
  }

  void _onUserChanged(AuthUser? user) {
    if (_disposed ||
        !_acceptEvents ||
        _signingOut ||
        _restorationPending ||
        _retryRestoration) {
      return;
    }
    if (user == null) {
      ++_version;
      _clear();
      _status = AuthStatus.unauthenticated;
      notifyListeners();
    } else if (!_authenticationPending ||
        (_user != null && _user?.id != user.id)) {
      // Una renovación de la misma cuenta no inicia otra consulta en paralelo.
      if (_user?.id == user.id) return;
      unawaited(_loadProfile(user, ++_version));
    }
  }

  Future<void> retryProfile() async {
    if (_disposed || !canRetryProfile) return;
    await _loadProfile(_user!, ++_version);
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
      if (!_isCurrent(version)) return;
      final failure = safeAuthException(error, fallback: AuthFailure.profile);
      _fail(
        failure,
        user:
            _service.currentUser?.id == user.id &&
                (failure.kind == AuthFailure.profile ||
                    failure.kind == AuthFailure.network)
            ? user
            : null,
      );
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
    _restorationPending = false;
    _retryRestoration = false;
    _startupRestoration = false;
    _signingOut = true;
    _clear();
    _status = AuthStatus.unauthenticated;
    notifyListeners();
    try {
      await _service.signOut();
    } catch (error) {
      if (!_disposed) {
        final failure = safeAuthException(error);
        _message = failure.kind == AuthFailure.sessionStorage
            ? failure.message
            : 'Sesión cerrada en este dispositivo. No se pudo confirmar '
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

  void _fail(Object error, {AuthUser? user}) {
    _clear();
    _user = user;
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
