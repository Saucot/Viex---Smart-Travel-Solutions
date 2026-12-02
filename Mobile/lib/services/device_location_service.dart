import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/device_location.dart';

enum DeviceLocationFailure {
  denied,
  deniedForever,
  serviceDisabled,
  timeout,
  invalidReading,
  cancelled,
  busy,
  unexpected,
}

class DeviceLocationException implements Exception {
  const DeviceLocationException(this.kind, {this.accuracyStatus});
  final DeviceLocationFailure kind;
  final DeviceLocationAccuracy? accuracyStatus;

  String get message => switch (kind) {
    DeviceLocationFailure.denied =>
      'Permiso de ubicación denegado. Puedes volver a solicitarlo.',
    DeviceLocationFailure.deniedForever =>
      'El permiso está bloqueado. Puedes habilitarlo en los ajustes de la app.',
    DeviceLocationFailure.serviceDisabled =>
      'La ubicación del dispositivo está desactivada.',
    DeviceLocationFailure.timeout => 'No se obtuvo una lectura dentro del tiempo de espera. Inténtalo de nuevo.',
    DeviceLocationFailure.invalidReading =>
      'El dispositivo devolvió una lectura de ubicación inválida.',
    DeviceLocationFailure.cancelled => 'La solicitud se canceló.',
    DeviceLocationFailure.busy => 'Hay una solicitud de ubicación en curso.',
    DeviceLocationFailure.unexpected =>
      'No se pudo obtener la ubicación. Inténtalo de nuevo.',
  };
}

abstract interface class DeviceLocationService {
  Future<DeviceLocation> readCurrent({required Duration timeout});
  void cancel();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

/// Resumen opcional por intento. Contiene tiempos y conteos, no posiciones.
typedef DeviceLocationDiagnostics = ({
  DeviceLocationAccuracy? accessAccuracy,
  Duration? timeToFirstSample,
  int receivedSamples,
  List<Duration> discardedSampleAges,
  DeviceLocationFailure? failure,
});

class GeolocatorDeviceLocationService implements DeviceLocationService {
  GeolocatorDeviceLocationService({
    GeolocatorPlatform? provider,
    DateTime Function()? now,
    this._approximateAccuracy = LocationAccuracy.medium,
    this._forceLocationManagerForApproximate = false,
    this._onDiagnostics,
  }) : _provider = provider ?? GeolocatorPlatform.instance,
       _now = now ?? DateTime.now;

  final GeolocatorPlatform _provider;
  final DateTime Function() _now;
  final LocationAccuracy _approximateAccuracy;
  final bool _forceLocationManagerForApproximate;
  final void Function(DeviceLocationDiagnostics)? _onDiagnostics;
  bool _busy = false;
  bool _cancelled = false;
  Completer<Position>? _position;

  void _checkCancelled() {
    if (_cancelled) {
      throw const DeviceLocationException(DeviceLocationFailure.cancelled);
    }
  }

