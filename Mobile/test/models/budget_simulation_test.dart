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

  group('Fase 08.2 — alternativas comerciales en actividades_sugeridas', () {
    test('deserializa alternativa comercial completa, sumas monetarias y conversión a mapa', () {
      final result = BudgetSimulation.fromJson(
        simulationWithSubstitutionsFixture(budget: 100, suggestedCost: 20),
      );
      expect(result.hasSubstitutions, isTrue);
      expect(result.effectiveActivityCount, 2);
      expect(result.keptActivitiesCost, 80.0);
      expect(result.suggestedActivitiesCost, 20.0);
      expect(result.calculatedAdjustedCost, 100.0);
      expect(result.hasAdjustedCostDiscrepancy, isFalse);
      expect(result.adjustedCost, 100.0);
      expect(result.savings, 30.0);

      final suggested = result.suggestedActivities.single;
      expect(suggested.activityId, 'sugerencia-1');
      expect(suggested.replacesActivityId, 'dia-1-actividad-2');
      expect(suggested.experienceId, testSuggestedExperienceId);
      expect(suggested.commerceId, testSuggestedCommerceId);
      expect(suggested.name, 'Galería creativa');
      expect(suggested.description, contains('Experiencia comercial'));
      expect(suggested.category, 'Cultura');
      expect(suggested.estimatedCost, 20.0);
      expect(suggested.isFree, isFalse);
      expect(suggested.protected, isFalse);
      expect(suggested.day, 1);
      expect(suggested.location.latitude, 25.57381);
      expect(suggested.location.longitude, -103.49423);
      expect(suggested.location.municipality, 'Gómez Palacio');
      expect(suggested.location.address, contains('Boulevard Forjadores'));
      expect(suggested.location.placeName, 'Taller Luz del Desierto');
      expect(suggested.location.hasValidCoordinates, isTrue);

      final replaced = result.replacedActivityFor(suggested);
      expect(replaced, isNotNull);
      expect(replaced!.activityId, 'dia-1-actividad-2');
      expect(result.replacementFor(replaced), same(suggested));

      final mapped = suggested.toItineraryActivity();
      expect(mapped.id, 'sugerencia-1');
      expect(mapped.positionalId, isFalse);
      expect(mapped.commerceId, testSuggestedCommerceId);
      expect(mapped.experienceId, testSuggestedExperienceId);
      expect(mapped.day, 1);
      expect(mapped.cost, 20.0);
    });

    test('acepta experiencia sugerida gratuita y opcionales nulos sin romper', () {
      final json = simulationWithSubstitutionsFixture(suggestedCost: 0);
      final rawSuggested = (json['actividades_sugeridas'] as List).single as Map;
      rawSuggested['descripcion'] = null;
      rawSuggested['categoria'] = '  ';
      (rawSuggested['ubicacion'] as Map)
        ..['latitud'] = null
        ..['longitud'] = null
        ..['municipio'] = null
        ..['direccion'] = ''
        ..['nombre_lugar'] = null;

      final result = BudgetSimulation.fromJson(json);
      final suggested = result.suggestedActivities.single;
      expect(suggested.isFree, isTrue);
      expect(suggested.estimatedCost, 0.0);
      expect(suggested.description, isNull);
      expect(suggested.category, isNull);
      expect(suggested.location.hasValidCoordinates, isFalse);
      expect(suggested.location.address, isNull);
      expect(result.calculatedAdjustedCost, 80.0);
      expect(result.hasAdjustedCostDiscrepancy, isFalse);
    });

    test('detecta discrepancia si el costo ajustado duplica una actividad sustituida', () {
      final json = simulationWithSubstitutionsFixture(suggestedCost: 20)
        ..['costo_ajustado'] = 150;
      final result = BudgetSimulation.fromJson(json);
      expect(result.calculatedAdjustedCost, 100.0);
      expect(result.hasAdjustedCostDiscrepancy, isTrue);
    });

    for (final field in [
      'actividad_id',
      'reemplaza_actividad_id',
      'experiencia_id',
      'comercio_id',
      'nombre',
      'costo_estimado',
      'protegida',
      'dia',
      'ubicacion',
    ]) {
      test('rechaza actividad sugerida sin $field', () {
        final json = simulationWithSubstitutionsFixture();
        ((json['actividades_sugeridas'] as List).single as Map).remove(field);
        expect(() => BudgetSimulation.fromJson(json), throwsFormatException);
      });
    }

    test('rechaza UUID inválido, día inválido o ubicación malformada en sugerida', () {
      final badCommerce = simulationWithSubstitutionsFixture();
      ((badCommerce['actividades_sugeridas'] as List).single as Map)['comercio_id'] =
          'no-uuid';
      expect(() => BudgetSimulation.fromJson(badCommerce), throwsFormatException);

      final badExp = simulationWithSubstitutionsFixture();
      ((badExp['actividades_sugeridas'] as List).single as Map)['experiencia_id'] =
          '123';
      expect(() => BudgetSimulation.fromJson(badExp), throwsFormatException);

      for (final invalidDay in <Object?>[0, -1, 1.5, '1', null]) {
        final badDay = simulationWithSubstitutionsFixture();
        ((badDay['actividades_sugeridas'] as List).single as Map)['dia'] =
            invalidDay;
        expect(() => BudgetSimulation.fromJson(badDay), throwsFormatException);
      }

      final badLat = simulationWithSubstitutionsFixture();
      (((badLat['actividades_sugeridas'] as List).single as Map)['ubicacion']
          as Map)['latitud'] = '25.5';
      expect(() => BudgetSimulation.fromJson(badLat), throwsFormatException);
    });

    test('rechaza integridad inválida de sustituciones', () {
      final missingRemoved = simulationWithSubstitutionsFixture();
      ((missingRemoved['actividades_sugeridas'] as List).single
          as Map)['reemplaza_actividad_id'] = 'inexistente';
      expect(
        () => BudgetSimulation.fromJson(missingRemoved),
        throwsFormatException,
      );

      final replacesKept = simulationWithSubstitutionsFixture();
      ((replacesKept['actividades_sugeridas'] as List).single
          as Map)['reemplaza_actividad_id'] = 'dia-1-actividad-1';
      expect(
        () => BudgetSimulation.fromJson(replacesKept),
        throwsFormatException,
      );

      final replacesProtected = simulationWithSubstitutionsFixture();
      ((replacesProtected['actividades_retiradas'] as List).single
          as Map)['protegida'] = true;
      expect(
        () => BudgetSimulation.fromJson(replacesProtected),
        throwsFormatException,
      );

      final collidingId = simulationWithSubstitutionsFixture();
      ((collidingId['actividades_sugeridas'] as List).single
          as Map)['actividad_id'] = 'dia-1-actividad-1';
      expect(
        () => BudgetSimulation.fromJson(collidingId),
        throwsFormatException,
      );

      final duplicateReplacement = simulationWithSubstitutionsFixture();
      (duplicateReplacement['actividades_sugeridas'] as List).add(
        suggestedActivityFixture(
          activityId: 'sugerencia-2',
          replacesActivityId: 'dia-1-actividad-2',
        ),
      );
      expect(
        () => BudgetSimulation.fromJson(duplicateReplacement),
        throwsFormatException,
      );
    });

    test(
      'regresión C68: admite IDs textuales cuando una sugerencia sustituye a "dia-1-actividad-1"',
      () {
        final json = {
          'itinerario_id': testItineraryId,
          'simulacion': true,
          'presupuesto_maximo': 120,
          'costo_original': 200,
          'costo_ajustado': 100,
          'ahorro': 100,
          'dentro_del_presupuesto': true,
          'transporte_incluido': false,
          'actividades_conservadas': [
            <String, dynamic>{
              'actividad_id': 'dia-1-actividad-2',
              'nombre': 'Recorrido conservado',
              'costo_estimado': 80,
              'protegida': true,
            },
          ],
          'actividades_retiradas': [
            <String, dynamic>{
              'actividad_id': 'dia-1-actividad-1',
              'nombre': 'Actividad original C68',
              'costo_estimado': 120,
              'protegida': false,
              'motivo': 'Sustituida por alternativa económica',
            },
          ],
          'actividades_sugeridas': [
            suggestedActivityFixture(
              activityId: 'sustitucion-dia-1-actividad-1',
              replacesActivityId: 'dia-1-actividad-1',
              estimatedCost: 20,
            ),
          ],
          'advertencias': <String>[],
          'mensaje': 'Simulación generada; el itinerario original no fue modificado',
        };

        final result = BudgetSimulation.fromJson(json);
        final suggested = result.suggestedActivities.single;
        expect(suggested.activityId, 'sustitucion-dia-1-actividad-1');
        expect(suggested.replacesActivityId, 'dia-1-actividad-1');
        expect(suggested.experienceId, testSuggestedExperienceId);
        expect(suggested.commerceId, testSuggestedCommerceId);
        expect(
          result.replacedActivityFor(suggested)?.activityId,
          'dia-1-actividad-1',
        );
        expect(result.calculatedAdjustedCost, 100.0);
        expect(result.hasAdjustedCostDiscrepancy, isFalse);
      },
    );
  });
}
