import 'activity_location.dart';

class Activity {
  const Activity({
    required this.nombre,
    required this.categoria,
    required this.descripcion,
    required this.costoEstimado,
    required this.ubicacion,
  });

  final String nombre;
  final String categoria;
  final String descripcion;
  final double costoEstimado;
  final ActivityLocation ubicacion;

  factory Activity.fromJson(Map<String, dynamic> json) {
    final locationJson = json['ubicacion'];
    if (locationJson is! Map) {
      throw const FormatException(
        'El campo "ubicacion" debe ser un objeto JSON.',
      );
    }

    return Activity(
      nombre: _readRequiredString(json, 'nombre'),
      categoria: _readRequiredString(json, 'categoria'),
      descripcion: _readRequiredString(json, 'descripcion'),
      costoEstimado: _readRequiredNumber(json, 'costo_estimado'),
      ubicacion: ActivityLocation.fromJson(
        Map<String, dynamic>.from(locationJson),
      ),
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