  @override
  Future<DeviceLocation> readCurrent({required Duration timeout}) async {
    if (timeout <= Duration.zero) throw ArgumentError.value(timeout, 'timeout');
    if (_busy) {
      throw const DeviceLocationException(DeviceLocationFailure.busy);
    }
    _busy = true;
    _cancelled = false;
    final requestedAt = _now().toUtc();
    StreamSubscription<Position>? subscription;
    DeviceLocationAccuracy? accessAccuracy;
    final onDiagnostics = _onDiagnostics;
    final acquisition = onDiagnostics == null ? null : Stopwatch();
    final discardedAges = onDiagnostics == null ? null : <Duration>[];
    Duration? timeToFirstSample;
    var receivedSamples = 0;
    DeviceLocationFailure? failure;
    try {
      final enabled = await _provider.isLocationServiceEnabled();
      _checkCancelled();
      if (!enabled) {
        throw const DeviceLocationException(
          DeviceLocationFailure.serviceDisabled,
        );
      }
      var permission = await _provider.checkPermission();
      _checkCancelled();
      if (permission == LocationPermission.denied) {
        permission = await _provider.requestPermission();
        // El diálogo de permisos no es cancelable: no iniciamos GPS si salimos.
        _checkCancelled();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const DeviceLocationException(
          DeviceLocationFailure.deniedForever,
        );
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw const DeviceLocationException(DeviceLocationFailure.denied);
      }
      final accuracy = await _provider.getLocationAccuracy();
      _checkCancelled();
      accessAccuracy = accuracy == LocationAccuracyStatus.precise
          ? DeviceLocationAccuracy.precise
          : DeviceLocationAccuracy.approximate;
      final position = Completer<Position>();
      _position = position;
      // Una sola muestra mediante stream cancelable. No se configura un servicio
      // foreground ni seguimiento: se cierra al recibirla, cancelar o vencer.
      final precise = accessAccuracy == DeviceLocationAccuracy.precise;
      acquisition?.start();
      subscription = _provider
          .getPositionStream(
            locationSettings: AndroidSettings(
              accuracy: precise ? LocationAccuracy.high : _approximateAccuracy,
              // Con permiso preciso conservamos la vía nativa de Android.
              forceLocationManager:
                  precise || _forceLocationManagerForApproximate,
              maxUpdateAge: Duration.zero,
            ),
          )
          .listen(
            (value) {
              if (position.isCompleted) return;
              if (acquisition != null) {
                timeToFirstSample ??= acquisition.elapsed;
                receivedSamples++;
              }
              // Android puede emitir primero una muestra histórica del sistema.
              final timestamp = value.timestamp.toUtc();
              if (timestamp.isBefore(requestedAt)) {
                discardedAges?.add(_now().toUtc().difference(timestamp));
                return;
              }
              position.complete(value);
            },
            onError: (Object error, StackTrace stack) {
              if (!position.isCompleted) position.completeError(error, stack);
            },
            onDone: () {
              if (!position.isCompleted) {
                position.completeError(
                  const DeviceLocationException(
                    DeviceLocationFailure.unexpected,
                  ),
                );
              }
            },
          );
      final value = await position.future.timeout(timeout);
      _checkCancelled();
      return DeviceLocation(
        latitude: value.latitude,
        longitude: value.longitude,
        horizontalAccuracy: value.hasAccuracy ? value.accuracy : null,
        timestamp: value.timestamp,
        accuracyStatus: accessAccuracy,
        isMocked: value.isMocked,
      );
    } on DeviceLocationException catch (error) {
      failure = error.kind;
      rethrow;
    } on TimeoutException {
      failure = DeviceLocationFailure.timeout;
      throw DeviceLocationException(
        DeviceLocationFailure.timeout,
        accuracyStatus: accessAccuracy,
      );
    } on LocationServiceDisabledException {
      failure = DeviceLocationFailure.serviceDisabled;
      throw const DeviceLocationException(
        DeviceLocationFailure.serviceDisabled,
      );
    } on PermissionDeniedException {
      failure = DeviceLocationFailure.denied;
      throw const DeviceLocationException(DeviceLocationFailure.denied);
    } on FormatException {
      failure = DeviceLocationFailure.invalidReading;
      throw const DeviceLocationException(DeviceLocationFailure.invalidReading);
    } catch (_) {
      failure = DeviceLocationFailure.unexpected;
      // No registrar excepciones del proveedor ni coordenadas.
      throw const DeviceLocationException(DeviceLocationFailure.unexpected);
    } finally {
      _position = null;
      try {
        await subscription?.cancel();
      } catch (_) {
        failure = DeviceLocationFailure.unexpected;
        rethrow;
      } finally {
        _busy = false;
        if (onDiagnostics != null) {
          try {
            onDiagnostics((
              accessAccuracy: accessAccuracy,
              timeToFirstSample: timeToFirstSample,
              receivedSamples: receivedSamples,
              discardedSampleAges: List<Duration>.unmodifiable(discardedAges!),
              failure: failure,
            ));
          } catch (_) {
            // El observador de la sonda no modifica el resultado de la lectura.
          }
        }
      }
    }
  }

  @override
  void cancel() {
    _cancelled = true;
    final pending = _position;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(
        const DeviceLocationException(DeviceLocationFailure.cancelled),
      );
    }
  }

  @override
  Future<bool> openAppSettings() => _provider.openAppSettings();
  @override
  Future<bool> openLocationSettings() => _provider.openLocationSettings();
}
