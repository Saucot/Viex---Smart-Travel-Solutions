import 'device_location.dart';

/// Antigüedad máxima aceptada para la lectura GPS de origen de exploración.
/// Es independiente de las reglas de geofencing de recompensas (en metros).
const itineraryOriginMaxAge = Duration(minutes: 2);

/// Precisión horizontal máxima aceptada (en metros) para definir el origen de
/// exploración regional (en kilómetros). No valida presencia física puntual.
const double itineraryOriginMaxHorizontalAccuracyMeters = 1000;

/// Problemas locales al obtener o validar la ubicación del turista antes de
/// generar un itinerario por radio de exploración.
enum ItineraryOriginIssue {
  denied,
  deniedForever,
  serviceDisabled,
  timeout,
  invalidReading,
  staleReading,
  insufficientAccuracy,
  cancelled,
  busy,
  unexpected,
}

/// Mensaje local seguro para el usuario. Nunca incluye coordenadas personales.
String itineraryOriginIssueMessage(ItineraryOriginIssue issue) =>
    switch (issue) {
      ItineraryOriginIssue.denied =>
        'Permiso de ubicación denegado. Concede el permiso para buscar experiencias cercanas.',
      ItineraryOriginIssue.deniedForever =>
        'El permiso de ubicación está bloqueado. Habilítalo en los ajustes de la app e inténtalo de nuevo.',
      ItineraryOriginIssue.serviceDisabled =>
        'La ubicación del dispositivo está desactivada. Activa el GPS para generar tu itinerario.',
      ItineraryOriginIssue.timeout =>
        'No se obtuvo tu ubicación a tiempo. Inténtalo de nuevo en un lugar con mejor señal.',
      ItineraryOriginIssue.invalidReading =>
        'La ubicación obtenida no es válida. Vuelve a obtenerla antes de generar.',
      ItineraryOriginIssue.staleReading =>
        'La ubicación obtenida es obsoleta. Obtén una ubicación actualizada antes de generar.',
      ItineraryOriginIssue.insufficientAccuracy =>
        'La precisión de tu ubicación es insuficiente para el radio de exploración. Inténtalo de nuevo en un espacio con mejor señal.',
      ItineraryOriginIssue.cancelled =>
        'Se canceló la obtención de tu ubicación actual.',
      ItineraryOriginIssue.busy => 'Ya hay una solicitud de ubicación en curso.',
      ItineraryOriginIssue.unexpected =>
        'No se pudo obtener tu ubicación actual. Inténtalo de nuevo.',
    };

/// Valida frescura, rango numérico y precisión de una lectura GPS para usarla
/// como origen efímero de exploración (en km), sin persistir coordenadas.
ItineraryOriginIssue? validateItineraryOriginReading(
  DeviceLocation location,
  DateTime now,
) {
  if (!location.latitude.isFinite ||
      location.latitude < -90 ||
      location.latitude > 90 ||
      !location.longitude.isFinite ||
      location.longitude < -180 ||
      location.longitude > 180) {
    return ItineraryOriginIssue.invalidReading;
  }
  final age = now.toUtc().difference(location.timestamp);
  if (age.isNegative) {
    return ItineraryOriginIssue.invalidReading;
  }
  if (age >= itineraryOriginMaxAge) {
    return ItineraryOriginIssue.staleReading;
  }
  final accuracy = location.horizontalAccuracy;
  if (accuracy == null ||
      !accuracy.isFinite ||
      accuracy < 0 ||
      accuracy > itineraryOriginMaxHorizontalAccuracyMeters) {
    return ItineraryOriginIssue.insufficientAccuracy;
  }
  return null;
}

