import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/user_itinerary.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

void main() {
  test(
    'interpreta únicamente el resumen confirmado y separa propietario de Auth',
    () {
      final itinerary = UserItinerary.fromJson(itineraryFixture());
      expect(itinerary.id, ownItineraryId);
      expect(itinerary.ownerProfileId, testProfileId);
      expect(itinerary.ownerProfileId, isNot(testAuthId));
      expect(itinerary.name, 'Viaje de prueba');
      expect(itinerary.destination, 'Destino de prueba');
      expect(itinerary.budget, 100.5);
      expect(itinerary.state, 'generado');
      expect(itinerary.generatedAt, DateTime.utc(2026, 10, 23, 12));
      expect(itinerary.canRequestSimulation, isTrue);
    },
  );

  test('respeta columnas nullable y no deduce contenido a partir de estado o fecha', () {
    final json = itineraryFixture(generated: false)
      ..['presupuesto'] = null
      ..['estado'] = null
      ..['generado_at'] = null;
    final itinerary = UserItinerary.fromJson(json);
    expect(itinerary.budget, isNull);
    expect(itinerary.state, isNull);
    expect(itinerary.generatedAt, isNull);
    expect(itinerary.generatedContentStatus, GeneratedContentStatus.missing);
    expect(itinerary.canRequestSimulation, isFalse);
  });

  test('una generación confirmada conserva su compatibilidad sin fecha de generación', () {
    final trip = UserItinerary.fromJson(
      itineraryFixture()..['generado_at'] = null,
    );
    expect(trip.generatedContentStatus, GeneratedContentStatus.compatible);
    expect(trip.canRequestSimulation, isTrue);
  });

  for (final state in ['estado-del-servidor', null]) {
    test(
      'estado $state permite consulta histórica y exige confirmación para simular',
      () {
        final valid = itineraryFixture()['itinerario_generado'];
        for (final (content, readable, parserStatus) in [
          (null, false, GeneratedContentStatus.missing),
          ({'dias': 'inválido'}, false, GeneratedContentStatus.incompatible),
          (
            {
              'dias': [
                {
                  'dia': 1,
                  'actividades': [
                    {'nombre': 'Actividad histórica'},
                  ],
                },
              ],
            },
            true,
            GeneratedContentStatus.incompatible,
          ),
          (valid, true, GeneratedContentStatus.compatible),
        ]) {
          final trip = UserItinerary.fromJson(
            itineraryFixture()
              ..['estado'] = state
              ..['generado_at'] = null
              ..['itinerario_generado'] = content,
          );
          expect(trip.canViewOriginal, isTrue);
          expect(trip.hasReadableAgenda, readable);
          expect(trip.generatedContentStatus, parserStatus);
          expect(trip.canRequestSimulation, isFalse);
        }
      },
    );
  }

  for (final key in [
    'id',
    'usuario_id',
    'nombre',
    'destino',
    'presupuesto',
    'estado',
    'generado_at',
    'itinerario_generado',
  ]) {
    test('rechaza columna $key ausente sin revelar el JSON', () {
      final json = itineraryFixture()
        ..remove(key)
        ..['secret'] = 'test-only-secret';
      expect(
        () => UserItinerary.fromJson(json),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString(),
            'sin datos',
            isNot(contains('test-only-secret')),
          ),
        ),
      );
    });
  }

  test('rechaza tipos de resumen incompatibles', () {
    for (final entry in <String, Object?>{
      'id': 'invalid',
      'usuario_id': testAuthId.substring(0, 5),
      'nombre': null,
      'destino': 3,
      'presupuesto': -1,
      'estado': false,
      'generado_at': 'invalid-date',
    }.entries) {
      expect(
        () => UserItinerary.fromJson(
          itineraryFixture()..[entry.key] = entry.value,
        ),
        throwsFormatException,
      );
    }
    for (final value in ['100', double.nan, double.infinity]) {
      expect(
        () =>
            UserItinerary.fromJson(itineraryFixture()..['presupuesto'] = value),
        throwsFormatException,
      );
    }
  });

  test('clasifica jsonb vacío o malformado sin confundirlo con un resumen inválido', () {
    for (final generated in [
      false,
      'texto',
      [],
      {},
      {'dias': []},
      {
        'dias': [
          {'actividades': []},
        ],
      },
      {
        'dias': [
          {
            'actividades': [{}],
          },
        ],
      },
      {
        'dias': [
          {
            'actividades': [
              {'nombre': ' ', 'costo_estimado': 0},
            ],
          },
        ],
      },
    ]) {
      final itinerary = UserItinerary.fromJson(
        itineraryFixture()..['itinerario_generado'] = generated,
      );
      expect(
        itinerary.generatedContentStatus,
        GeneratedContentStatus.incompatible,
      );
    }
  });

  test(
    'acepta costo gratuito y cadena numérica, rechaza costo ausente o inválido',
    () {
      for (final value in [0, 10.5, '25.50', null, '', -1, 'NaN', true]) {
        final json = itineraryFixture();
        final generated = json['itinerario_generado'] as Map;
        final activity =
            (generated['dias'] as List).first['actividades'][0] as Map;
        activity['costo_estimado'] = value;
        expect(
          UserItinerary.fromJson(json).canRequestSimulation,
          value == 0 || value == 10.5 || value == '25.50',
        );
      }
    },
  );

  test('IDs repetidos y días malformados no se marcan como compatibles', () {
    final json = itineraryFixture()
      ..['itinerario_generado'] = {
        'dias': [
          {
            'actividades': [
              {'actividad_id': 'repetido', 'nombre': 'A', 'costo_estimado': 0},
              {'actividad_id': 'repetido', 'nombre': 'B', 'costo_estimado': 1},
            ],
          },
        ],
      };
    expect(UserItinerary.fromJson(json).canRequestSimulation, isFalse);
    json['itinerario_generado'] = {
      'dias': [null],
    };
    expect(UserItinerary.fromJson(json).canRequestSimulation, isFalse);
  });

  test('días históricos conservan bloques vacíos y fechas inequívocas', () {
    final trip = UserItinerary.fromJson(
      itineraryFixture()
        ..['fecha_inicio'] = '2026-03-07'
        ..['fecha_fin'] = '2026-03-10'
        ..['itinerario_generado'] = {
          'dias': [
            {
              'dia': 3,
              'actividades': [
                {'nombre': 'Actividad sin importe'},
              ],
            },
            {'dia': 2, 'actividades': []},
            {
              'dia': 2,
              'actividades': [
                {'nombre': 'Otra actividad', 'costo_estimado': 0},
              ],
            },
            {'actividades': []},
            {'dia': 8, 'actividades': []},
          ],
        },
    );
    expect(trip.durationDays, 4);
    expect(trip.agendaDays.length, 5);
    expect(trip.hasIrregularDays, isTrue);
    expect(trip.agendaActivityCount, 2);
    expect(trip.dateForDay(trip.agendaDays.first), DateTime.utc(2026, 3, 9));
    expect(trip.agendaDays.skip(1).map(trip.dateForDay), everyElement(isNull));
    expect(trip.agendaDays.first.activities.single.cost, isNull);
    expect(trip.agendaDays[2].activities.single.cost, 0);
    expect(trip.estimatedCost, isNull);
    expect(trip.canRequestSimulation, isFalse);
  });

  test('el resumen usa el total persistido y señala la diferencia sin modificar la agenda', () {
    final generated = Map<String, dynamic>.from(
      itineraryFixture()['itinerario_generado'] as Map,
    );
    generated['costo_total_estimado'] = 27.35;
    final trip = UserItinerary.fromJson(
      itineraryFixture()..['itinerario_generado'] = generated,
    );
    expect(trip.estimatedCost, 27.35);
    expect(trip.activityCostTotal, 0);
    expect(trip.hasEstimateDiscrepancy, isTrue);
    expect(trip.originalActivities.single.cost, 0);
    generated['costo_total_estimado'] = double.infinity;
    final legacy = UserItinerary.fromJson(
      itineraryFixture()..['itinerario_generado'] = generated,
    );
    expect(legacy.estimatedCost, 0);
    expect(legacy.hasEstimateDiscrepancy, isFalse);
  });

  test(
    'clasifica una agenda vacía por separado de contenido no interpretable',
    () {
      final empty = UserItinerary.fromJson(
        itineraryFixture()..['itinerario_generado'] = {'dias': []},
      );
      final invalid = UserItinerary.fromJson(
        itineraryFixture()..['itinerario_generado'] = {'dias': 'inválido'},
      );
      expect(empty.hasReadableAgenda, isTrue);
      expect(empty.agendaActivityCount, 0);
      expect(empty.estimatedCost, isNull);
      expect(invalid.hasReadableAgenda, isFalse);
      expect(invalid.canRequestSimulation, isFalse);
    },
  );
}
