import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/controllers/mission_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/mission_location_requirement.dart';
import 'package:viex/models/tourist_mission.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/views/mission_completed_view.dart';
import 'package:viex/views/mission_list_view.dart';
import 'package:viex/views/mission_location_view.dart';
import 'package:viex/views/mission_riddle_view.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/device_location_fixture.dart';

// Puntos sintéticos para pruebas; no representan objetivos turísticos aprobados.
TouristMission syntheticMission(String id) => TouristMission(
  id: id,
  title: 'Orientación de prueba $id',
  description: 'Objetivo sintético exclusivo de pruebas.',
  isDemo: true,
  riddle: MissionRiddle(
    question: '¿Qué usamos para orientarnos?',
    expectedAnswer: 'mapa',
  ),
  locationRequirement: MissionLocationRequirement(
    latitude: 0,
    longitude: 0,
    radiusMeters: 20,
    maxHorizontalAccuracyMeters: 10,
    maxAge: const Duration(seconds: 30),
    requirePreciseLocation: true,
    isSynthetic: true,
  ),
);

DeviceLocation syntheticReading({
  double longitude = 0,
  double? accuracy = 5,
  DeviceLocationAccuracy permission = DeviceLocationAccuracy.precise,
  DateTime? timestamp,
}) => DeviceLocation(
  latitude: 0,
  longitude: longitude,
  horizontalAccuracy: accuracy,
  timestamp: timestamp ?? DateTime.now(),
  accuracyStatus: permission,
);

final _captureKey = GlobalKey();
const _capture = bool.fromEnvironment('CAPTURE_MISSION_UI');
const _fontDirectory = String.fromEnvironment('VIEX_UI_FONT_DIR');

Future<void> capture(WidgetTester tester, String name) async {
  if (!_capture) return;
  // La decodificación de imágenes requiere tiempo real fuera del reloj simulado.
  await tester.runAsync(() async {
    final context = tester.element(find.byType(MaterialApp));
    for (final name in [
      'compass',
      'map',
      'help',
      'profile',
      'crosshair',
      'chevron',
      'riddle_help',
      'check',
      'return_map',
      'radar_inner',
      'radar_outer',
      'accent',
      'confetti_11',
      'confetti_10',
      'confetti_14',
      'dot',
    ]) {
      await precacheImage(
        AssetImage('assets/figma/mission_$name.png'),
        context,
      );
    }
  });
  await tester.pumpAndSettle();
  final boundary =
      _captureKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('build/s6-04')..createSync(recursive: true);
    File('${directory.path}/$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<({GoRouter router, MissionController controller})> openMissions(
  WidgetTester tester,
  FakeDeviceLocationService service, {
  Iterable<TouristMission>? catalog,
}) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _captureKey,
      child: MyApp(missionLocationService: service, missionCatalog: catalog),
    ),
  );
  final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
  router.go('/inicio');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Misiones'));
  await tester.pumpAndSettle();
  return (
    router: router,
    controller: tester
        .widget<MissionListView>(find.byType(MissionListView))
        .controller,
  );
}

Future<void> select(WidgetTester tester, String id) async {
  final card = find.byKey(ValueKey('mission-$id'));
  await tester.scrollUntilVisible(card.hitTestable(), 120);
  await tester.pumpAndSettle();
  await tester.tap(card);
  await tester.pumpAndSettle();
  if (find.text('Detalle de misión').evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(
      find.text('Continuar misión').hitTestable(),
      120,
    );
    await tester.pumpAndSettle();
    await action(tester, 'Continuar misión');
  }
}

Future<void> action(
  WidgetTester tester,
  String label, {
  bool settle = true,
}) async {
  final button = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(button);
  await tester.tap(button);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> verify(WidgetTester tester) =>
    action(tester, 'Verificar ubicación');
String status(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('mission-location-status'))).data!;

