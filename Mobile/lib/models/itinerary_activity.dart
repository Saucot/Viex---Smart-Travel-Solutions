/// Actividad del contenido original; no cambia el contrato del simulador.
class ItineraryActivity {
  const ItineraryActivity({
    required this.id,
    required this.positionalId,
    required this.name,
    required this.cost,
    required this.protected,
    this.placeName,
    this.address,
    this.latitude,
    this.longitude,
    this.day = 1,
    this.description,
    this.category,
  });

  final String id;
  final bool positionalId;
  final String name;
  final double cost;
  final bool protected;
  final String? placeName;
  final String? address;
  final double? latitude;
  final double? longitude;
  final int day;
  final String? description;
  final String? category;

  bool get hasValidCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude! >= -90 &&
      latitude! <= 90 &&
      longitude! >= -180 &&
      longitude! <= 180;

  /// Reproduce readActivities de Backend 4e1f6bf, incluso el respaldo del día.
  /// Se usa solo después de la validación de compatibilidad de UserItinerary.
  static List<ItineraryActivity> fromGenerated(Map generated) {
    final result = <ItineraryActivity>[];
    for (final day in generated['dias'] as List) {
      final rawDay = day['dia'];
      final dayNumber =
          rawDay is num && rawDay.isFinite && rawDay == rawDay.truncate()
          ? rawDay.toInt()
          : result.length + 1;
      final activities = day['actividades'] as List;
      for (var index = 0; index < activities.length; index++) {
        final raw = activities[index] as Map;
        // Un actividad_id vacío NO cae a id: así se comporta el Backend.
        final rawId = raw['actividad_id'] is String
            ? raw['actividad_id']
            : raw['id'];
        final explicitId = rawId is String ? rawId.trim() : '';
        final location = raw['ubicacion'];
        String? text(String key) {
          final value = location is Map ? location[key] : null;
          return value is String && value.trim().isNotEmpty
              ? value.trim()
              : null;
        }

        double? coordinate(String key) {
          final value = location is Map ? location[key] : null;
          return value is num ? value.toDouble() : null;
        }

        final cost = raw['costo_estimado'];
        String? optionalText(Object? value) =>
            value is String && value.trim().isNotEmpty ? value.trim() : null;
        result.add(
          ItineraryActivity(
            id: explicitId.isEmpty
                ? 'dia-$dayNumber-actividad-${index + 1}'
                : explicitId,
            positionalId: explicitId.isEmpty,
            name: (raw['nombre'] as String).trim(),
            cost: cost is num
                ? cost.toDouble()
                : double.parse((cost as String).trim()),
            protected: raw['protegida'] == true || raw['protected'] == true,
            placeName: text('nombre_lugar'),
            address: text('direccion'),
            latitude: coordinate('latitud'),
            longitude: coordinate('longitud'),
            day: dayNumber,
            description: optionalText(raw['descripcion']),
            category: optionalText(raw['categoria']),
          ),
        );
      }
    }
    return List.unmodifiable(result);
  }
}
