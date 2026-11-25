import 'itinerary_activity.dart';

enum GeneratedContentStatus { missing, incompatible, compatible }

/// Resumen de public.itinerarios y proyección del contenido original consultado.
/// No sustituye el contrato de la simulación ni los modelos provisionales del mapa.
class UserItinerary {
  const UserItinerary({
    required this.id,
    required this.ownerProfileId,
    required this.name,
    required this.destination,
    required this.budget,
    required this.state,
    required this.generatedAt,
    required this.generatedContentStatus,
    this.originalActivities = const [],
    this.contentRevision,
    this.startDate,
    this.endDate,
  });

  final String id;
  final String ownerProfileId;
  final String name;
  final String destination;
  final num? budget;
  final String? state;
  final DateTime? generatedAt;
  final DateTime? startDate;
  final DateTime? endDate;
  final GeneratedContentStatus generatedContentStatus;
  final List<ItineraryActivity> originalActivities;

  /// Identidad de la instantánea local, no una revisión certificada remota.
  final Object? contentRevision;

  bool get canRequestSimulation =>
      generatedContentStatus == GeneratedContentStatus.compatible;

  factory UserItinerary.fromJson(Map<String, dynamic> json) {
    String text(String key) {
      final value = json[key];
      if (value is! String) _invalid();
      return value;
    }

    final id = text('id');
    final owner = text('usuario_id');
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    );
    if (!uuid.hasMatch(id) || !uuid.hasMatch(owner)) _invalid();
    for (final key in [
      'presupuesto',
      'estado',
      'generado_at',
      'itinerario_generado',
    ]) {
      if (!json.containsKey(key)) _invalid();
    }
    final budget = json['presupuesto'];
    final state = json['estado'];
    final date = json['generado_at'];
    if (budget != null && (budget is! num || !budget.isFinite || budget < 0)) {
      _invalid();
    }
    if (state != null && state is! String) _invalid();
    if (date != null && (date is! String || DateTime.tryParse(date) == null)) {
      _invalid();
    }
    final generated = json['itinerario_generado'];
    final compatible =
        generated != null && _compatibleGeneratedContent(generated);
    return UserItinerary(
      id: id,
      ownerProfileId: owner,
      name: text('nombre'),
      destination: text('destino'),
      budget: budget as num?,
      state: state as String?,
      generatedAt: date == null ? null : DateTime.parse(date as String),
      startDate: _calendarDate(json['fecha_inicio']),
      endDate: _calendarDate(json['fecha_fin']),
      originalActivities: compatible
          ? ItineraryActivity.fromGenerated(generated as Map)
          : const [],
      contentRevision: compatible ? Object() : null,
      generatedContentStatus: generated == null
          ? GeneratedContentStatus.missing
          : compatible
          ? GeneratedContentStatus.compatible
          : GeneratedContentStatus.incompatible,
    );
  }
}

DateTime? _calendarDate(Object? raw) {
  if (raw is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
    return null;
  }
  final parsed = DateTime.tryParse(raw);
  return parsed?.toIso8601String().split('T').first == raw ? parsed : null;
}

Never _invalid() =>
    throw const FormatException('El resumen del itinerario no es válido.');

/// Comprobación local conservadora del formato leído por readActivities (4e1f6bf).
/// No guarda actividades, no reajusta costos y no sustituye validación del servidor.
bool _compatibleGeneratedContent(Object generated) {
  if (generated is! Map || generated['dias'] is! List) return false;
  var activityCount = 0;
  final usedIds = <String>{};
  for (final day in generated['dias'] as List) {
    if (day is! Map || day['actividades'] is! List) return false;
    final rawDay = day['dia'];
    final dayNumber =
        rawDay is num && rawDay.isFinite && rawDay == rawDay.truncate()
        ? rawDay.toInt()
        : activityCount + 1;
    final activities = day['actividades'] as List;
    for (var index = 0; index < activities.length; index++) {
      final activity = activities[index];
      if (activity is! Map ||
          activity['nombre'] is! String ||
          (activity['nombre'] as String).trim().isEmpty) {
        return false;
      }
      final rawCost = activity['costo_estimado'];
      final cost = rawCost is num
          ? rawCost
          : rawCost is String && rawCost.trim().isNotEmpty
          ? num.tryParse(rawCost.trim())
          : null;
      if (cost == null || !cost.isFinite || cost < 0) return false;
      final rawId = activity['actividad_id'] is String
          ? activity['actividad_id']
          : activity['id'];
      final explicitId = rawId is String ? rawId.trim() : '';
      // Solo una identidad temporal de validación, nunca se envía ni crea un UUID.
      final id = explicitId.isEmpty
          ? 'dia-$dayNumber-actividad-${index + 1}'
          : explicitId;
      if (!usedIds.add(id)) return false;
      activityCount++;
    }
  }
  return activityCount > 0;
}
