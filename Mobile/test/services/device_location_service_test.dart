import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/services/device_location_service.dart';

import '../fixtures/device_location_fixture.dart';

void main() {
  late FakeLocationProvider provider;
  late GeolocatorDeviceLocationService service;
  late List<DeviceLocationDiagnostics> diagnostics;
  setUp(() {
    provider = FakeLocationProvider();
    diagnostics = [];
    service = GeolocatorDeviceLocationService(
      provider: provider,
      now: () => DateTime.utc(2026, 10, 28, 12),
      onDiagnostics: diagnostics.add,
    );
  });
  Future<void> started() async {
    for (var i = 0; i < 20 && provider.streamCalls == 0; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> failure(DeviceLocationFailure expected) async {
    await expectLater(
      service.readCurrent(timeout: const Duration(seconds: 1)),
      throwsA(
        isA<DeviceLocationException>().having((e) => e.kind, 'kind', expected),
      ),
    );
  }

  test('construir servicio no solicita permisos ni ubicación', () {
    expect(provider.serviceChecks, 0);
    expect(provider.streamCalls, 0);
  });
  test(
    'permiso concedido: una muestra y cancelación, sin pedir permiso otra vez',
    () async {
      final result = await service.readCurrent(
        timeout: const Duration(seconds: 1),
      );
      expect(result.latitude, 25);
      expect(result.timestamp, DateTime.utc(2026, 10, 28, 12));
      expect(result.horizontalAccuracy, 8);
      expect(provider.permissionRequests, 0);
      expect(provider.cancellations, 1);
    },
  );
  test(
    'pide permiso al utilizar la función y continúa si se concede',
    () async {
      provider.permission = LocationPermission.denied;
      await service.readCurrent(timeout: const Duration(seconds: 1));
      expect(provider.permissionRequests, 1);
    },
  );
  for (final permission in [
    LocationPermission.denied,
    LocationPermission.deniedForever,
  ]) {
    test('permiso solicitado $permission no inicia GPS', () async {
      provider.permission = LocationPermission.denied;
      provider.requestedPermission = permission;
      await failure(
        permission == LocationPermission.denied
            ? DeviceLocationFailure.denied
            : DeviceLocationFailure.deniedForever,
      );
      expect(provider.streamCalls, 0);
    });
  }
  test('denegación permanente no repite diálogo', () async {
    provider.permission = LocationPermission.deniedForever;
    await failure(DeviceLocationFailure.deniedForever);
    expect(provider.permissionRequests, 0);
  });
  test('servicio desactivado no solicita permisos ni ubicación', () async {
    provider.enabled = false;
    await failure(DeviceLocationFailure.serviceDisabled);
    expect(provider.permissionRequests, 0);
    expect(provider.streamCalls, 0);
  });
  for (final accuracy in LocationAccuracyStatus.values) {
    test('selecciona los ajustes para el permiso $accuracy', () async {
      provider.accuracy = accuracy;
      final value = await service.readCurrent(
        timeout: const Duration(seconds: 1),
      );
      final precise = accuracy == LocationAccuracyStatus.precise;
      final settings = provider.lastSettings! as AndroidSettings;
      expect(
        settings.accuracy,
        precise ? LocationAccuracy.high : LocationAccuracy.medium,
      );
      expect(settings.forceLocationManager, precise);
      expect(settings.maxUpdateAge, Duration.zero);
      expect(settings.foregroundNotificationConfig, isNull);
      expect(
        value.accuracyStatus,
        precise
            ? DeviceLocationAccuracy.precise
            : DeviceLocationAccuracy.approximate,
      );
      expect(diagnostics.single.accessAccuracy, value.accuracyStatus);
    });
  }
  test(
    'la sonda puede reproducir la configuración anterior en modo aproximado',
    () async {
      provider.accuracy = LocationAccuracyStatus.reduced;
      final baseline = GeolocatorDeviceLocationService(
        provider: provider,
        now: () => DateTime.utc(2026, 10, 28, 12),
        approximateAccuracy: LocationAccuracy.high,
        forceLocationManagerForApproximate: true,
      );
      final result = await baseline.readCurrent(
        timeout: const Duration(seconds: 1),
      );
      final settings = provider.lastSettings! as AndroidSettings;
      expect(settings.accuracy, LocationAccuracy.high);
      expect(settings.forceLocationManager, isTrue);
      expect(settings.maxUpdateAge, Duration.zero);
      expect(result.accuracyStatus, DeviceLocationAccuracy.approximate);
    },
  );
  test('no confunde precisión ausente con cero metros', () async {
    provider.position = positionFixture(accuracy: 0, hasAccuracy: false);
    expect(
      (await service.readCurrent(timeout: const Duration(seconds: 1)))
          .horizontalAccuracy,
      isNull,
    );
  });
  test('rechaza lectura inválida y cancela suscripción', () async {
    provider.position = positionFixture(latitude: 95);
    await failure(DeviceLocationFailure.invalidReading);
    expect(provider.cancellations, 1);
    final settings = provider.lastSettings! as AndroidSettings;
    expect(settings.forceLocationManager, isTrue);
    expect(settings.foregroundNotificationConfig, isNull);
  });
  test('timeout cancela la fuente nativa', () async {
    provider.position = null;
    provider.accuracy = LocationAccuracyStatus.reduced;
    await expectLater(
      service.readCurrent(timeout: const Duration(milliseconds: 10)),
      throwsA(
        isA<DeviceLocationException>()
            .having((e) => e.kind, 'kind', DeviceLocationFailure.timeout)
            .having(
              (e) => e.accuracyStatus,
              'accuracyStatus',
              DeviceLocationAccuracy.approximate,
            ),
      ),
    );
    expect(provider.cancellations, 1);
    final report = diagnostics.single;
    expect(report.accessAccuracy, DeviceLocationAccuracy.approximate);
    expect(report.failure, DeviceLocationFailure.timeout);
    expect(report.timeToFirstSample, isNull);
    expect(report.receivedSamples, 0);
    expect(report.discardedSampleAges, isEmpty);
  });
  test('descarta muestra histórica y espera una medición nueva', () async {
    provider.accuracy = LocationAccuracyStatus.reduced;
    provider.position = positionFixture(
      timestamp: DateTime.utc(2026, 10, 28, 11),
    );
    var completed = false;
    final read = service.readCurrent(timeout: const Duration(seconds: 1)).then((
      value,
    ) {
      completed = true;
      return value;
    });
    await started();
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    final freshTimestamp = DateTime.utc(2026, 10, 28, 12, 0, 1);
    provider.stream.add(positionFixture(timestamp: freshTimestamp));
    final result = await read;
    expect(result.timestamp, freshTimestamp);
    expect(result.accuracyStatus, DeviceLocationAccuracy.approximate);
    expect(provider.cancellations, 1);
    final report = diagnostics.single;
    expect(report.failure, isNull);
    expect(report.timeToFirstSample, isNotNull);
    expect(report.receivedSamples, 2);
    expect(report.discardedSampleAges, [const Duration(hours: 1)]);
  });
  test(
    'solo una muestra antigua termina en timeout, no se presenta como actual',
    () async {
      provider.accuracy = LocationAccuracyStatus.reduced;
      provider.position = positionFixture(
        timestamp: DateTime.utc(2026, 10, 28, 11),
      );
      await expectLater(
        service.readCurrent(timeout: const Duration(milliseconds: 10)),
        throwsA(
          isA<DeviceLocationException>().having(
            (e) => e.kind,
            'kind',
            DeviceLocationFailure.timeout,
          ),
        ),
      );
      expect(provider.cancellations, 1);
      final report = diagnostics.single;
      expect(report.failure, DeviceLocationFailure.timeout);
      expect(report.timeToFirstSample, isNotNull);
      expect(report.receivedSamples, 1);
      expect(report.discardedSampleAges, [const Duration(hours: 1)]);
    },
  );
  test(
    'cancelar durante lectura cancela suscripción y permite otra lectura',
    () async {
      provider.position = null;
      final read = service.readCurrent(timeout: const Duration(seconds: 1));
      final assertion = expectLater(
        read,
        throwsA(
          isA<DeviceLocationException>().having(
            (e) => e.kind,
            'kind',
            DeviceLocationFailure.cancelled,
          ),
        ),
      );
      await started();
      service.cancel();
      await assertion;
      expect(provider.cancellations, 1);
      expect(diagnostics.single.failure, DeviceLocationFailure.cancelled);
      provider.position = positionFixture();
      expect(
        (await service.readCurrent(timeout: const Duration(seconds: 1)))
            .latitude,
        25,
      );
    },
  );
  test(
    'salir durante diálogo impide iniciar GPS y evita solicitudes simultáneas',
    () async {
      provider.permission = LocationPermission.denied;
      provider.pendingPermission = Completer<LocationPermission>();
      final read = service.readCurrent(timeout: const Duration(seconds: 1));
      final assertion = expectLater(
        read,
        throwsA(
          isA<DeviceLocationException>().having(
            (e) => e.kind,
            'kind',
            DeviceLocationFailure.cancelled,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      service.cancel();
      await failure(DeviceLocationFailure.busy);
      provider.pendingPermission!.complete(LocationPermission.whileInUse);
      await assertion;
      expect(provider.streamCalls, 0);
    },
  );
  test('no expone errores del proveedor', () async {
    provider.streamError = StateError('detalle privado sintético');
    await failure(DeviceLocationFailure.unexpected);
    expect(provider.cancellations, 1);
  });
  test('abre solo los ajustes solicitados', () async {
    expect(await service.openAppSettings(), isTrue);
    expect(await service.openLocationSettings(), isTrue);
    expect(provider.appSettingsCalls, 1);
    expect(provider.locationSettingsCalls, 1);
  });
}
