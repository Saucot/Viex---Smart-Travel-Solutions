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
    this.municipality,
    this.latitude,
    this.longitude,
    this.day = 1,
    this.description,
    this.category,
    this.experienceId,
    this.commerceId,
  });

  final String id;
  final bool positionalId;
  final String name;
  final double? cost;
  final bool protected;
  final String? placeName;
  final String? address;
  final String? municipality;
  final double? latitude;
  final double? longitude;
  final int day;
  final String? description;
  final String? category;

  /// Referencias comerciales opcionales emitidas por el Backend actualizado.
  /// Permanecen nulas en itinerarios históricos sin invalidarlos.
  final String? experienceId;
  final String? commerceId;

  static final _uuidPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  bool get hasValidCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude! >= -90 &&
      latitude! <= 90 &&
      longitude! >= -180 &&
      longitude! <= 180;

  bool get hasCommercialIdentifiers =>
      experienceId != null && commerceId != null;

  bool get hasNonZeroCoordinates =>
      hasValidCoordinates && !(latitude == 0 && longitude == 0);

  static double? estimatedCost(Object? raw) {
    final cost = raw is num
        ? raw.toDouble()
        : raw is String
        ? double.tryParse(raw.trim())
        : null;
    return cost != null && cost.isFinite && cost >= 0 ? cost : null;
  }

  static int? explicitDay(Object? raw) =>
      raw is num && raw.isFinite && raw == raw.truncate() ? raw.toInt() : null;

  static List<ItineraryDay> readDays(List<dynamic> source) {
    final result = <ItineraryDay>[];
    var activityCount = 0;
    for (final block in source) {
      if (block is! Map || block['actividades'] is! List) continue;
      final number = explicitDay(block['dia']);
      // Conserva el respaldo que usa readActivities para los IDs históricos.
      final backendDay = number ?? activityCount + 1;
      final activities = block['actividades'] as List;
      final readable = <ItineraryActivity>[];
      for (var index = 0; index < activities.length; index++) {
        final raw = activities[index];
        if (raw is! Map) continue;
        final name = _text(raw['nombre']);
        if (name == null) continue;
        final rawId = raw['actividad_id'] is String
            ? raw['actividad_id']
            : raw['id'];
        final explicitId = _text(rawId);
        final location = raw['ubicacion'];
        double? coordinate(String key) {
          final value = location is Map ? location[key] : null;
          return value is num ? value.toDouble() : null;
        }

        readable.add(
          ItineraryActivity(
            id: explicitId ?? 'dia-$backendDay-actividad-${index + 1}',
            positionalId: explicitId == null,
            name: name,
            cost: estimatedCost(raw['costo_estimado']),
            protected: raw['protegida'] == true || raw['protected'] == true,
            placeName: _text(location is Map ? location['nombre_lugar'] : null),
            address: _text(location is Map ? location['direccion'] : null),
            municipality: _text(location is Map ? location['municipio'] : null),
            latitude: coordinate('latitud'),
            longitude: coordinate('longitud'),
            day: backendDay,
            description: _text(raw['descripcion']),
            category: _text(raw['categoria']),
            experienceId: _uuid(raw['experiencia_id']),
            commerceId: _uuid(raw['comercio_id']),
          ),
        );
      }
      activityCount += readable.length;
      result.add(
        ItineraryDay(
          number: number != null && number > 0 ? number : null,
          activities: List.unmodifiable(readable),
          hasUnreadableActivities: readable.length != activities.length,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  static String? _text(Object? raw) =>
      raw is String && raw.trim().isNotEmpty ? raw.trim() : null;

  static String? _uuid(Object? raw) {
    final value = _text(raw);
    return value != null && _uuidPattern.hasMatch(value) ? value : null;
  }
}

/// Bloque tal como se recibió. Un número ausente o repetido no acredita una fecha.
class ItineraryDay {
  const ItineraryDay({
    required this.number,
    required this.activities,
    required this.hasUnreadableActivities,
  });

  final int? number;
  final List<ItineraryActivity> activities;
  final bool hasUnreadableActivities;
}
