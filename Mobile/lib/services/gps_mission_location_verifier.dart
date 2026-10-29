import 'package:geolocator/geolocator.dart';

import '../controllers/gps_controller.dart';
import '../controllers/gps_lifecycle_binding.dart';
import '../models/device_location.dart';
import '../models/tourist_mission.dart';
import 'device_location_service.dart';
import 'mission_location_verifier.dart';

/// Verificación puntual en primer plano. No conserva ni registra coordenadas.
/// El llamador conserva la propiedad del GpsController inyectado y debe liberarlo.
class GpsMissionLocationVerifier implements CancellableMissionLocationVerifier {
  GpsMissionLocationVerifier({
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

  @override
  Future<MissionLocationVerification> verify(TouristMission mission) async {
    int? operationVersion;
    MissionLocationVerification result(
      MissionLocationStatus status, {
      MissionLocationIssue? issue,
      DeviceLocationFailure? failure,
      double? distance,
      double? accuracy,
    }) {
      final version = operationVersion;
      return MissionLocationVerification(
        missionId: mission.id,
        status: status,
        issue: issue,
        locationFailure: failure,
        distanceMeters: distance,
        horizontalAccuracyMeters: accuracy,
        isCurrent: version == null ? null : () => _isCurrent(version),
      );
    }

    final requirement = mission.locationRequirement;
    if (requirement == null) {
      return result(
        MissionLocationStatus.unavailable,
        issue: MissionLocationIssue.notConfigured,
      );
    }
    if (_disposed || !_lifecycle.isForeground || !gpsController.isActive) {
      return result(
        MissionLocationStatus.locationError,
        failure: DeviceLocationFailure.cancelled,
      );
    }
    if (_busy || gpsController.isBusy) {
      return result(
        MissionLocationStatus.locationError,
        failure: DeviceLocationFailure.busy,
      );
    }
    final version = ++_generation;
    operationVersion = version;
    _busy = true;
    MissionLocationVerification evaluateReading() {
      final reading = gpsController.location;
      if (reading == null) {
        return result(
          MissionLocationStatus.locationError,
          failure: gpsController.failure ?? DeviceLocationFailure.cancelled,
        );
      }
      if (requirement.requirePreciseLocation &&
          reading.accuracyStatus != DeviceLocationAccuracy.precise) {
        return result(
          MissionLocationStatus.uncertain,
          issue: MissionLocationIssue.precisePermissionRequired,
        );
      }
      final accuracy = reading.horizontalAccuracy;
      if (accuracy == null) {
        return result(
          MissionLocationStatus.uncertain,
          issue: MissionLocationIssue.missingAccuracy,
        );
      }
      if (accuracy > requirement.maxHorizontalAccuracyMeters) {
        return result(
          MissionLocationStatus.uncertain,
          issue: MissionLocationIssue.insufficientAccuracy,
        );
      }
      final age = _now().toUtc().difference(reading.timestamp);
      if (age.isNegative) {
        return result(
          MissionLocationStatus.uncertain,
          issue: MissionLocationIssue.futureReading,
        );
      }
      if (age > requirement.maxAge) {
        return result(
          MissionLocationStatus.uncertain,
          issue: MissionLocationIssue.staleReading,
        );
      }
      final distance = Geolocator.distanceBetween(
        reading.latitude,
        reading.longitude,
        requirement.latitude,
        requirement.longitude,
      );
      if (!distance.isFinite || distance < 0) {
        return result(
          MissionLocationStatus.locationError,
          failure: DeviceLocationFailure.invalidReading,
        );
      }
      // Estimación conservadora: no garantiza presencia ni evita suplantación.
      if (distance + accuracy <= requirement.radiusMeters) {
        return result(
          MissionLocationStatus.verified,
          distance: distance,
          accuracy: accuracy,
        );
      }
      if (distance - accuracy > requirement.radiusMeters) {
        return result(
          MissionLocationStatus.rejected,
          issue: MissionLocationIssue.outsideRange,
          distance: distance,
          accuracy: accuracy,
        );
      }
      return result(
        MissionLocationStatus.uncertain,
        issue: MissionLocationIssue.boundaryOverlap,
        distance: distance,
        accuracy: accuracy,
      );
    }

    late final MissionLocationVerification candidate;
    try {
      // S6-01 administra permisos, una muestra, timeout y cancelación.
      await gpsController.obtainLocation();
      candidate = _isCurrent(version)
          ? evaluateReading()
          : result(
              MissionLocationStatus.locationError,
              failure: DeviceLocationFailure.cancelled,
            );
    } catch (_) {
      candidate = result(
        MissionLocationStatus.locationError,
        failure: DeviceLocationFailure.unexpected,
      );
    } finally {
      try {
        // Limpieza normal: no invalida por sí misma una verificación vigente.
        // Sus listeners sí pueden provocar una pausa o una cancelación.
        if (!_disposed) gpsController.cancelReading();
      } finally {
        _busy = false;
      }
    }
    if (!_isCurrent(version)) {
      return result(
        MissionLocationStatus.locationError,
        failure: DeviceLocationFailure.cancelled,
      );
    }
    return candidate;
  }

  bool _isCurrent(int version) =>
      !_disposed &&
      version == _generation &&
      _lifecycle.isForeground &&
      gpsController.isActive;

  void _invalidate() {
    _generation++;
  }

  @override
  void cancel() {
    if (_disposed) return;
    _invalidate();
    gpsController.cancelReading();
  }

  void dispose() {
    if (_disposed) return;
    // Invalidar antes de cualquier callback que pueda volver a entrar.
    _disposed = true;
    _invalidate();
    _lifecycle.dispose();
    gpsController.cancelReading();
  }
}