/// Origen geográfico efímero y radio de exploración (en kilómetros) para
/// invocar `generar-itinerarios`. Nunca utiliza coordenadas de respaldo ni se
/// persiste en almacenamiento local o remoto.
class ItineraryGenerationOrigin {
  factory ItineraryGenerationOrigin({
    required double latitude,
    required double longitude,
    required int radiusKm,
  }) {
    if (!latitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        !longitude.isFinite ||
        longitude < -180 ||
        longitude > 180 ||
        !ItineraryDraft.validRadiusKm(radiusKm)) {
      throw const FormatException(
        'El origen geográfico o el radio de exploración no son válidos.',
      );
    }
    return ItineraryGenerationOrigin._(
      latitude: latitude,
      longitude: longitude,
      radiusKm: radiusKm,
    );
  }

  const ItineraryGenerationOrigin._({
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
  });

  final double latitude;
  final double longitude;
  final int radiusKm;

  Map<String, Object> toRequestBody(String itineraryId) => {
    'itinerario_id': itineraryId,
    'origen': {'latitud': latitude, 'longitud': longitude},
    'radio_km': radiusKm,
  };

  /// Nunca expone coordenadas personales en logs ni diagnósticos.
  @override
  String toString() => 'ItineraryGenerationOrigin(radioKm: $radiusKm)';
}

/// Preferencias de viaje revisadas por el usuario antes de crear el borrador.
class ItineraryDraft {
  static const fixedDestination = 'Comarca Lagunera';
  static const explorationRadiiKm = <int>[2, 5, 10, 20];
  static const defaultExplorationRadiusKm = 5;

  factory ItineraryDraft({
    required String name,
    String destination = fixedDestination,
    required DateTime start,
    required DateTime end,
    required int budgetCents,
    required Iterable<String> interests,
    int radiusKm = defaultExplorationRadiusKm,
    DateTime? minStartDate,
  }) {
    final labels = interests.map((value) => value.trim()).toSet();
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    if (!validTitle(name) ||
        destination.trim() != fixedDestination ||
        !validRadiusKm(radiusKm) ||
        !validDateRange(start, end, minStartDate: minStartDate) ||
        !validBudget(budgetCents) ||
        labels.isEmpty ||
        labels.contains('')) {
      throw const FormatException('Las preferencias del viaje no son válidas.');
    }
    return ItineraryDraft._(
      name.trim(),
      fixedDestination,
      first,
      last,
      budgetCents,
      List.unmodifiable(labels),
      radiusKm,
    );
  }

  const ItineraryDraft._(
    this.name,
    this.destination,
    this.start,
    this.end,
    this.budgetCents,
    this.interests,
    this.radiusKm,
  );

  final String name;
  final String destination;
  final DateTime start;
  final DateTime end;
  final int budgetCents;
  final List<String> interests;

  /// Radio de exploración en kilómetros (línea recta aproximada).
  /// Se envía únicamente al invocar `generar-itinerarios`, no al INSERT P03.
  final int radiusKm;

  num get budget => budgetCents / 100;
  Map<String, Object> get preferences => {'intereses': interests};

  /// Día civil local del dispositivo para validar fechas de nuevos viajes.
  static DateTime localToday([DateTime? now]) {
    final local = (now ?? DateTime.now()).toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static bool validDateRange(
    DateTime start,
    DateTime end, {
    DateTime? minStartDate,
  }) {
    if (start.year < 1 || end.year > 9999) return false;
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    if (minStartDate != null) {
      final minDay = DateTime(
        minStartDate.year,
        minStartDate.month,
        minStartDate.day,
      );
      if (first.isBefore(minDay)) return false;
    }
    return !last.isBefore(first);
  }

  static bool validTitle(String? value) {
    final title = value?.trim() ?? '';
    return title.isNotEmpty && title.runes.length <= 150;
  }

  static bool validRadiusKm(int? radiusKm) =>
      radiusKm != null && explorationRadiiKm.contains(radiusKm);

  static List<int> largerRadiiKm(int currentRadiusKm) => List.unmodifiable(
    explorationRadiiKm.where((radius) => radius > currentRadiusKm),
  );

  static bool validBudget(int? cents) =>
      cents != null && cents >= 0 && cents <= 9999999999;

  static String calendarDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
