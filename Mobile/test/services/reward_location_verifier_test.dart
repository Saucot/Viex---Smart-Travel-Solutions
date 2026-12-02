import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/gps_controller.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/services/reward_location_verifier.dart';

import '../fixtures/device_location_fixture.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  const target = (latitude: 25.54389, longitude: -103.41898);
  final nowUtc = DateTime.utc(2026, 12, 1, 12, 0, 0);

  DeviceLocation buildReading({
    double latitude = 25.54389,
    double longitude = -103.41898,
    double? horizontalAccuracy = 15,
    Duration age = const Duration(seconds: 5),
    DeviceLocationAccuracy accuracyStatus = DeviceLocationAccuracy.precise,
    bool isMocked = false,
  }) => DeviceLocation(
    latitude: latitude,
    longitude: longitude,
    horizontalAccuracy: horizontalAccuracy,
    timestamp: nowUtc.subtract(age),
    accuracyStatus: accuracyStatus,
    isMocked: isMocked,
  );

  group('RewardLocationVerifier.evaluate', () {
    test('acepta lectura precisa, reciente, no simulada y dentro de 100 m con incertidumbre', () {
      // ~55 m al norte + 40 m de precisión <= 100 m.
      final reading = buildReading(
        latitude: 25.54438,
        horizontalAccuracy: 40,
        age: const Duration(seconds: 60),
      );
      final result = RewardLocationVerifier.evaluate(
        reading: reading,
        target: target,
        nowUtc: nowUtc,
      );
      expect(result.isVerified, isTrue);
      expect(result.reading, same(reading));
      expect(result.distanceMeters! + result.horizontalAccuracyMeters!, lessThanOrEqualTo(100));
    });

    test('rechaza cuando distancia + incertidumbre supera 100 m', () {
      // ~80 m al norte + 30 m de precisión = ~110 m > 100 m.
      final reading = buildReading(
        latitude: 25.54461,
        horizontalAccuracy: 30,
      );
      final result = RewardLocationVerifier.evaluate(
        reading: reading,
        target: target,
        nowUtc: nowUtc,
      );
      expect(result.status, RewardLocationStatus.rejected);
      expect(result.issue, RewardLocationIssue.outsideRadius);
      expect(result.reading, isNull);
    });

    test('rechaza cuando el usuario está fuera del radio de 100 m', () {
      final reading = buildReading(latitude: 25.5460, horizontalAccuracy: 5);
      final result = RewardLocationVerifier.evaluate(
        reading: reading,
        target: target,
        nowUtc: nowUtc,
      );
      expect(result.status, RewardLocationStatus.rejected);
      expect(result.issue, RewardLocationIssue.outsideRadius);
      expect(result.userMessage, contains('100 m'));
    });

    test('rechaza precisión superior a 50 m, precisión nula y permiso aproximado', () {
      final over50 = RewardLocationVerifier.evaluate(
        reading: buildReading(horizontalAccuracy: 50.1),
        target: target,
        nowUtc: nowUtc,
      );
      expect(over50.issue, RewardLocationIssue.insufficientAccuracy);

      final at50 = RewardLocationVerifier.evaluate(
        reading: buildReading(horizontalAccuracy: 50.0),
        target: target,
        nowUtc: nowUtc,
      );
      expect(at50.isVerified, isTrue);

      final missing = RewardLocationVerifier.evaluate(
        reading: buildReading(horizontalAccuracy: null),
        target: target,
        nowUtc: nowUtc,
      );
      expect(missing.issue, RewardLocationIssue.missingAccuracy);

      final approximate = RewardLocationVerifier.evaluate(
        reading: buildReading(accuracyStatus: DeviceLocationAccuracy.approximate),
        target: target,
        nowUtc: nowUtc,
      );
      expect(approximate.issue, RewardLocationIssue.precisePermissionRequired);
      expect(approximate.canOpenSettings, isTrue);
    });

    test('rechaza lectura obsoleta (> 60 s) y tolera hasta 5 s futuros', () {
      final stale = RewardLocationVerifier.evaluate(
        reading: buildReading(age: const Duration(seconds: 61)),
        target: target,
        nowUtc: nowUtc,
      );
      expect(stale.issue, RewardLocationIssue.staleReading);

      final validFuture = RewardLocationVerifier.evaluate(
        reading: buildReading(age: const Duration(seconds: -5)),
        target: target,
        nowUtc: nowUtc,
      );
      expect(validFuture.isVerified, isTrue);

      final invalidFuture = RewardLocationVerifier.evaluate(
        reading: buildReading(age: const Duration(seconds: -6)),
        target: target,
        nowUtc: nowUtc,
      );
      expect(invalidFuture.issue, RewardLocationIssue.futureReading);
    });

    test('rechaza explícitamente ubicación simulada sin afirmar prevención absoluta', () {
      final mocked = RewardLocationVerifier.evaluate(
        reading: buildReading(isMocked: true),
        target: target,
        nowUtc: nowUtc,
      );
      expect(mocked.status, RewardLocationStatus.rejected);
      expect(mocked.issue, RewardLocationIssue.mockedLocation);
      expect(mocked.userMessage, contains('simulada'));
    });
  });

  group('RewardLocationVerifier y GeolocatorDeviceLocationService', () {
    test('propaga isMocked desde Position de Geolocator', () async {
      final provider = FakeLocationProvider()
        ..position = positionFixture(
          latitude: target.latitude,
          longitude: target.longitude,
          timestamp: nowUtc.add(const Duration(seconds: 1)),
          isMocked: true,
        );
      final service = GeolocatorDeviceLocationService(
        provider: provider,
        now: () => nowUtc,
      );
      final reading = await service.readCurrent(
        timeout: const Duration(seconds: 5),
      );
      expect(reading.isMocked, isTrue);
    });

    test('solicita lectura fresca cada vez, rechaza coordenadas nulas y limpia lectura en GpsController', () async {
      final fakeService = FakeDeviceLocationService()..result = buildReading();
      final gps = GpsController(fakeService);
      final verifier = RewardLocationVerifier(
        gpsController: gps,
        now: () => nowUtc,
      );
      addTearDown(() {
        verifier.dispose();
        gps.dispose();
      });

      final noPoint = await verifier.verify(null);
      expect(noPoint.issue, RewardLocationIssue.commercialLocationUnavailable);
      expect(fakeService.reads, 0);

      final first = await verifier.verify(target);
      expect(first.isVerified, isTrue);
      expect(fakeService.reads, 1);
      // Limpia coordenadas personales del controlador GPS después de evaluar.
      expect(gps.location, isNull);

      final second = await verifier.verify(target);
      expect(second.isVerified, isTrue);
      expect(fakeService.reads, 2);
    });

    test('propaga errores de GPS desactivado y permiso bloqueado con ajustes', () async {
      final fakeService = FakeDeviceLocationService()
        ..error = const DeviceLocationException(
          DeviceLocationFailure.serviceDisabled,
        );
      final gps = GpsController(fakeService);
      final verifier = RewardLocationVerifier(
        gpsController: gps,
        now: () => nowUtc,
      );
      addTearDown(() {
        verifier.dispose();
        gps.dispose();
      });

      final disabled = await verifier.verify(target);
      expect(disabled.status, RewardLocationStatus.locationError);
      expect(disabled.locationFailure, DeviceLocationFailure.serviceDisabled);
      expect(disabled.canOpenSettings, isTrue);

      fakeService.error = const DeviceLocationException(
        DeviceLocationFailure.deniedForever,
      );
      final deniedForever = await verifier.verify(target);
      expect(deniedForever.locationFailure, DeviceLocationFailure.deniedForever);
      expect(deniedForever.canOpenSettings, isTrue);
      expect(await verifier.openSettings(), isTrue);
      expect(fakeService.appSettings, 1);
    });
  });
}
