import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/user_itinerary.dart';

import '../fixtures/map_itinerary_fixture.dart';

void main() {
  test('conserva siete actividades sin coordenadas y no muta el JSON', () {
    final json = mapItineraryFixture();
    final source = UserItinerary.fromJson(json);
    expect(source.originalActivities, hasLength(7));
    expect(
      source.originalActivities.every((item) => !item.hasValidCoordinates),
      isTrue,
    );
    expect(source.originalActivities.first.placeName, 'Lugar sintético 1');
    expect(source.originalActivities.last.address, 'Referencia sintética 7');
    rawMapActivities(json).first['nombre'] = 'Cambiado después';
    expect(source.originalActivities.first.name, 'Actividad sintética 1');
    expect(() => source.originalActivities.clear(), throwsUnsupportedError);
  });

  for (final location in [null, false, 'texto', <String, dynamic>{}]) {
    test(
      'ubicación opcional/malformada $location no invalida el optimizador',
      () {
        final json = mapItineraryFixture(count: 1);
        rawMapActivities(json).first['ubicacion'] = location;
        final source = UserItinerary.fromJson(json);
        expect(source.canRequestSimulation, isTrue);
        expect(source.originalActivities.single.hasValidCoordinates, isFalse);
      },
    );
  }

  for (final pair in <List<Object?>>[
    [25, -103],
    [-90, -180],
    [90, 180],
    [90.1, 0],
    [0, -180.1],
    [null, -103],
    [25, null],
    ['25', -103],
    [25, '-103'],
    [double.nan, 0],
    [0, double.infinity],
    [double.negativeInfinity, 0],
  ]) {
    test('valida coordenadas sintéticas $pair sin inventar valores', () {
      final json = mapItineraryFixture(count: 1);
      final location = rawMapActivities(json).first['ubicacion'] as Map;
      location['latitud'] = pair[0];
      location['longitud'] = pair[1];
      final item = UserItinerary.fromJson(json).originalActivities.single;
      final valid =
          pair[0] is num &&
          pair[1] is num &&
          (pair[0] as num).isFinite &&
          (pair[1] as num).isFinite &&
          (pair[0] as num).abs() <= 90 &&
          (pair[1] as num).abs() <= 180;
      expect(item.hasValidCoordinates, valid);
    });
  }

  test(
    'prioridad exacta del Backend: vacío cae a posición, no al id alterno',
    () {
      final json = mapItineraryFixture(count: 3);
      final raw = rawMapActivities(json);
      raw[0].addAll({'actividad_id': ' fijo ', 'id': 'ignorado'});
      raw[1]['id'] = ' alterno ';
      raw[2].addAll({'actividad_id': ' ', 'id': 'no-usar'});
      expect(UserItinerary.fromJson(json).originalActivities.map((a) => a.id), [
        'fijo',
        'alterno',
        'dia-1-actividad-3',
      ]);
    },
  );

  test(
    'respaldo de día utiliza cantidad de actividades previas, no índice de día',
    () {
      final json = mapItineraryFixture(count: 2);
      final days = (json['itinerario_generado'] as Map)['dias'] as List;
      days.first.remove('dia');
      days.add({
        'actividades': [
          {'nombre': 'Otra', 'costo_estimado': 0},
        ],
      });
      expect(UserItinerary.fromJson(json).originalActivities.map((a) => a.id), [
        'dia-1-actividad-1',
        'dia-1-actividad-2',
        'dia-3-actividad-1',
      ]);
    },
  );

  test('IDs duplicados conservan el rechazo de compatibilidad existente', () {
    final json = mapItineraryFixture(count: 2, explicitIds: true);
    rawMapActivities(json).last['actividad_id'] = 'fixture-1';
    final source = UserItinerary.fromJson(json);
    expect(source.canRequestSimulation, isFalse);
    expect(source.originalActivities, isEmpty);
  });
}
