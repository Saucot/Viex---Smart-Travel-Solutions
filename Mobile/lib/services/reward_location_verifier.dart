import 'package:geolocator/geolocator.dart';

import '../controllers/gps_controller.dart';
import '../controllers/gps_lifecycle_binding.dart';
import '../models/commercial_place.dart';
import '../models/device_location.dart';
import 'device_location_service.dart';

const double rewardGeofenceRadiusMeters = 100.0;
const double rewardMaxAccuracyMeters = 50.0;
const Duration rewardMaxLocationAge = Duration(seconds: 60);
const Duration rewardMaxFutureSkew = Duration(seconds: 5);

enum RewardLocationStatus { verified, rejected, locationError }

enum RewardLocationIssue {
  commercialLocationUnavailable,
  mockedLocation,
  precisePermissionRequired,
  missingAccuracy,
  insufficientAccuracy,
  staleReading,
  futureReading,
  outsideRadius,
}

/// Resultado de verificación puntual en primer plano para recompensas comerciales.
/// El control local es orientativo; Supabase realiza la validación definitiva.
class RewardLocationResult {
  const RewardLocationResult._({
    required this.status,
    this.issue,
    this.locationFailure,
    this.distanceMeters,
    this.horizontalAccuracyMeters,
    this.reading,
  });

  const RewardLocationResult.verified({
    required DeviceLocation reading,
    required double distanceMeters,
    required double horizontalAccuracyMeters,
  }) : this._(
         status: RewardLocationStatus.verified,
         distanceMeters: distanceMeters,
         horizontalAccuracyMeters: horizontalAccuracyMeters,
         reading: reading,
       );

  const RewardLocationResult.rejected(
    RewardLocationIssue issue, {
    double? distanceMeters,
    double? horizontalAccuracyMeters,
  }) : this._(
         status: RewardLocationStatus.rejected,
         issue: issue,
         distanceMeters: distanceMeters,
         horizontalAccuracyMeters: horizontalAccuracyMeters,
       );

  const RewardLocationResult.locationError(DeviceLocationFailure failure)
    : this._(
        status: RewardLocationStatus.locationError,
        locationFailure: failure,
      );

  final RewardLocationStatus status;
  final RewardLocationIssue? issue;
  final DeviceLocationFailure? locationFailure;
  final double? distanceMeters;
  final double? horizontalAccuracyMeters;

  /// Lectura efímera en memoria disponible solo cuando la evaluación local aprueba.
  final DeviceLocation? reading;

  bool get isVerified => status == RewardLocationStatus.verified;

  bool get canOpenSettings =>
      locationFailure == DeviceLocationFailure.deniedForever ||
      locationFailure == DeviceLocationFailure.serviceDisabled ||
      issue == RewardLocationIssue.precisePermissionRequired;

  String? get userMessage => switch (status) {
    RewardLocationStatus.verified => null,
    RewardLocationStatus.locationError => DeviceLocationException(
      locationFailure ?? DeviceLocationFailure.unexpected,
    ).message,
    RewardLocationStatus.rejected => switch (issue) {
      RewardLocationIssue.commercialLocationUnavailable =>
        'El establecimiento no tiene una ubicación confirmada para validar recompensas.',
      RewardLocationIssue.mockedLocation =>
        'El dispositivo informó una ubicación simulada y no puede usarse para recompensas.',
      RewardLocationIssue.precisePermissionRequired =>
        'Activa la ubicación precisa para validar tu cercanía a la recompensa.',
      RewardLocationIssue.missingAccuracy =>
        'El dispositivo no informó la precisión horizontal del GPS. Inténtalo de nuevo.',
      RewardLocationIssue.insufficientAccuracy =>
        'La precisión GPS actual (${horizontalAccuracyMeters?.round() ?? 0} m) supera el máximo permitido de 50 m. Muévete a un lugar abierto e inténtalo de nuevo.',
      RewardLocationIssue.staleReading =>
        'La lectura GPS tiene más de 60 segundos de antigüedad. Solicita una nueva lectura.',
      RewardLocationIssue.futureReading =>
        'La marca de tiempo de la ubicación no coincide con el reloj actual. Inténtalo de nuevo.',
      RewardLocationIssue.outsideRadius => _outsideRadiusMessage(),
      null => 'No se pudo validar tu cercanía con el establecimiento.',
    },
  };

  String _outsideRadiusMessage() {
    final distance = distanceMeters;
    final accuracy = horizontalAccuracyMeters;
    if (distance != null &&
        accuracy != null &&
        distance <= rewardGeofenceRadiusMeters &&
        distance + accuracy > rewardGeofenceRadiusMeters) {
      return 'Estás a ${distance.round()} m, pero la incertidumbre GPS (±${accuracy.round()} m) supera el límite de 100 m. Acércate un poco más o espera mejor señal.';
    }
    if (distance != null) {
      return 'Estás a ${distance.round()} m del establecimiento. Debes encontrarte dentro de un radio de 100 m (incluyendo precisión GPS).';
    }
    return 'Debes encontrarte dentro de un radio de 100 m del establecimiento.';
  }
}

