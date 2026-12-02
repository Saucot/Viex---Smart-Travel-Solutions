import 'package:flutter/foundation.dart';

import '../models/device_location.dart';
import '../services/device_location_service.dart';

enum GpsStatus { initial, loading, success, error }

class GpsController extends ChangeNotifier {
  GpsController(this._service, {this.timeout = const Duration(seconds: 20)}) {
    if (timeout <= Duration.zero) throw ArgumentError.value(timeout, 'timeout');
  }

  final DeviceLocationService _service;
  final Duration timeout;
  GpsStatus _status = GpsStatus.initial;
  DeviceLocation? _location;
  DeviceLocationFailure? _failure;
  DeviceLocationAccuracy? _accuracyStatus;
  bool _active = true;
  bool _busy = false;
  bool _disposed = false;
  int _notificationDepth = 0;
  int _version = 0;

  GpsStatus get status => _status;
  DeviceLocation? get location => _location;
  DeviceLocationFailure? get failure => _failure;
  DeviceLocationAccuracy? get accuracyStatus => _accuracyStatus;
  bool get isBusy => _busy;
  bool get isActive => _active && !_disposed;
  String? get message =>
      _failure == null ? null : DeviceLocationException(_failure!).message;

  Future<void> obtainLocation() async {
    if (_disposed || !_active || _busy) return;
    final version = ++_version;
    _busy = true;
    _location = null;
    _failure = null;
    _accuracyStatus = null;
    _status = GpsStatus.loading;
    notifyListeners();
    try {
      // Un listener de loading puede cancelar, desactivar o liberar el controlador.
      if (!_isCurrent(version)) return;
      final result = await _service.readCurrent(timeout: timeout);
      if (!_isCurrent(version)) return;
      _location = result;
      _accuracyStatus = result.accuracyStatus;
      _status = GpsStatus.success;
    } catch (error) {
      if (!_isCurrent(version)) return;
      _failure = error is DeviceLocationException
          ? error.kind
          : DeviceLocationFailure.unexpected;
      _accuracyStatus = error is DeviceLocationException
          ? error.accuracyStatus
          : null;
      _status = _failure == DeviceLocationFailure.cancelled
          ? GpsStatus.initial
          : GpsStatus.error;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool _isCurrent(int version) => !_disposed && _active && version == _version;

  void deactivate() {
    if (_disposed || !_active) return;
    _active = false;
    cancelReading();
  }

  /// Cancela la muestra pendiente sin cambiar si la pantalla está activa.
  void cancelReading() {
    if (_disposed) return;
    ++_version;
    _service.cancel();
    _location = null;
    _failure = null;
    _accuracyStatus = null;
    _status = GpsStatus.initial;
    notifyListeners();
  }

  void activate() {
    if (!_disposed) _active = true;
  }

  Future<bool> openSettings({DeviceLocationFailure? failureOverride}) async {
    if (_disposed || !_active || _busy) return false;
    final effectiveFailure = failureOverride ?? _failure;
    try {
      return effectiveFailure == DeviceLocationFailure.deniedForever
          ? await _service.openAppSettings()
          : await _service.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    _notificationDepth++;
    try {
      super.notifyListeners();
    } finally {
      _notificationDepth--;
      // Los recursos se invalidan al instante; cerrar ChangeNotifier espera
      // a que salgan todos sus callbacks síncronos, incluso los anidados.
      if (_notificationDepth == 0 && _disposed) super.dispose();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ++_version;
    _service.cancel();
    _location = null;
    if (_notificationDepth == 0) super.dispose();
  }
}
