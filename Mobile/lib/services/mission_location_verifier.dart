import '../models/tourist_mission.dart';

enum MissionLocationStatus { verified, rejected, unavailable }

/// Resultado de la futura verificación, asociado a una misión concreta.
/// No incluye ubicaciones, radios ni criterios geográficos inventados.
class MissionLocationVerification {
  MissionLocationVerification({required String missionId, required this.status})
    : missionId = missionId.trim() {
    if (this.missionId.isEmpty) {
      throw ArgumentError.value(
        missionId,
        'missionId',
        'No puede estar vacío.',
      );
    }
  }

  final String missionId;
  final MissionLocationStatus status;
}

/// Punto de conexión para una verificación real posterior.
/// S6-02 no proporciona una implementación ni solicita GPS automáticamente.
abstract interface class MissionLocationVerifier {
  Future<MissionLocationVerification> verify(TouristMission mission);
}