/// Verificador bajo demanda en primer plano para recompensas comerciales.
/// No persiste coordenadas personales ni reutiliza autorizaciones previas.
class RewardLocationVerifier {
  RewardLocationVerifier({
    required this.gpsController,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _lifecycle = GpsLifecycleBinding(gpsController, onDeactivate: _invalidate);
  }

  final GpsController gpsController;
  final DateTime Function() _now;
  late final GpsLifecycleBinding _lifecycle;
  bool _busy = false;
  bool _disposed = false;
  int _generation = 0;
  DeviceLocationFailure? _lastSettingsFailure;

  static RewardLocationResult evaluate({
    required DeviceLocation reading,
    required CommercialPoint target,
    required DateTime nowUtc,
  }) {
    if (reading.isMocked) {
      return const RewardLocationResult.rejected(
        RewardLocationIssue.mockedLocation,
      );
    }
    if (reading.accuracyStatus != DeviceLocationAccuracy.precise) {
      return const RewardLocationResult.rejected(
        RewardLocationIssue.precisePermissionRequired,
      );
    }
    final accuracy = reading.horizontalAccuracy;
    if (accuracy == null) {
      return const RewardLocationResult.rejected(
        RewardLocationIssue.missingAccuracy,
      );
    }
    if (accuracy > rewardMaxAccuracyMeters) {
      return RewardLocationResult.rejected(
        RewardLocationIssue.insufficientAccuracy,
        horizontalAccuracyMeters: accuracy,
      );
    }

    final age = nowUtc.toUtc().difference(reading.timestamp.toUtc());
    if (age < -rewardMaxFutureSkew) {
      return const RewardLocationResult.rejected(
        RewardLocationIssue.futureReading,
      );
    }
    if (age > rewardMaxLocationAge) {
      return const RewardLocationResult.rejected(
        RewardLocationIssue.staleReading,
      );
    }

    final distance = Geolocator.distanceBetween(
      reading.latitude,
      reading.longitude,
      target.latitude,
      target.longitude,
    );
    if (!distance.isFinite || distance < 0) {
      return const RewardLocationResult.locationError(
        DeviceLocationFailure.invalidReading,
      );
    }

    if (distance + accuracy > rewardGeofenceRadiusMeters) {
      return RewardLocationResult.rejected(
        RewardLocationIssue.outsideRadius,
        distanceMeters: distance,
        horizontalAccuracyMeters: accuracy,
      );
    }

    return RewardLocationResult.verified(
      reading: reading,
      distanceMeters: distance,
      horizontalAccuracyMeters: accuracy,
    );
  }

  /// Solicita una lectura GPS nueva y evalúa proximidad para recompensas.
  Future<RewardLocationResult> verify(CommercialPoint? target) async {
    if (target == null) {
      return const RewardLocationResult.rejected(
        RewardLocationIssue.commercialLocationUnavailable,
      );
    }
    if (_disposed || !_lifecycle.isForeground || !gpsController.isActive) {
      return const RewardLocationResult.locationError(
        DeviceLocationFailure.cancelled,
      );
    }
    if (_busy || gpsController.isBusy) {
      return const RewardLocationResult.locationError(
        DeviceLocationFailure.busy,
      );
    }

    final version = ++_generation;
    _busy = true;
    _lastSettingsFailure = null;
    try {
      await gpsController.obtainLocation();
      if (!_isCurrent(version)) {
        return const RewardLocationResult.locationError(
          DeviceLocationFailure.cancelled,
        );
      }
      final reading = gpsController.location;
      if (reading == null) {
        final failure = gpsController.failure ?? DeviceLocationFailure.cancelled;
        _lastSettingsFailure = failure;
        return RewardLocationResult.locationError(failure);
      }
      final evaluated = evaluate(
        reading: reading,
        target: target,
        nowUtc: _now().toUtc(),
      );
      if (evaluated.issue == RewardLocationIssue.precisePermissionRequired) {
        _lastSettingsFailure = DeviceLocationFailure.deniedForever;
      }
      return evaluated;
    } catch (_) {
      return const RewardLocationResult.locationError(
        DeviceLocationFailure.unexpected,
      );
    } finally {
      try {
        // Limpia la lectura del controlador GPS para no retener coordenadas ni reutilizarlas.
        if (!_disposed) gpsController.cancelReading();
      } finally {
        _busy = false;
      }
    }
  }

  bool _isCurrent(int version) =>
      !_disposed &&
      version == _generation &&
      _lifecycle.isForeground &&
      gpsController.isActive;

  void _invalidate() {
    _generation++;
  }

  void cancel() {
    if (_disposed) return;
    _invalidate();
    _lastSettingsFailure = null;
    gpsController.cancelReading();
  }

  Future<bool> openSettings() =>
      gpsController.openSettings(failureOverride: _lastSettingsFailure);

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _invalidate();
    _lastSettingsFailure = null;
    _lifecycle.dispose();
    gpsController.cancelReading();
  }
}
