import 'commercial_place.dart';
import 'itinerary_activity.dart';

/// Contrato de optimizar-presupuesto (Fase 08.2).
/// Los importes están en unidades monetarias, no en centavos.
class BudgetSimulation {
  const BudgetSimulation._({
    required this.itineraryId,
    required this.simulation,
    required this.maximumBudget,
    required this.originalCost,
    required this.adjustedCost,
    required this.savings,
    required this.withinBudget,
    required this.transportIncluded,
    required this.keptActivities,
    required this.removedActivities,
    required this.suggestedActivities,
    required this.warnings,
    required this.message,
  });

  final String itineraryId;
  final bool simulation;
  final double maximumBudget;
  final double originalCost;
  final double adjustedCost;
  final double savings;
  final bool withinBudget;
  final bool transportIncluded;
  final List<SimulatedBudgetActivity> keptActivities;
  final List<RemovedBudgetActivity> removedActivities;
  final List<SuggestedBudgetActivity> suggestedActivities;
  final List<String> warnings;
  final String message;

  double get keptActivitiesCost =>
      keptActivities.fold(0.0, (sum, item) => sum + item.estimatedCost);

  double get suggestedActivitiesCost =>
      suggestedActivities.fold(0.0, (sum, item) => sum + item.estimatedCost);

  /// Suma exclusivamente actividades conservadas y sugeridas; nunca duplica retiradas.
  double get calculatedAdjustedCost =>
      keptActivitiesCost + suggestedActivitiesCost;

  bool get hasAdjustedCostDiscrepancy =>
      (adjustedCost - calculatedAdjustedCost).abs() > 0.0100000001;

  int get effectiveActivityCount =>
      keptActivities.length + suggestedActivities.length;

  bool get hasSubstitutions => suggestedActivities.isNotEmpty;

  RemovedBudgetActivity? replacedActivityFor(
    SuggestedBudgetActivity suggested,
  ) {
    for (final removed in removedActivities) {
      if (removed.activityId == suggested.replacesActivityId) return removed;
    }
    return null;
  }

  SuggestedBudgetActivity? replacementFor(RemovedBudgetActivity removed) {
    for (final suggested in suggestedActivities) {
      if (suggested.replacesActivityId == removed.activityId) return suggested;
    }
    return null;
  }

  /// Rechaza campos ausentes, tipos incorrectos e importes no finitos.
  /// No recalcula ni sustituye el resultado del algoritmo del servidor.
  factory BudgetSimulation.fromJson(Object? value) {
    final json = _object(value, 'respuesta');
    final simulation = _boolean(json, 'simulacion');
    final transportIncluded = _boolean(json, 'transporte_incluido');
    if (!simulation || transportIncluded) {
      throw const FormatException(
        'Se esperaba una simulación sin transporte incluido.',
      );
    }
    final kept = List<SimulatedBudgetActivity>.unmodifiable(
      _list(
        json,
        'actividades_conservadas',
      ).map(SimulatedBudgetActivity.fromJson),
    );
    final removed = List<RemovedBudgetActivity>.unmodifiable(
      _list(
        json,
        'actividades_retiradas',
      ).map(RemovedBudgetActivity.fromJson),
    );
    final suggested = List<SuggestedBudgetActivity>.unmodifiable(
      _list(
        json,
        'actividades_sugeridas',
      ).map(SuggestedBudgetActivity.fromJson),
    );

    if (suggested.isNotEmpty) {
      final keptIds = {for (final item in kept) item.activityId};
      final removedById = {for (final item in removed) item.activityId: item};
      final seenSuggestedIds = <String>{};
      final seenReplacedIds = <String>{};
      for (final item in suggested) {
        if (!seenSuggestedIds.add(item.activityId)) {
          throw const FormatException(
            'actividad_id repetido en actividades_sugeridas.',
          );
        }
        if (keptIds.contains(item.activityId) ||
            removedById.containsKey(item.activityId)) {
          throw const FormatException(
            'actividad_id sugerida colisiona con una actividad original.',
          );
        }
        if (keptIds.contains(item.replacesActivityId)) {
          throw const FormatException(
            'Una actividad conservada no puede ser sustituida.',
          );
        }
        final replaced = removedById[item.replacesActivityId];
        if (replaced == null) {
          throw const FormatException(
            'reemplaza_actividad_id debe existir en actividades_retiradas.',
          );
        }
        if (replaced.protected) {
          throw const FormatException(
            'Una actividad protegida no puede ser sustituida.',
          );
        }
        if (!seenReplacedIds.add(item.replacesActivityId)) {
          throw const FormatException(
            'Una actividad retirada no puede tener múltiples reemplazos.',
          );
        }
      }
    }

    return BudgetSimulation._(
      itineraryId: _idText(json, 'itinerario_id'),
      simulation: simulation,
      maximumBudget: _amount(json, 'presupuesto_maximo'),
      originalCost: _amount(json, 'costo_original'),
      adjustedCost: _amount(json, 'costo_ajustado'),
      savings: _amount(json, 'ahorro'),
      withinBudget: _boolean(json, 'dentro_del_presupuesto'),
      transportIncluded: transportIncluded,
      keptActivities: kept,
      removedActivities: removed,
      suggestedActivities: suggested,
      warnings: List.unmodifiable(
        _list(json, 'advertencias').map((warning) {
          if (warning is! String) {
            throw const FormatException('advertencias debe contener textos.');
          }
          return warning;
        }),
      ),
      message: _text(json, 'mensaje'),
    );
  }
}

