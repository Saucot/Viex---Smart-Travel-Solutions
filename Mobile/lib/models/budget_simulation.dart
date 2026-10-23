/// Contrato de optimizar-presupuesto, revisado en Backend 4e1f6bf.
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
  final List<SimulatedBudgetActivity> suggestedActivities;
  final List<String> warnings;
  final String message;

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
    return BudgetSimulation._(
      itineraryId: _text(json, 'itinerario_id'),
      simulation: simulation,
      maximumBudget: _amount(json, 'presupuesto_maximo'),
      originalCost: _amount(json, 'costo_original'),
      adjustedCost: _amount(json, 'costo_ajustado'),
      savings: _amount(json, 'ahorro'),
      withinBudget: _boolean(json, 'dentro_del_presupuesto'),
      transportIncluded: transportIncluded,
      keptActivities: List.unmodifiable(
        _list(
          json,
          'actividades_conservadas',
        ).map(SimulatedBudgetActivity.fromJson),
      ),
      removedActivities: List.unmodifiable(
        _list(
          json,
          'actividades_retiradas',
        ).map(RemovedBudgetActivity.fromJson),
      ),
      suggestedActivities: List.unmodifiable(
        _list(
          json,
          'actividades_sugeridas',
        ).map(SimulatedBudgetActivity.fromJson),
      ),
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
      activityId: _text(json, 'actividad_id'),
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
      activityId: _text(json, 'actividad_id'),
      name: _text(json, 'nombre'),
      estimatedCost: _amount(json, 'costo_estimado'),
      protected: _boolean(json, 'protegida'),
      reason: _text(json, 'motivo'),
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
