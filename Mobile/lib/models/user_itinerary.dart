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
    this.agendaDays = const [],
    this.hasReadableAgenda = false,
    this.hasIncompleteAgenda = false,
    this.persistedEstimatedCost,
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
  final List<ItineraryDay> agendaDays;
  final bool hasReadableAgenda;
  final bool hasIncompleteAgenda;
  final double? persistedEstimatedCost;

  // Los registros históricos pueden tener agenda legible sin estado reconocido.
  bool get canViewOriginal => state != 'planeado' && state != 'generando';

  int? get durationDays {
    final start = startDate;
    final end = endDate;
    if (start == null || end == null || end.isBefore(start)) return null;
    return DateTime.utc(
          end.year,
          end.month,
          end.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
        1;
  }

  int get agendaActivityCount =>
      agendaDays.fold(0, (total, day) => total + day.activities.length);

  bool get hasIrregularDays {
    final numbers = agendaDays.map((day) => day.number).toSet();
    final period = durationDays;
    return numbers.contains(null) ||
        numbers.length != agendaDays.length ||
        (agendaDays.isNotEmpty &&
            (numbers.any(
                  (number) =>
                      number != null && number > (period ?? agendaDays.length),
                ) ||
                (period != null && period != agendaDays.length)));
  }

  DateTime? dateForDay(ItineraryDay day) {
    final number = day.number;
    final length = durationDays;
    if (number == null ||
        length == null ||
        number > length ||
        agendaDays.where((entry) => entry.number == number).length != 1) {
      return null;
    }
    final start = startDate!;
    return DateTime.utc(start.year, start.month, start.day + number - 1);
  }

  double? get activityCostTotal {
    if (hasIncompleteAgenda) return null;
    var total = 0.0;
    var foundActivity = false;
    for (final day in agendaDays) {
      for (final activity in day.activities) {
        final cost = activity.cost;
        if (cost == null) return null;
        total += cost;
        foundActivity = true;
      }
    }
    return foundActivity && total.isFinite ? total : null;
  }

  double? get estimatedCost =>
      canViewOriginal ? persistedEstimatedCost ?? activityCostTotal : null;

  bool get hasEstimateDiscrepancy {
    final persisted = persistedEstimatedCost;
    final computed = activityCostTotal;
    return persisted != null &&
        computed != null &&
        (persisted - computed).abs() > 0.0100000001;
  }

  /// Identidad de la instantánea local, no una revisión certificada remota.
  final Object? contentRevision;

  bool get canRequestSimulation =>
      state == 'generado' &&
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
    final rawDays = generated is Map ? generated['dias'] : null;
    final days = rawDays is List
        ? ItineraryActivity.readDays(rawDays)
        : const <ItineraryDay>[];
    final hasIncompleteAgenda =
        rawDays is List &&
        (days.length != rawDays.length ||
            days.any((day) => day.hasUnreadableActivities));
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
      agendaDays: days,
      hasReadableAgenda:
          rawDays is List && (rawDays.isEmpty || days.isNotEmpty),
      hasIncompleteAgenda: hasIncompleteAgenda,
      persistedEstimatedCost: ItineraryActivity.estimatedCost(
        generated is Map ? generated['costo_total_estimado'] : null,
      ),
      originalActivities: compatible
          ? List.unmodifiable(days.expand((day) => day.activities))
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
    final dayNumber =
        ItineraryActivity.explicitDay(day['dia']) ?? activityCount + 1;
    final activities = day['actividades'] as List;
    for (var index = 0; index < activities.length; index++) {
      final activity = activities[index];
      if (activity is! Map ||
          activity['nombre'] is! String ||
          (activity['nombre'] as String).trim().isEmpty) {
        return false;
      }
      if (ItineraryActivity.estimatedCost(activity['costo_estimado']) == null) {
        return false;
      }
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
