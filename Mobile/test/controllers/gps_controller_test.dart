import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/gps_controller.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/services/device_location_service.dart';

import '../fixtures/device_location_fixture.dart';

void main() {
  test(
    'no obtiene ubicación automáticamente y transmite timeout configurable',
    () async {
      final service = FakeDeviceLocationService();
      final controller = GpsController(
        service,
        timeout: const Duration(seconds: 7),
      );
      addTearDown(controller.dispose);
      expect(service.reads, 0);
      expect(controller.location, isNull);
      await controller.obtainLocation();
      expect(service.requestedTimeout, const Duration(seconds: 7));
      expect(controller.status, GpsStatus.success);
    },
  );
  test('timeout por defecto de 20 segundos', () async {
    final service = FakeDeviceLocationService();
    final controller = GpsController(service);
    addTearDown(controller.dispose);
    await controller.obtainLocation();
    expect(service.requestedTimeout, const Duration(seconds: 20));
  });
  test('impide solicitudes simultáneas', () async {
    final service = FakeDeviceLocationService()
      ..pending = Completer<DeviceLocation>();
    final controller = GpsController(service);
    addTearDown(controller.dispose);
    final first = controller.obtainLocation();
    await controller.obtainLocation();
    expect(service.reads, 1);
    service.pending!.complete(locationFixture());
    await first;
  });
  test('salir y volver no permite restaurar respuesta anterior', () async {
    final service = FakeDeviceLocationService()
      ..pending = Completer<DeviceLocation>();
    final controller = GpsController(service);
    addTearDown(controller.dispose);
    final first = controller.obtainLocation();
    controller.deactivate();
    controller.activate();
    await controller.obtainLocation();
    expect(service.reads, 1);
    service.pending!.complete(locationFixture());
    await first;
    expect(controller.location, isNull);
    expect(controller.status, GpsStatus.initial);
    service.pending = null;
    await controller.obtainLocation();
    expect(controller.status, GpsStatus.success);
  });
  test('inactivo no inicia una lectura y elimina ubicación previa', () async {
    final service = FakeDeviceLocationService();
    final controller = GpsController(service);
    addTearDown(controller.dispose);
    await controller.obtainLocation();
    controller.deactivate();
    await controller.obtainLocation();
    expect(service.reads, 1);
    expect(controller.location, isNull);
  });
  test('dispose descarta respuesta sin notificar', () async {
    final service = FakeDeviceLocationService()
      ..pending = Completer<DeviceLocation>();
    final controller = GpsController(service);
    final pending = controller.obtainLocation();
    controller.dispose();
    service.pending!.complete(locationFixture());
    await pending;
    expect(controller.location, isNull);
  });
  for (final failure in DeviceLocationFailure.values) {
    test('error seguro $failure', () async {
      final service = FakeDeviceLocationService()
        ..error = DeviceLocationException(failure);
      final controller = GpsController(service);
      addTearDown(controller.dispose);
      await controller.obtainLocation();
      expect(controller.failure, failure);
      expect(controller.location, isNull);
      expect(controller.isBusy, isFalse);
      if (failure == DeviceLocationFailure.deniedForever ||
          failure == DeviceLocationFailure.serviceDisabled) {
        expect(await controller.openSettings(), isTrue);
        expect(
          service.appSettings,
          failure == DeviceLocationFailure.deniedForever ? 1 : 0,
        );
      }
    });
  }
}
