import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/mission_location_requirement.dart';
import 'package:viex/models/tourist_mission.dart';
import 'package:viex/services/mission_location_verifier.dart';

import '../fixtures/mission_proximity_fixture.dart';

void main() {
  MissionLocationRequirement build({
    double latitude = 0,
    double longitude = 0,
    double radius = 20,
    double accuracy = 10,
    Duration maxAge = const Duration(seconds: 30),
  }) => MissionLocationRequirement(
    latitude: latitude,
    longitude: longitude,
    radiusMeters: radius,
    maxHorizontalAccuracyMeters: accuracy,
    maxAge: maxAge,
    requirePreciseLocation: true,
    isSynthetic: true,
  );
  test('configuración explícita e inmutable, sin valores de lugar real', () {
    final value = build(
      radius: 45,
      accuracy: 7,
      maxAge: const Duration(seconds: 9),
    );
    expect(value.radiusMeters, 45);
    expect(value.maxHorizontalAccuracyMeters, 7);
    expect(value.maxAge, const Duration(seconds: 9));
    expect(value.isSynthetic, isTrue);
    expect(value.requirePreciseLocation, isTrue);
  });
  for (final value in [double.nan, double.infinity, -91.0, 91.0]) {
    test('rechaza latitud de objetivo inválida $value', () {
      expect(() => build(latitude: value), throwsArgumentError);
    });
  }
  for (final value in [double.nan, double.infinity, -181.0, 181.0]) {
    test('rechaza longitud de objetivo inválida $value', () {
      expect(() => build(longitude: value), throwsArgumentError);
    });
  }
  for (final value in [double.nan, double.infinity, -1.0, 0.0]) {
    test('rechaza radio inválido $value', () {
      expect(() => build(radius: value), throwsArgumentError);
    });
  }
  for (final value in [double.nan, double.infinity, -1.0]) {
    test('rechaza umbral de precisión inválido $value', () {
      expect(() => build(accuracy: value), throwsArgumentError);
    });
  }
  test('permite umbral de cero, pero no antigüedad nula o negativa', () {
    expect(build(accuracy: 0).maxHorizontalAccuracyMeters, 0);
    expect(() => build(maxAge: Duration.zero), throwsArgumentError);
    expect(
      () => build(maxAge: const Duration(seconds: -1)),
      throwsArgumentError,
    );
  });
  test('catálogo anterior sigue sin coordenadas ni radio inventados', () {
    expect(
      demoTouristMissions.every((m) => m.locationRequirement == null),
      isTrue,
    );
  });
  test('objetivo sintético no puede presentarse como misión real', () {
    final demo = syntheticMission();
    expect(
      () => TouristMission(
        id: 'real',
        title: 'Título',
        description: 'Descripción',
        isDemo: false,
        riddle: demo.riddle,
        locationRequirement: demo.locationRequirement,
      ),
      throwsArgumentError,
    );
  });
  test('medidas del resultado deben ser finitas y no negativas', () {
    for (final invalid in [double.nan, double.infinity, -1.0]) {
      expect(
        () => MissionLocationVerification(
          missionId: 'id',
          status: MissionLocationStatus.uncertain,
          distanceMeters: invalid,
        ),
        throwsArgumentError,
      );
      expect(
        () => MissionLocationVerification(
          missionId: 'id',
          status: MissionLocationStatus.uncertain,
          horizontalAccuracyMeters: invalid,
        ),
        throwsArgumentError,
      );
    }
  });
}
