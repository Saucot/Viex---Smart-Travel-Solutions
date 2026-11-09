import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/gps_controller.dart';
import 'package:viex/controllers/mission_controller.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/tourist_mission.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/services/gps_mission_location_verifier.dart';
import 'package:viex/services/mission_location_verifier.dart';

import '../fixtures/device_location_fixture.dart';
import '../fixtures/mission_proximity_fixture.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FakeDeviceLocationService service;
  late GpsController gps;
  late GpsMissionLocationVerifier verifier;
  setUp(() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    service = FakeDeviceLocationService()..result = syntheticReading();
    gps = GpsController(service);
    verifier = GpsMissionLocationVerifier(
      gpsController: gps,
      now: () => proximityTestNow,
    );
  });
  tearDown(() {
    verifier.dispose();
    gps.dispose();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  test('crear y configurar no inicia GPS; objetivo ausente tampoco', () async {
    expect(service.reads, 0);
    final result = await verifier.verify(demoTouristMissions.first);
    expect(result.status, MissionLocationStatus.unavailable);
    expect(result.issue, MissionLocationIssue.notConfigured);
    expect(service.reads, 0);
  });
  test(
    'dentro: incluye distancia y precisión y elimina lectura del controlador',
    () async {
      service.result = syntheticReading(longitude: 0.0001);
      final result = await verifier.verify(syntheticMission());
      expect(result.status, MissionLocationStatus.verified);
      expect(result.distanceMeters, closeTo(11.131949, 0.00001));
      expect(result.horizontalAccuracyMeters, 5);
      expect(service.reads, 1);
      expect(service.requestedTimeout, const Duration(seconds: 20));
      expect(gps.location, isNull);
    },
  );
  test(
    'fuera: disco completo de incertidumbre queda fuera del radio',
    () async {
      service.result = syntheticReading(longitude: 0.001);
      final result = await verifier.verify(syntheticMission());
      expect(result.status, MissionLocationStatus.rejected);
      expect(result.issue, MissionLocationIssue.outsideRange);
      expect(result.distanceMeters, closeTo(111.3194908, 0.00001));
    },
  );
  test('cálculo geográfico devuelve metros y no grados', () async {
    service.result = syntheticReading(longitude: 1);
    final result = await verifier.verify(syntheticMission());
    expect(result.distanceMeters, closeTo(111319.490793, 0.001));
  });
  test(
    'igualdad exacta distancia más precisión igual al radio valida',
    () async {
      service.result = syntheticReading(accuracy: 20);
      final result = await verifier.verify(
        syntheticMission(radius: 20, maxAccuracy: 20),
      );
      expect(result.status, MissionLocationStatus.verified);
    },
  );
  for (final longitude in [0.00015, 0.0002]) {
    test('solapamiento incierto con centro en $longitude no valida', () async {
      service.result = syntheticReading(longitude: longitude);
      final result = await verifier.verify(syntheticMission());
      expect(result.status, MissionLocationStatus.uncertain);
      expect(result.issue, MissionLocationIssue.boundaryOverlap);
    });
  }
  test('precisión insuficiente no se presenta como fuera del rango', () async {
    service.result = syntheticReading(accuracy: 11);
    final result = await verifier.verify(syntheticMission());
    expect(result.status, MissionLocationStatus.uncertain);
    expect(result.issue, MissionLocationIssue.insufficientAccuracy);
  });
  test('rechaza precisión horizontal ausente', () async {
    service.result = syntheticReading(accuracy: null);
    expect(
      (await verifier.verify(syntheticMission())).issue,
      MissionLocationIssue.missingAccuracy,
    );
  });
  test('rechaza permiso aproximado cuando exige preciso', () async {
    service.result = syntheticReading(
      access: DeviceLocationAccuracy.approximate,
    );
    expect(
      (await verifier.verify(syntheticMission())).issue,
      MissionLocationIssue.precisePermissionRequired,
    );
  });
  test(
    'política explícita puede aceptar acceso aproximado con las demás reglas',
    () async {
      service.result = syntheticReading(
        access: DeviceLocationAccuracy.approximate,
      );
      expect(
        (await verifier.verify(syntheticMission(requirePrecise: false))).status,
        MissionLocationStatus.verified,
      );
    },
  );
  test('una lectura aproximada nueva dentro del radio no desbloquea', () async {
    final provider = FakeLocationProvider()
      ..accuracy = LocationAccuracyStatus.reduced
      ..position = positionFixture(
        latitude: 0,
        longitude: 0,
        accuracy: 5,
        timestamp: proximityTestNow,
      );
    final realGps = GpsController(
      GeolocatorDeviceLocationService(
        provider: provider,
        now: () => proximityTestNow,
      ),
    );
    final realVerifier = GpsMissionLocationVerifier(
      gpsController: realGps,
      now: () => proximityTestNow,
    );
    final mission = syntheticMission();
    final controller = MissionController(
      missions: [mission],
      locationVerifier: realVerifier,
    );
    addTearDown(() {
      controller.dispose();
      realVerifier.dispose();
      realGps.dispose();
    });

    expect(controller.selectMission(mission.id), isTrue);
    await controller.verifyLocation();

    expect(provider.streamCalls, 1);
    expect(controller.verificationStatus, MissionLocationStatus.uncertain);
    expect(
      controller.verification?.issue,
      MissionLocationIssue.precisePermissionRequired,
    );
    expect(controller.stage, MissionStage.awaitingLocation);
    expect(controller.canAnswer, isFalse);
    expect(controller.unlockedRiddle, isNull);
  });
  test('antigüedad exacta máxima es válida', () async {
    service.result = syntheticReading(
      timestamp: proximityTestNow.subtract(const Duration(seconds: 30)),
    );
    expect(
      (await verifier.verify(syntheticMission())).status,
      MissionLocationStatus.verified,
    );
  });
  test('lectura más antigua que el máximo no valida', () async {
    service.result = syntheticReading(
      timestamp: proximityTestNow.subtract(
        const Duration(seconds: 30, microseconds: 1),
      ),
    );
    expect(
      (await verifier.verify(syntheticMission())).issue,
      MissionLocationIssue.staleReading,
    );
  });
  test('lectura en el futuro no valida', () async {
    service.result = syntheticReading(
      timestamp: proximityTestNow.add(const Duration(microseconds: 1)),
    );
    expect(
      (await verifier.verify(syntheticMission())).issue,
      MissionLocationIssue.futureReading,
    );
  });
  test(
    'radio, precisión y antigüedad cambian solo por configuración',
    () async {
      service.result = syntheticReading(accuracy: 8);
      expect(
        (await verifier.verify(syntheticMission(radius: 5))).status,
        MissionLocationStatus.uncertain,
      );
      expect(
        (await verifier.verify(syntheticMission(radius: 15))).status,
        MissionLocationStatus.verified,
      );
      expect(
        (await verifier.verify(syntheticMission(maxAccuracy: 7))).issue,
        MissionLocationIssue.insufficientAccuracy,
      );
      service.result = syntheticReading(
        timestamp: proximityTestNow.subtract(const Duration(seconds: 3)),
      );
      expect(
        (await verifier.verify(
          syntheticMission(maxAge: const Duration(seconds: 2)),
        )).issue,
        MissionLocationIssue.staleReading,
      );
    },
  );
  for (final failure in DeviceLocationFailure.values) {
    test('error GPS $failure queda distinguido sin exponer detalles', () async {
      service.error = DeviceLocationException(failure);
      final result = await verifier.verify(syntheticMission());
      expect(result.status, MissionLocationStatus.locationError);
      expect(result.locationFailure, failure);
      expect(result.distanceMeters, isNull);
    });
  }
  test(
    'no acepta reusar una lectura previa ni solicita dos simultáneamente',
    () async {
      service.pending = Completer<DeviceLocation>();
      final pending = verifier.verify(syntheticMission());
      final busy = await verifier.verify(syntheticMission());
      expect(busy.locationFailure, DeviceLocationFailure.busy);
      expect(service.reads, 1);
      service.pending!.complete(syntheticReading());
      expect((await pending).status, MissionLocationStatus.verified);
      expect(gps.location, isNull);
    },
  );
  test('app en segundo plano no inicia una lectura', () async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final result = await verifier.verify(syntheticMission());
    expect(result.locationFailure, DeviceLocationFailure.cancelled);
    expect(service.reads, 0);
  });
  test(
    'salir y volver de segundo plano invalida la muestra pendiente',
    () async {
      service.pending = Completer<DeviceLocation>();
      final pending = verifier.verify(syntheticMission());
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      service.pending!.complete(syntheticReading());
      final result = await pending;
      expect(result.status, MissionLocationStatus.locationError);
      expect(result.locationFailure, DeviceLocationFailure.cancelled);
      expect(gps.location, isNull);
    },
  );
  test('dispose cancela y descarta respuesta del proveedor', () async {
    service.pending = Completer<DeviceLocation>();
    final pending = verifier.verify(syntheticMission());
    verifier.dispose();
    service.pending!.complete(syntheticReading());
    expect((await pending).locationFailure, DeviceLocationFailure.cancelled);
  });

  test('centro exactamente en el radio con precisión cero valida', () async {
    final distance = Geolocator.distanceBetween(0, 0.001, 0, 0);
    service.result = syntheticReading(longitude: 0.001, accuracy: 0);
    final result = await verifier.verify(
      syntheticMission(radius: distance, maxAccuracy: 0),
    );
    expect(result.status, MissionLocationStatus.verified);
  });
  test(
    'disco de incertidumbre que solo toca el borde sigue siendo incierto',
    () async {
      final distance = Geolocator.distanceBetween(0, 0.001, 0, 0);
      service.result = syntheticReading(longitude: 0.001, accuracy: 5);
      final result = await verifier.verify(
        syntheticMission(radius: distance - 5),
      );
      expect(result.status, MissionLocationStatus.uncertain);
      expect(result.issue, MissionLocationIssue.boundaryOverlap);
    },
  );
  group('pipeline S6-01 con proveedor nativo simulado', () {
    late FakeLocationProvider provider;
    late GpsController nativeGps;
    late GpsMissionLocationVerifier nativeVerifier;
    setUp(() {
      provider = FakeLocationProvider()
        ..position = positionFixture(
          latitude: 0,
          longitude: 0,
          timestamp: proximityTestNow,
        );
      nativeGps = GpsController(
        GeolocatorDeviceLocationService(
          provider: provider,
          now: () => proximityTestNow,
        ),
        timeout: const Duration(milliseconds: 30),
      );
      nativeVerifier = GpsMissionLocationVerifier(
        gpsController: nativeGps,
        now: () => proximityTestNow,
      );
    });
    tearDown(() {
      nativeVerifier.dispose();
      nativeGps.dispose();
    });
    test('permisos y lectura se delegan en el servicio existente', () async {
      final result = await nativeVerifier.verify(syntheticMission());
      expect(result.status, MissionLocationStatus.verified);
      expect(provider.streamCalls, 1);
      expect(provider.cancellations, 1);
    });
    test('coordenada inválida produce error de lectura', () async {
      provider.position = positionFixture(
        latitude: 95,
        timestamp: proximityTestNow,
      );
      expect(
        (await nativeVerifier.verify(syntheticMission())).locationFailure,
        DeviceLocationFailure.invalidReading,
      );
    });
    test('precisión inválida produce error de lectura', () async {
      provider.position = positionFixture(
        accuracy: double.nan,
        timestamp: proximityTestNow,
      );
      expect(
        (await nativeVerifier.verify(syntheticMission())).locationFailure,
        DeviceLocationFailure.invalidReading,
      );
    });
    test(
      'ausencia de lectura termina en timeout y cancela la fuente',
      () async {
        provider.position = null;
        expect(
          (await nativeVerifier.verify(syntheticMission())).locationFailure,
          DeviceLocationFailure.timeout,
        );
        expect(provider.cancellations, 1);
      },
    );
    test('GPS desactivado se detecta antes de solicitar permisos', () async {
      provider.enabled = false;
      expect(
        (await nativeVerifier.verify(syntheticMission())).locationFailure,
        DeviceLocationFailure.serviceDisabled,
      );
      expect(provider.permissionRequests, 0);
      expect(provider.streamCalls, 0);
    });
  });
  test(
    'la limpieza normal conserva vigencia y permite la siguiente solicitud',
    () async {
      final first = await verifier.verify(syntheticMission());
      expect(first.status, MissionLocationStatus.verified);
      expect(first.isCurrent, isTrue);
      expect(gps.location, isNull);
      final second = await verifier.verify(syntheticMission());
      expect(first.isCurrent, isFalse);
      expect(second.status, MissionLocationStatus.verified);
      expect(second.isCurrent, isTrue);
    },
  );

  test(
    'cancelar después del resultado invalida su vigencia y permite reintento',
    () async {
      final first = await verifier.verify(syntheticMission());
      verifier.cancel();
      expect(first.isCurrent, isFalse);
      final second = await verifier.verify(syntheticMission());
      expect(second.status, MissionLocationStatus.verified);
      expect(second.isCurrent, isTrue);
    },
  );

  test(
    'pausar y reanudar invalida permanentemente el resultado anterior',
    () async {
      final first = await verifier.verify(syntheticMission());
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(first.isCurrent, isFalse);
      final second = await verifier.verify(syntheticMission());
      expect(second.status, MissionLocationStatus.verified);
      expect(second.isCurrent, isTrue);
    },
  );

  test(
    'inactive de permisos no cancela una lectura que termina al reanudar',
    () async {
      service.pending = Completer<DeviceLocation>();
      final request = verifier.verify(syntheticMission());
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      service.pending!.complete(syntheticReading());
      final result = await request;
      expect(result.status, MissionLocationStatus.verified);
      expect(result.isCurrent, isTrue);
    },
  );
}