void main() {
  setUpAll(() async {
    if (_capture && _fontDirectory.isNotEmpty) {
      final font = FontLoader('Roboto');
      for (final weight in ['regular', 'medium', 'bold', 'black', 'italic']) {
        font.addFont(
          File('$_fontDirectory/roboto-$weight.ttf')
              .readAsBytes()
              .then((bytes) => ByteData.sublistView(bytes)),
        );
      }
      await font.load();
      // ThemeData usa Ahem en flutter_test; sustituirlo solo en las capturas.
      final themedFont = FontLoader('Ahem');
      themedFont.addFont(
        File('$_fontDirectory/roboto-regular.ttf')
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)),
      );
      await themedFont.load();
      final icons = FontLoader('MaterialIcons');
      icons.addFont(
        File('$_fontDirectory/materialicons-regular.otf')
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)),
      );
      await icons.load();
    }
  });

  testWidgets(
    'Inicio abre catálogo real sin GPS y bloquea misión sin objetivo',
    (tester) async {
      final service = FakeDeviceLocationService();
      final h = await openMissions(tester, service);
      expect(find.byType(MissionListView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('mission-demo-mission-01')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('mission-demo-mission-02')),
        findsOneWidget,
      );
      expect(service.reads, 0);
      await capture(tester, '01-misiones');
      await select(tester, 'demo-mission-01');
      expect(status(tester), contains('todavía no tiene ubicación'));
      expect(
        find.text('Ejemplo local sin un objetivo geográfico configurado.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Verificar ubicación'),
            )
            .onPressed,
        isNull,
      );
      expect(service.reads, 0);
      await capture(tester, '02-ubicacion-sin-objetivo');
      h.router.go('/misiones/demo-mission-01/acertijo');
      await tester.pumpAndSettle();
      expect(find.byType(MissionLocationView), findsOneWidget);
      expect(find.byType(MissionRiddleView), findsNothing);
      h.router.go('/misiones/demo-mission-01/completada');
      await tester.pumpAndSettle();
      expect(find.byType(MissionCompletedView), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'GPS simulado permite reintento de respuesta y finalización local',
    (tester) async {
      final service = FakeDeviceLocationService()..result = syntheticReading();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      expect(service.reads, 0);
      await verify(tester);
      expect(status(tester), contains('Ubicación validada'));
      expect(find.text('Distancia estimada: 0.0 m'), findsOneWidget);
      expect(find.text('Precisión horizontal: ±5.0 m'), findsOneWidget);
      expect(service.reads, 1);
      await capture(tester, '03-ubicacion-validada-sintetica');
      // No se puede saltar a la finalización antes de responder.
      h.router.go('/misiones/one/completada');
      await tester.pumpAndSettle();
      expect(find.byType(MissionRiddleView), findsOneWidget);
      await capture(tester, '04-acertijo-sintetico');
      await tester.enterText(
        find.byKey(const Key('mission-answer')),
        'incorrecta',
      );
      await action(tester, 'Resolver Acertijo');
      expect(
        find.text('Respuesta incorrecta. Inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(h.controller.stage, MissionStage.riddleUnlocked);
      await tester.enterText(find.byKey(const Key('mission-answer')), ' MAPA ');
      await action(tester, 'Resolver Acertijo');
      expect(find.byType(MissionCompletedView), findsOneWidget);
      expect(h.controller.stage, MissionStage.completed);
      await capture(tester, '05-completada-sintetica');
      await action(tester, 'Volver a misiones');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mission-one')),
          matching: find.text('Completada'),
        ),
        findsOneWidget,
      );
      await select(tester, 'one');
      expect(find.byType(MissionCompletedView), findsOneWidget);
      expect(service.reads, 1);
      expect(tester.takeException(), isNull);
    },
  );

  for (final failure in [
    DeviceLocationFailure.denied,
    DeviceLocationFailure.deniedForever,
    DeviceLocationFailure.serviceDisabled,
    DeviceLocationFailure.timeout,
    DeviceLocationFailure.invalidReading,
    DeviceLocationFailure.unexpected,
  ]) {
    testWidgets('muestra $failure y conserva el acertijo bloqueado', (
      tester,
    ) async {
      final service = FakeDeviceLocationService()
        ..error = DeviceLocationException(failure);
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      await verify(tester);
      expect(status(tester), DeviceLocationException(failure).message);
      expect(h.controller.canAnswer, isFalse);
      h.router.go('/misiones/one/acertijo');
      await tester.pumpAndSettle();
      expect(find.byType(MissionLocationView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final scenario in [
    'fuera',
    'imprecisa',
    'aproximada',
    'sin precisión',
    'antigua',
    'límite incierto',
  ]) {
    testWidgets('medición $scenario no permite responder', (tester) async {
      final reading = switch (scenario) {
        'fuera' => syntheticReading(longitude: 1),
        'imprecisa' => syntheticReading(accuracy: 50),
        'aproximada' => syntheticReading(
          permission: DeviceLocationAccuracy.approximate,
        ),
        'sin precisión' => syntheticReading(accuracy: null),
        'antigua' => syntheticReading(
          timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
        _ => syntheticReading(longitude: 0.00015, accuracy: 5),
      };
      final service = FakeDeviceLocationService()..result = reading;
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      await verify(tester);
      expect(h.controller.canAnswer, isFalse);
      expect(
        find.widgetWithText(FilledButton, 'Continuar al acertijo'),
        findsNothing,
      );
      expect(status(tester), isNot(contains('Ubicación validada')));
      if (scenario == 'fuera') {
        expect(status(tester), contains('fuera del rango'));
      } else if (scenario == 'aproximada') {
        expect(status(tester), contains('ubicación precisa'));
      } else if (scenario == 'antigua') {
        expect(status(tester), contains('antigua'));
      } else {
        expect(status(tester), contains('incierta'));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'muestra carga, evita duplicados y permite continuar tras validación',
    (tester) async {
      final service = FakeDeviceLocationService()
        ..pending = Completer<DeviceLocation>();
      await openMissions(tester, service, catalog: [syntheticMission('one')]);
      await select(tester, 'one');
      await action(tester, 'Verificar ubicación', settle: false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(service.reads, 1);
      await action(tester, 'Verificar ubicación', settle: false);
      expect(service.reads, 1);
      service.pending!.complete(syntheticReading());
      await tester.pumpAndSettle();
      await action(tester, 'Continuar al acertijo');
      expect(find.byType(MissionRiddleView), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final exit in [
    'volver',
    'cubrir ruta',
    'segundo plano',
    'cambiar misión',
  ]) {
    testWidgets('$exit invalida la lectura pendiente y no desbloquea', (
      tester,
    ) async {
      final service = FakeDeviceLocationService()
        ..pending = Completer<DeviceLocation>();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one'), syntheticMission('two')],
      );
      await select(tester, 'one');
      await action(tester, 'Verificar ubicación', settle: false);
      switch (exit) {
        case 'volver':
          h.router.pop();
        case 'cubrir ruta':
          h.router.push('/explorar');
        case 'segundo plano':
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.hidden,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
        case 'cambiar misión':
          h.router.go('/misiones');
          await tester.pumpAndSettle();
          await select(tester, 'two');
      }
      await tester.pump();
      expect(service.cancellations, greaterThan(0));
      service.pending!.complete(syntheticReading());
      await tester.pumpAndSettle();
      expect(h.controller.progress['one'], MissionStage.awaitingLocation);
      expect(h.controller.progress['two'], MissionStage.awaitingLocation);
      expect(h.controller.isVerifying, isFalse);
      if (exit == 'segundo plano') {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.byType(CircularProgressIndicator), findsNothing);
        service.pending = null;
        service.result = syntheticReading();
        await verify(tester);
        expect(h.controller.canAnswer, isTrue);
      }
      if (exit == 'cubrir ruta') {
        h.router.pop();
        await tester.pumpAndSettle();
        expect(h.controller.canAnswer, isFalse);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'regresión S6-04: retorno visual invalida antes del siguiente frame',
    (tester) async {
      final service = FakeDeviceLocationService()
        ..pending = Completer<DeviceLocation>();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      await action(tester, 'Verificar ubicación', settle: false);
      await tester.ensureVisible(find.byTooltip('Volver'));
      await tester.pump();
      await tester.tap(find.byTooltip('Volver'));
      service.pending!.complete(syntheticReading());
      await tester.idle();
      await tester.pumpAndSettle();
      expect(h.controller.progress['one'], MissionStage.awaitingLocation);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'regresión S6-04: cubrir ruta invalida antes del siguiente frame',
    (tester) async {
      final service = FakeDeviceLocationService()
        ..pending = Completer<DeviceLocation>();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      await action(tester, 'Verificar ubicación', settle: false);
      h.router.push('/explorar');
      service.pending!.complete(syntheticReading());
      await tester.idle();
      await tester.pumpAndSettle();
      expect(h.controller.progress['one'], MissionStage.awaitingLocation);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'regresión S6-04: reinicio síncrono al seleccionar no debe lanzar excepción',
    (tester) async {
      final service = FakeDeviceLocationService();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      h.controller.addListener(() {
        if (h.controller.selectedMission != null) h.controller.reset();
      });
      await select(tester, 'one');
      expect(tester.takeException(), isNull);
      expect(service.reads, 0);
    },
  );

  testWidgets(
    'regresión S6-04: reinicio síncrono al completar no debe lanzar excepción',
    (tester) async {
      final service = FakeDeviceLocationService()..result = syntheticReading();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      await verify(tester);
      await action(tester, 'Continuar al acertijo');
      h.controller.addListener(() {
        if (h.controller.stage == MissionStage.completed) h.controller.reset();
      });
      await tester.enterText(find.byKey(const Key('mission-answer')), 'mapa');
      await action(tester, 'Resolver Acertijo');
      expect(tester.takeException(), isNull);
    },
  );

  for (final exit in ['volver', 'cubrir']) {
    testWidgets('nueva lectura legítima después de $exit antes del frame', (
      tester,
    ) async {
      final service = FakeDeviceLocationService()
        ..pending = Completer<DeviceLocation>();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      await action(tester, 'Verificar ubicación', settle: false);
      if (exit == 'volver') {
        await tester.ensureVisible(find.byTooltip('Volver'));
        await tester.pump();
        await tester.tap(find.byTooltip('Volver'));
      } else {
        h.router.push('/explorar');
      }
      expect(h.controller.isVerifying, isFalse);
      service.pending!.complete(syntheticReading());
      await tester.idle();
      await tester.pumpAndSettle();
      expect(h.controller.stage, MissionStage.awaitingLocation);
      service.pending = null;
      service.result = syntheticReading();
      if (exit == 'volver') {
        expect(
          h.router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/misiones',
        );
        await action(tester, 'Continuar');
      } else {
        h.router.pop();
        await tester.pumpAndSettle();
      }
      await verify(tester);
      expect(h.controller.canAnswer, isTrue);
      expect(service.reads, 2);
      await action(tester, 'Continuar al acertijo');
      expect(find.byType(MissionRiddleView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final change in ['otra misión', 'otra ruta']) {
    testWidgets(
      'selección reentrante con $change no navega desde una vista invalidada',
      (tester) async {
        final service = FakeDeviceLocationService();
        final h = await openMissions(
          tester,
          service,
          catalog: [syntheticMission('one'), syntheticMission('two')],
        );
        var changed = false;
        h.controller.addListener(() {
          if (!changed && h.controller.selectedMission?.id == 'one') {
            changed = true;
            if (change == 'otra misión') {
              h.controller.selectMission('two');
            } else {
              h.router.go('/explorar');
            }
          }
        });
        await select(tester, 'one');
        expect(
          h.router.state.uri.path,
          change == 'otra ruta' ? '/explorar' : '/misiones',
        );
        expect(find.byType(MissionLocationView), findsNothing);
        expect(service.reads, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final change in ['otra misión', 'otra ruta']) {
    testWidgets(
      'finalización reentrante con $change no navega para una selección invalidada',
      (tester) async {
        final service = FakeDeviceLocationService();
        final h = await openMissions(
          tester,
          service,
          catalog: [syntheticMission('one'), syntheticMission('two')],
        );
        await select(tester, 'one');
        service.result = syntheticReading();
        await verify(tester);
        expect(h.controller.stage, MissionStage.riddleUnlocked);
        await action(tester, 'Continuar al acertijo');
        var changed = false;
        h.controller.addListener(() {
          if (!changed && h.controller.stage == MissionStage.completed) {
            changed = true;
            if (change == 'otra misión') {
              h.controller.selectMission('two');
            } else {
              h.router.go('/explorar');
            }
          }
        });
        await tester.enterText(find.byKey(const Key('mission-answer')), 'mapa');
        await action(tester, 'Resolver Acertijo');
        expect(h.controller.progress['one'], MissionStage.completed);
        expect(h.controller.progress['two'], MissionStage.awaitingLocation);
        expect(find.byType(MissionCompletedView), findsNothing);
        if (change == 'otra ruta') expect(h.router.state.uri.path, '/explorar');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'cubrir con la misma URI cancela por identidad de página y permite volver',
    (tester) async {
      final service = FakeDeviceLocationService()
        ..pending = Completer<DeviceLocation>();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      await action(tester, 'Verificar ubicación', settle: false);
      h.router.push('/misiones/one/ubicacion');
      expect(h.controller.isVerifying, isFalse);
      service.pending!.complete(syntheticReading());
      await tester.idle();
      await tester.pumpAndSettle();
      expect(h.controller.stage, MissionStage.awaitingLocation);
      h.router.pop();
      await tester.pumpAndSettle();
      service.pending = null;
      service.result = syntheticReading();
      await verify(tester);
      expect(h.controller.canAnswer, isTrue);
      expect(service.reads, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rutas directas no seleccionan ni completan misiones', (
    tester,
  ) async {
    final service = FakeDeviceLocationService();
    final h = await openMissions(tester, service);
    for (final suffix in ['ubicacion', 'acertijo', 'completada']) {
      h.router.go('/misiones/demo-mission-01/$suffix');
      await tester.pumpAndSettle();
      expect(find.byType(MissionListView), findsOneWidget);
    }
    expect(service.reads, 0);
    expect(h.controller.selectedMission, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Atrás conserva el origen y el avance, e Inicio no ofrece continuar una misión completada',
    (tester) async {
      final service = FakeDeviceLocationService()..result = syntheticReading();
      final h = await openMissions(
        tester,
        service,
        catalog: [syntheticMission('one')],
      );
      await select(tester, 'one');
      h.router.go('/inicio');
      await tester.pumpAndSettle();
      Future<void> scrollToProgress() async {
        await tester.scrollUntilVisible(
          find.text('Progreso de misiones'),
          140,
          scrollable: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        );
        await tester.pumpAndSettle();
      }

      await scrollToProgress();
      expect(find.text('Progreso de misiones'), findsOneWidget);
      expect(find.text('Progreso del viaje'), findsNothing);

      Future<void> resume() async {
        final mission = find.text('Orientación de prueba one');
        final down = find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable && widget.axisDirection == AxisDirection.down,
        );
        tester.state<ScrollableState>(down).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          mission.hitTestable(),
          140,
          scrollable: down,
        );
        await tester.pumpAndSettle();
        await tester.tap(mission);
        await tester.pumpAndSettle();
      }

      await resume();
      expect(find.byType(MissionLocationView), findsOneWidget);
      await verify(tester);
      await action(tester, 'Continuar al acertijo');
      expect(find.byType(MissionRiddleView), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await scrollToProgress();
      expect(find.text('Progreso de misiones'), findsOneWidget);
      expect(h.controller.stage, MissionStage.riddleUnlocked);

      await resume();
      expect(find.byType(MissionRiddleView), findsOneWidget);
      await tester.enterText(find.byKey(const Key('mission-answer')), 'mapa');
      await action(tester, 'Resolver Acertijo');
      expect(find.byType(MissionCompletedView), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await scrollToProgress();
      expect(find.text('Progreso de misiones'), findsOneWidget);
      expect(h.controller.stage, MissionStage.completed);
      final down = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      );
      tester.state<ScrollableState>(down).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Continuar actividades'),
        100,
        scrollable: down,
      );
      await tester.pumpAndSettle();
      expect(find.text('Orientación de prueba one'), findsNothing);
      expect(
        find.text('Elige un itinerario o una misión para retomar aquí.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'pantallas de misiones conservan acciones con texto grande y altura reducida',
    (tester) async {
      final service = FakeDeviceLocationService()..result = syntheticReading();
      await openMissions(tester, service, catalog: [syntheticMission('one')]);
      final router = GoRouter.of(tester.element(find.byType(MissionListView)));
      router.go('/misiones');
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(360, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await select(tester, 'one');
      await verify(tester);
      await action(tester, 'Continuar al acertijo');
      await tester.ensureVisible(find.byKey(const Key('mission-answer')));
      await tester.enterText(find.byKey(const Key('mission-answer')), 'mapa');
      await action(tester, 'Resolver Acertijo');
      await action(tester, 'Volver a misiones');
      expect(find.byType(MissionListView), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
