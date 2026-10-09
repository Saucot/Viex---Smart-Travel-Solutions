class ActivityLocation {
  const ActivityLocation({
    required this.nombreLugar,
    required this.direccion,
    required this.latitud,
    required this.longitud,
  });

  final String nombreLugar;
  final String direccion;
  final double latitud;
  final double longitud;

  bool get hasValidCoordinates =>
      latitud.isFinite &&
      longitud.isFinite &&
      latitud >= -90 &&
      latitud <= 90 &&
      longitud >= -180 &&
      longitud <= 180;

  factory ActivityLocation.fromJson(Map<String, dynamic> json) {
    return ActivityLocation(
      nombreLugar: _readRequiredString(json, 'nombre_lugar'),
      direccion: _readRequiredString(json, 'direccion'),
      latitud: _readRequiredNumber(json, 'latitud'),
      longitud: _readRequiredNumber(json, 'longitud'),
    );
  }

  static String _readRequiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('El campo "$key" debe ser un texto no vacío.');
    }
    return value;
  }

  static double _readRequiredNumber(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! num) {
      throw FormatException('El campo "$key" debe ser numérico.');
    }
    return value.toDouble();
  }
}
