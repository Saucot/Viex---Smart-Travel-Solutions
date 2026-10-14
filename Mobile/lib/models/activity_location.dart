class ActivityLocation {
  const ActivityLocation({
    required this.nombreLugar,
    required this.direccion,
    required this.latitud,
    required this.longitud,
  });

  final String nombreLugar;
  final String direccion;
  /// Coordinates are optional while Mobile is resolving the place with Mapbox.
  final double? latitud;
  final double? longitud;

  bool get hasValidCoordinates {
    final lat = latitud;
    final lon = longitud;
    return lat != null &&
        lon != null &&
        lat.isFinite &&
        lon.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lon >= -180 &&
        lon <= 180;
  }

  factory ActivityLocation.fromJson(Map<String, dynamic> json) {
    return ActivityLocation(
      nombreLugar: _readRequiredString(json, 'nombre_lugar'),
      direccion: _readRequiredString(json, 'direccion'),
      latitud: _readOptionalNumber(json, 'latitud'),
      longitud: _readOptionalNumber(json, 'longitud'),
    );
  }

  static String _readRequiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('El campo "$key" debe ser un texto no vacío.');
    }
    return value;
  }

  static double? _readOptionalNumber(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) {
      return null;
    }
    if (value is! num) {
      throw FormatException('El campo "$key" debe ser numérico.');
    }
    return value.toDouble();
  }
}
