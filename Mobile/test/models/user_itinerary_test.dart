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

  test(
    'estado desconocido o fecha ausente no excluyen contenido compatible',
    () {
      final json = itineraryFixture()
        ..['estado'] = 'estado-del-servidor'
        ..['generado_at'] = null;
      expect(UserItinerary.fromJson(json).canRequestSimulation, isTrue);
    },
  );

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
}
