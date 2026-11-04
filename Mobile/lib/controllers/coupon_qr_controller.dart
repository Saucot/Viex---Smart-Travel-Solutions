import 'package:flutter/foundation.dart';

import '../models/coupon_validation.dart';
import '../services/coupon_qr_service.dart';
import 'auth_controller.dart';

enum CouponQrStatus {
  signedOut,
  profileMissing,
  initial,
  loading,
  loaded,
  error,
}

/// Estado de consulta para turistas; no navega, registra canjes ni conserva JWT.
class CouponQrController extends ChangeNotifier {
  CouponQrController({
    required AuthController authController,
    required CouponQrService couponService,
  }) : _auth = authController,
       _service = couponService {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthController _auth;
  final CouponQrService _service;
  CouponQrStatus _status = CouponQrStatus.signedOut;
  CouponValidation? _result;
  CouponQrException? _error;
  String? _authUserId;
  String? _profileId;
  // Solo se retiene en memoria para un reintento explícito de un error técnico.
  String? _retryCode;
  int _version = 0;
  int _notificationDepth = 0;
  bool _disposed = false;

  CouponQrStatus get status => _status;
  CouponValidation? get result => _result;
  CouponQrException? get error => _error;
  String? get message => _error?.message;
  bool get isLoading => _status == CouponQrStatus.loading;
  bool get canValidate => !_disposed && _sessionReady && !isLoading;
  bool get canRetry =>
      canValidate && _status == CouponQrStatus.error && _retryCode != null;

  bool get _sessionReady =>
      _auth.status == AuthStatus.authenticated &&
      _authUserId != null &&
      _profileId != null &&
      _auth.user?.id == _authUserId &&
      _auth.profile?.id == _profileId &&
      _auth.profile?.authId == _authUserId;

  void _clearValues() {
    _result = null;
    _error = null;
    _retryCode = null;
  }

  void _onAuthChanged() {
    if (_disposed) return;
    final user = _auth.user;
    final profile = _auth.profile;
    final ready =
        _auth.status == AuthStatus.authenticated &&
        user != null &&
        profile != null &&
        profile.authId == user.id;
    final nextUser = ready ? user.id : null;
    final nextProfile = ready ? profile.id : null;
    if (ready && nextUser == _authUserId && nextProfile == _profileId) return;
    ++_version;
    _authUserId = nextUser;
    _profileId = nextProfile;
    _clearValues();
    _status = ready ? CouponQrStatus.initial : _unavailableStatus;
    notifyListeners();
  }

  CouponQrStatus get _unavailableStatus =>
      _auth.status == AuthStatus.profileMissing
      ? CouponQrStatus.profileMissing
      : CouponQrStatus.signedOut;

  Future<void> validate({required String code}) async {
    if (!canValidate) return;
    final normalizedCode = code.trim();
    final version = ++_version;
    _clearValues();
    _status = CouponQrStatus.loading;
    notifyListeners();
    try {
      // Un listener puede reiniciar, cerrar sesión o liberar este controlador.
      if (!_isCurrent(version)) return;
      final result = await _service.validate(code: normalizedCode);
      if (!_isCurrent(version)) return;
      _result = result;
      // Los cinco estados de negocio son resultados, no errores de transporte.
      _status = CouponQrStatus.loaded;
      notifyListeners();
    } catch (error) {
      if (!_isCurrent(version)) return;
      final failure = error is CouponQrException
          ? error
          : const CouponQrException(CouponQrFailure.unexpected);
      _result = null;
      _error = failure;
      if (normalizedCode.isNotEmpty &&
          failure.kind != CouponQrFailure.session &&
          failure.kind != CouponQrFailure.unavailable &&
          failure.statusCode != 401 &&
          failure.statusCode != 403) {
        _retryCode = normalizedCode;
      }
      _status = CouponQrStatus.error;
      notifyListeners();
    }
  }

  /// No hay reintentos automáticos ni reuso del código entre sesiones.
  Future<void> retry() async {
    final code = _retryCode;
    if (!canRetry || code == null) return;
    await validate(code: code);
  }

  /// Descarta localmente una consulta y sus resultados; no cancela el HTTP enviado.
  void reset() {
    if (_disposed) return;
    ++_version;
    _clearValues();
    _status = _sessionReady ? CouponQrStatus.initial : _unavailableStatus;
    notifyListeners();
  }

  bool _isCurrent(int version) =>
      !_disposed && version == _version && _sessionReady;

  @override
  void notifyListeners() {
    if (_disposed) return;
    _notificationDepth++;
    try {
      super.notifyListeners();
    } finally {
      _notificationDepth--;
      if (_disposed && _notificationDepth == 0) super.dispose();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ++_version;
    _auth.removeListener(_onAuthChanged);
    _clearValues();
    _authUserId = null;
    _profileId = null;
    _status = CouponQrStatus.signedOut;
    // Auth y el servicio inyectados pertenecen al llamador.
    if (_notificationDepth == 0) super.dispose();
  }
}
