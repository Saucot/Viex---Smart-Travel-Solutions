enum DeviceLocationAccuracy { precise, approximate }

/// Lectura del dispositivo, independiente de las ubicaciones de itinerarios.
class DeviceLocation {
  DeviceLocation({
    required this.latitude,
    required this.longitude,
    required this.horizontalAccuracy,
    required DateTime timestamp,
    required this.accuracyStatus,
    this.isMocked = false,
  }) : timestamp = timestamp.toUtc() {
    if (!latitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        !longitude.isFinite ||
        longitude < -180 ||
        longitude > 180 ||
        (horizontalAccuracy != null &&
            (!horizontalAccuracy!.isFinite || horizontalAccuracy! < 0))) {
      throw const FormatException('La lectura de ubicación no es válida.');
    }
  }

  final double latitude;
  final double longitude;

  /// Null significa que el proveedor no informó una medida de precisión.
  final double? horizontalAccuracy;
  final DateTime timestamp;
  final DeviceLocationAccuracy accuracyStatus;
  final bool isMocked;
}