/// Actividad resumida por el simulador; no contiene ubicación ni coordenadas.
class SimulatedBudgetActivity {
  const SimulatedBudgetActivity._({
    required this.activityId,
    required this.name,
    required this.estimatedCost,
    required this.protected,
  });

  final String activityId;
  final String name;
  final double estimatedCost;
  final bool protected;

  factory SimulatedBudgetActivity.fromJson(Object? value) {
    final json = _object(value, 'actividad');
    return SimulatedBudgetActivity._(
      activityId: _idText(json, 'actividad_id'),
      name: _text(json, 'nombre'),
      estimatedCost: _amount(json, 'costo_estimado'),
      protected: _boolean(json, 'protegida'),
    );
  }
}

class RemovedBudgetActivity extends SimulatedBudgetActivity {
  const RemovedBudgetActivity._({
    required super.activityId,
    required super.name,
    required super.estimatedCost,
    required super.protected,
    required this.reason,
  }) : super._();

  final String reason;

  factory RemovedBudgetActivity.fromJson(Object? value) {
    final json = _object(value, 'actividad retirada');
    return RemovedBudgetActivity._(
      activityId: _idText(json, 'actividad_id'),
      name: _text(json, 'nombre'),
      estimatedCost: _amount(json, 'costo_estimado'),
      protected: _boolean(json, 'protegida'),
      reason: _text(json, 'motivo'),
    );
  }
}

class SuggestedActivityLocation {
  const SuggestedActivityLocation._({
    this.latitude,
    this.longitude,
    this.municipality,
    this.address,
    this.placeName,
  });

  final double? latitude;
  final double? longitude;
  final String? municipality;
  final String? address;
  final String? placeName;

  bool get hasValidCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude! >= -90 &&
      latitude! <= 90 &&
      longitude! >= -180 &&
      longitude! <= 180;

  factory SuggestedActivityLocation.fromJson(Object? value) {
    final json = _object(value, 'ubicacion');
    final rawLat = json['latitud'];
    final rawLon = json['longitud'];
    if (rawLat != null && rawLat is! num) {
      throw const FormatException('latitud debe ser numérica o nula.');
    }
    if (rawLon != null && rawLon is! num) {
      throw const FormatException('longitud debe ser numérica o nula.');
    }
    return SuggestedActivityLocation._(
      latitude: (rawLat as num?)?.toDouble(),
      longitude: (rawLon as num?)?.toDouble(),
      municipality: _optionalText(json, 'municipio'),
      address: _optionalText(json, 'direccion'),
      placeName: _optionalText(json, 'nombre_lugar'),
    );
  }
}

class SuggestedBudgetActivity extends SimulatedBudgetActivity {
  const SuggestedBudgetActivity._({
    required super.activityId,
    required super.name,
    required super.estimatedCost,
    required super.protected,
    required this.replacesActivityId,
    required this.experienceId,
    required this.commerceId,
    this.description,
    this.category,
    required this.day,
    required this.location,
  }) : super._();

  final String replacesActivityId;
  final String experienceId;
  final String commerceId;
  final String? description;
  final String? category;
  final int day;
  final SuggestedActivityLocation location;

  bool get isFree => estimatedCost == 0;

  ItineraryActivity toItineraryActivity() => ItineraryActivity(
    id: activityId,
    positionalId: false,
    name: name,
    cost: estimatedCost,
    protected: protected,
    placeName: location.placeName,
    address: location.address,
    municipality: location.municipality,
    latitude: location.latitude,
    longitude: location.longitude,
    day: day,
    description: description,
    category: category,
    experienceId: experienceId,
    commerceId: commerceId,
  );

  factory SuggestedBudgetActivity.fromJson(Object? value) {
    final json = _object(value, 'actividad sugerida');
    return SuggestedBudgetActivity._(
      activityId: _idText(json, 'actividad_id'),
      name: _text(json, 'nombre'),
      estimatedCost: _amount(json, 'costo_estimado'),
      protected: _boolean(json, 'protegida'),
      replacesActivityId: _idText(json, 'reemplaza_actividad_id'),
      experienceId: _uuidText(json, 'experiencia_id'),
      commerceId: _uuidText(json, 'comercio_id'),
      description: _optionalText(json, 'descripcion'),
      category: _optionalText(json, 'categoria'),
      day: _positiveInt(json, 'dia'),
      location: SuggestedActivityLocation.fromJson(json['ubicacion']),
    );
  }
}

Map<String, dynamic> _object(Object? value, String field) {
  if (value is! Map<String, dynamic>) {
    throw FormatException('$field debe ser un objeto JSON.');
  }
  return value;
}

String _text(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$key debe ser un texto no vacío.');
  }
  return value;
}

String _idText(Map<String, dynamic> json, String key) => _text(json, key).trim();

String? _optionalText(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw FormatException('$key debe ser un texto o nulo.');
  }
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String _uuidText(Map<String, dynamic> json, String key) {
  final value = _idText(json, key);
  if (!CommercialPlace.isValidUuid(value)) {
    throw FormatException('$key debe ser un UUID válido.');
  }
  return value;
}

int _positiveInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! num || !value.isFinite || value != value.truncate() || value <= 0) {
    throw FormatException('$key debe ser un entero positivo.');
  }
  return value.toInt();
}

bool _boolean(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException('$key debe ser booleano.');
  return value;
}

double _amount(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! num || !value.isFinite || value < 0) {
    throw FormatException('$key debe ser un número finito no negativo.');
  }
  return value.toDouble();
}

List<dynamic> _list(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! List) throw FormatException('$key debe ser una lista.');
  return value;
}
