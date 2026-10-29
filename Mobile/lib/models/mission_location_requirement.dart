/// Configuración explícita por misión, sin valores turísticos predeterminados.
class MissionLocationRequirement {
  MissionLocationRequirement({
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    required this.maxHorizontalAccuracyMeters,
    required this.maxAge,
    required this.requirePreciseLocation,
    required this.isSynthetic,
  }) {
    if (!latitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        !longitude.isFinite ||
        longitude < -180 ||
        longitude > 180) {
      throw ArgumentError('El objetivo geográfico no es válido.');
    }
    if (!radiusMeters.isFinite ||
        radiusMeters <= 0 ||
        !maxHorizontalAccuracyMeters.isFinite ||
        maxHorizontalAccuracyMeters < 0 ||
        maxAge <= Duration.zero) {
      throw ArgumentError('Radio, precisión o antigüedad máxima no válidos.');
    }
  }
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final double maxHorizontalAccuracyMeters;
  final Duration maxAge;
  final bool requirePreciseLocation;
  final bool isSynthetic;
}
