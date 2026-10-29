import '../models/tourist_mission.dart';
import 'device_location_service.dart';

enum MissionLocationStatus {
  verified,
  rejected,
  unavailable,
  uncertain,
  locationError,
}

enum MissionLocationIssue {
  notConfigured,
  precisePermissionRequired,
  missingAccuracy,
  insufficientAccuracy,
  staleReading,
  futureReading,
  outsideRange,
  boundaryOverlap,
}

/// Resultado asociado a una misión. Solo conserva medidas relativas, no coordenadas.
class MissionLocationVerification {
  MissionLocationVerification({
    required String missionId,
    required this.status,
    this.issue,
    this.locationFailure,
    this.distanceMeters,
    this.horizontalAccuracyMeters,
    this._isCurrent,
  }) : missionId = missionId.trim() {
    if (this.missionId.isEmpty) {
      throw ArgumentError.value(
        missionId,
        'missionId',
        'No puede estar vacío.',
      );
    }
    for (final value in [distanceMeters, horizontalAccuracyMeters]) {
      if (value != null && (!value.isFinite || value < 0)) {
        throw ArgumentError('Las medidas deben ser finitas y no negativas.');
      }
    }
  }
  final bool Function()? _isCurrent;

  /// Vigencia local consultada también por el consumidor tras el await.
  /// Los proveedores anteriores sin una solicitud cancelable conservan su contrato.
  bool get isCurrent => _isCurrent?.call() ?? true;

  final String missionId;
  final MissionLocationStatus status;
  final MissionLocationIssue? issue;
  final DeviceLocationFailure? locationFailure;
  final double? distanceMeters;
  final double? horizontalAccuracyMeters;
}

abstract interface class MissionLocationVerifier {
  Future<MissionLocationVerification> verify(TouristMission mission);
}

/// Opcional para conservar proveedores existentes; la cancelación es local.
abstract interface class CancellableMissionLocationVerifier
    implements MissionLocationVerifier {
  void cancel();
}
