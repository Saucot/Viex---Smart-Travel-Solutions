import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/main.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/views/gps_view.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/device_location_fixture.dart';

void main() {
  testWidgets(
    'Inicio abre GPS sin leer automáticamente y conserva navegación',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = FakeDeviceLocationService();
      await tester.pumpWidget(MyApp(locationService: service));
      final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
      router.go('/inicio');
      await tester.pumpAndSettle();
      await tester.tap(find.text('GPS puntual · S6-01'));
      await tester.pumpAndSettle();
      expect(service.reads, 0);
      await tester.tap(find.text('Obtener ubicación actual'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gps-latitude')), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('GPS puntual · S6-01'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gps-latitude')), findsNothing);
      expect(service.reads, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('muestra ubicación aproximada y precisión no disponible', (
    tester,
  ) async {
    final service = FakeDeviceLocationService()
      ..result = locationFixture(
        accuracy: DeviceLocationAccuracy.approximate,
        horizontalAccuracy: null,
      );
    await tester.pumpWidget(MaterialApp(home: GpsView(service: service)));
    await tester.tap(find.text('Obtener ubicación actual'));
    await tester.pumpAndSettle();
    expect(
      find.text('Acceso aproximado: esta lectura no es precisa.'),
      findsOneWidget,
    );
    expect(find.text('Precisión horizontal: no disponible.'), findsOneWidget);
    expect(find.textContaining('2026-10-28T12:00:00.000Z'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final failure in [
    DeviceLocationFailure.denied,
    DeviceLocationFailure.deniedForever,
    DeviceLocationFailure.serviceDisabled,
    DeviceLocationFailure.timeout,
  ]) {
    testWidgets('presenta $failure sin datos ni excepciones internas', (
      tester,
    ) async {
      final service = FakeDeviceLocationService()
        ..error = DeviceLocationException(failure);
      await tester.pumpWidget(MaterialApp(home: GpsView(service: service)));
      await tester.tap(find.text('Obtener ubicación actual'));
      await tester.pumpAndSettle();
      expect(
        find.text(DeviceLocationException(failure).message),
        findsOneWidget,
      );
      expect(find.byKey(const Key('gps-latitude')), findsNothing);
    });
  }
  testWidgets(
    'timeout conserva aviso de permiso aproximado sin inventar lectura',
    (tester) async {
      final service = FakeDeviceLocationService()
        ..error = const DeviceLocationException(
          DeviceLocationFailure.timeout,
          accuracyStatus: DeviceLocationAccuracy.approximate,
        );
      await tester.pumpWidget(MaterialApp(home: GpsView(service: service)));
      await tester.tap(find.text('Obtener ubicación actual'));
      await tester.pumpAndSettle();
      expect(
        find.text('Solo se concedió acceso a ubicación aproximada.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('gps-latitude')), findsNothing);
    },
  );
  testWidgets('otra ruta cancela y no restaura resultados al volver', (
    tester,
  ) async {
    final service = FakeDeviceLocationService()
      ..pending = Completer<DeviceLocation>();
    await tester.pumpWidget(MyApp(locationService: service));
    final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
    router.go('/gps');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Obtener ubicación actual'));
    await tester.pump();
    router.push('/explorar');
    await tester.pumpAndSettle();
    service.pending!.complete(locationFixture());
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gps-latitude')), findsNothing);
    expect(service.reads, 1);
    expect(service.cancellations, greaterThan(0));
  });
  testWidgets('diálogo de permisos inactive no inicia otra solicitud', (
    tester,
  ) async {
    final service = FakeDeviceLocationService()
      ..pending = Completer<DeviceLocation>();
    await tester.pumpWidget(MaterialApp(home: GpsView(service: service)));
    await tester.tap(find.text('Obtener ubicación actual'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    service.pending!.complete(locationFixture());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gps-latitude')), findsOneWidget);
    expect(service.reads, 1);
  });
  testWidgets('segundo plano cancela y descarta una respuesta tardía', (
    tester,
  ) async {
    final service = FakeDeviceLocationService()
      ..pending = Completer<DeviceLocation>();
    await tester.pumpWidget(MaterialApp(home: GpsView(service: service)));
    await tester.tap(find.text('Obtener ubicación actual'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    service.pending!.complete(locationFixture());
    await tester.pumpAndSettle();
    expect(service.cancellations, greaterThan(0));
    expect(find.byKey(const Key('gps-latitude')), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(service.reads, 1);
  });
}
