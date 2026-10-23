import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/budget_simulation.dart';

import '../fixtures/budget_simulation_fixture.dart';

void main() {
  test('parsea el contrato completo sin requerir ubicación ni coordenadas', () {
    final result = BudgetSimulation.fromJson(simulationFixture());
    expect(result.itineraryId, testItineraryId);
    expect(result.simulation, isTrue);
    expect(result.maximumBudget, 100.0);
    expect(result.originalCost, 130.0);
    expect(result.adjustedCost, 80.0);
    expect(result.savings, 50.0);
    expect(result.withinBudget, isTrue);
    expect(result.transportIncluded, isFalse);
    expect(result.keptActivities.single.activityId, 'dia-1-actividad-1');
    expect(result.keptActivities.single.name, 'Actividad protegida de ejemplo');
    expect(result.keptActivities.single.estimatedCost, 80.0);
    expect(result.keptActivities.single.protected, isTrue);
    expect(result.removedActivities.single.protected, isFalse);
    expect(result.removedActivities.single.estimatedCost, 50.0);
    expect(result.removedActivities.single.reason, contains('retirada'));
    expect(result.suggestedActivities, isEmpty);
    expect(result.warnings, isEmpty);
    expect(result.message, contains('original no fue modificado'));
  });

  test('acepta presupuesto cero, listas vacías y totales cero', () {
    final json = simulationFixture(budget: 0)
      ..['costo_original'] = 0
      ..['costo_ajustado'] = 0
      ..['ahorro'] = 0
      ..['actividades_conservadas'] = []
      ..['actividades_retiradas'] = [];
    final result = BudgetSimulation.fromJson(json);
    expect(result.maximumBudget, 0);
    expect(result.originalCost, 0);
    expect(result.adjustedCost, 0);
    expect(result.savings, 0);
    expect(result.keptActivities, isEmpty);
    expect(result.removedActivities, isEmpty);
  });

  test('preserva advertencias y protegidas aunque no se alcance el límite', () {
    final json = simulationFixture(budget: 0)
      ..['dentro_del_presupuesto'] = false
      ..['advertencias'] = ['No alcanza para las actividades protegidas.'];
    final result = BudgetSimulation.fromJson(json);
    expect(result.withinBudget, isFalse);
    expect(result.keptActivities.single.protected, isTrue);
    expect(result.warnings.single, contains('protegidas'));
  });

  test('acepta costos gratuitos y decimales sin coerción ni redondeo', () {
    final free = SimulatedBudgetActivity.fromJson({
      'actividad_id': 'gratis',
      'nombre': 'Gratuita',
      'costo_estimado': 0,
      'protegida': false,
    });
    final fractional = SimulatedBudgetActivity.fromJson({
      'actividad_id': 'decimal',
      'nombre': 'Decimal',
      'costo_estimado': 12.345,
      'protegida': true,
    });
    expect(free.estimatedCost, 0);
    expect(fractional.estimatedCost, 12.345);
  });

  test('crea listas inmutables independientes del JSON original', () {
    final json = simulationFixture();
    final result = BudgetSimulation.fromJson(json);
    (json['actividades_conservadas'] as List).clear();
    (json['actividades_retiradas'] as List).clear();
    expect(result.keptActivities, hasLength(1));
    expect(result.removedActivities, hasLength(1));
    expect(() => result.keptActivities.clear(), throwsUnsupportedError);
    expect(() => result.removedActivities.clear(), throwsUnsupportedError);
    expect(() => result.suggestedActivities.clear(), throwsUnsupportedError);
    expect(() => result.warnings.add('Cambio'), throwsUnsupportedError);
  });

  for (final root in <Object?>[null, [], 'texto', 1]) {
    test('rechaza raíz no objeto: $root', () {
      expect(() => BudgetSimulation.fromJson(root), throwsFormatException);
    });
  }

  for (final field in simulationFixture().keys) {
    test('rechaza la ausencia de $field', () {
      final json = simulationFixture()..remove(field);
      expect(() => BudgetSimulation.fromJson(json), throwsFormatException);
    });
    test('rechaza null en $field', () {
      final json = simulationFixture()..[field] = null;
      expect(() => BudgetSimulation.fromJson(json), throwsFormatException);
    });
  }

  final wrongTypes = <String, Object>{
    'itinerario_id': 123,
    'simulacion': 'true',
    'presupuesto_maximo': '100',
    'costo_original': true,
    'costo_ajustado': '80',
    'ahorro': [],
    'dentro_del_presupuesto': 1,
    'transporte_incluido': 'false',
    'actividades_conservadas': {},
    'actividades_retiradas': 'lista',
    'actividades_sugeridas': false,
    'advertencias': [1],
    'mensaje': 12,
  };
  for (final entry in wrongTypes.entries) {
    test('rechaza tipo incorrecto de ${entry.key}', () {
      final json = simulationFixture()..[entry.key] = entry.value;
      expect(() => BudgetSimulation.fromJson(json), throwsFormatException);
    });
  }

  for (final field in [
    'presupuesto_maximo',
    'costo_original',
    'costo_ajustado',
    'ahorro',
  ]) {
    for (final invalid in [-1, double.nan, double.infinity]) {
      test('rechaza $field = $invalid', () {
        final json = simulationFixture()..[field] = invalid;
        expect(() => BudgetSimulation.fromJson(json), throwsFormatException);
      });
    }
  }

  test('rechaza cambiar los indicadores fijos del contrato', () {
    expect(
      () => BudgetSimulation.fromJson(
        simulationFixture()..['simulacion'] = false,
      ),
      throwsFormatException,
    );
    expect(
      () => BudgetSimulation.fromJson(
        simulationFixture()..['transporte_incluido'] = true,
      ),
      throwsFormatException,
    );
  });

  for (final list in [
    'actividades_conservadas',
    'actividades_retiradas',
    'actividades_sugeridas',
  ]) {
    test('rechaza elementos no objeto dentro de $list', () {
      final json = simulationFixture()..[list] = [null];
      expect(() => BudgetSimulation.fromJson(json), throwsFormatException);
    });
  }

  for (final field in [
    'actividad_id',
    'nombre',
    'costo_estimado',
    'protegida',
  ]) {
    test('rechaza actividad sin $field', () {
      final json = simulationFixture();
      (json['actividades_conservadas'] as List).single.remove(field);
      expect(() => BudgetSimulation.fromJson(json), throwsFormatException);
    });
  }

  for (final invalidCost in <Object?>[null, '', '0', false, -1, double.nan]) {
    test('rechaza costo de actividad inválido $invalidCost', () {
      final json = simulationFixture();
      (json['actividades_conservadas'] as List).single['costo_estimado'] =
          invalidCost;
      expect(() => BudgetSimulation.fromJson(json), throwsFormatException);
    });
  }

  test('rechaza protección no booleana, nombre vacío y motivo ausente', () {
    final wrongProtection = simulationFixture();
    (wrongProtection['actividades_conservadas'] as List).single['protegida'] =
        'true';
    expect(
      () => BudgetSimulation.fromJson(wrongProtection),
      throwsFormatException,
    );
    final emptyName = simulationFixture();
    (emptyName['actividades_conservadas'] as List).single['nombre'] = '  ';
    expect(() => BudgetSimulation.fromJson(emptyName), throwsFormatException);
    final noReason = simulationFixture();
    (noReason['actividades_retiradas'] as List).single.remove('motivo');
    expect(() => BudgetSimulation.fromJson(noReason), throwsFormatException);
  });
}
