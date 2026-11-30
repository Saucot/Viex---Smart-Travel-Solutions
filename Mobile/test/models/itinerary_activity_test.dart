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

  test(
    'deserializa experiencia_id y comercio_id válidos y conserva coordenadas comerciales sin romper históricos',
    () {
      const experienceId = '11111111-1111-4111-8111-111111111111';
      const commerceId = '22222222-2222-4222-8222-222222222222';
      final json = mapItineraryFixture(count: 3, coordinates: true);
      final raw = rawMapActivities(json);
      // Actividad nueva con UUIDs comerciales válidos.
      raw[0]['experiencia_id'] = ' $experienceId ';
      raw[0]['comercio_id'] = commerceId;
      // Actividad histórica sin campos comerciales.
      // raw[1] no define experiencia_id ni comercio_id.
      // Actividad con valores malformados que degradan a null sin invalidar.
      raw[2]['experiencia_id'] = 'no-es-uuid';
      raw[2]['comercio_id'] = 12345;

      final source = UserItinerary.fromJson(json);
      expect(source.canRequestSimulation, isTrue);
      expect(source.originalActivities, hasLength(3));

      expect(source.originalActivities[0].experienceId, experienceId);
      expect(source.originalActivities[0].commerceId, commerceId);
      expect(source.originalActivities[0].hasValidCoordinates, isTrue);
      expect(source.originalActivities[0].latitude, 25.0);
      expect(source.originalActivities[0].longitude, -103.0);

      expect(source.originalActivities[1].experienceId, isNull);
      expect(source.originalActivities[1].commerceId, isNull);

      expect(source.originalActivities[2].experienceId, isNull);
      expect(source.originalActivities[2].commerceId, isNull);
    },
  );

  test(
    'deserializa el JSON real de C68 con coordenadas comerciales gratuitas y municipio',
    () {
      final itinerary = UserItinerary.fromJson(c68ItineraryRowFixture());
      expect(itinerary.destination, 'Comarca Lagunera');
      expect(itinerary.budget, 0);
      expect(itinerary.persistedEstimatedCost, 0.0);
      expect(itinerary.canViewOriginal, isTrue);
      expect(itinerary.canRequestSimulation, isTrue);
      expect(itinerary.originalActivities, hasLength(1));

      final activity = itinerary.originalActivities.single;
      expect(activity.id, 'dia-1-actividad-1');
      expect(activity.positionalId, isFalse);
      expect(activity.name, 'Galería creativa');
      expect(activity.category, 'Cultura');
      expect(activity.cost, 0.0);
      expect(
        activity.description,
        '[DEMO VIEX] Recorrido por una exposición artística demostrativa.',
      );
      expect(activity.experienceId, c68ExperienceId);
      expect(activity.commerceId, c68CommerceId);
      expect(activity.placeName, 'Taller Luz del Desierto');
      expect(
        activity.address,
        'Referencia: Boulevard Forjadores, S/N, Brittingham, 35030, Gómez Palacio, Durango, México',
      );
      expect(activity.municipality, 'Gómez Palacio');
      expect(activity.latitude, c68Latitude);
      expect(activity.longitude, c68Longitude);
      expect(activity.hasValidCoordinates, isTrue);
      expect(activity.hasNonZeroCoordinates, isTrue);
      expect(activity.hasCommercialIdentifiers, isTrue);
    },
  );
}
