import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/itinerary_service.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/itinerary_fixture.dart';
import '../fixtures/map_itinerary_fixture.dart';

void main() {
  const loadKey = Key('load-itineraries');
  final verticalScroll = find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  );

  Future<GoRouter> mount(
    WidgetTester tester,
    MapTestRig rig, {
    String location = '/inicio',
    Size size = const Size(430, 932),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = buildViexRouter(
      authController: rig.auth,
      itineraryController: rig.itineraries,
      budgetController: rig.budget,
      mapController: rig.map,
      mapCanvasBuilder: (_, _) => const SizedBox.expand(),
    );
    addTearDown(rig.dispose);
    addTearDown(router.dispose);
    router.go(location);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('el tercer icono abre Mis itinerarios y se marca activo', (
    tester,
  ) async {
    final rig = MapTestRig();
    final router = await mount(tester, rig);
    final tab = find.widgetWithText(NavigationDestination, 'Itinerarios');
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );

    await tap(tester, tab);
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/itinerarios',
    );
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    expect(find.text('Mis itinerarios'), findsOneWidget);
    expect(
      find.text('Inicia sesión para consultar tus itinerarios.'),
      findsOneWidget,
    );
    expect(rig.service.calls, 0);

    await tap(tester, find.widgetWithText(FilledButton, 'Iniciar sesión'));
    expect(find.text('Ver demostración sin iniciar sesión'), findsOneWidget);
    await tap(tester, find.text('Ver demostración sin iniciar sesión'));
    await tap(tester, tab);
    await tester.scrollUntilVisible(
      find.text('Presupuesto de demostración'),
      100,
    );
    await tap(tester, find.text('Presupuesto de demostración'));
    expect(find.text('Presupuesto provisional'), findsOneWidget);
    expect(rig.service.calls, 0);
  });

  testWidgets('un perfil ausente se explica sin consultar itinerarios', (
    tester,
  ) async {
    final rig = MapTestRig();
    rig.authService.fetchProfile = (_) async => null;
    rig.authService.emit(testAuthUser);
    await mount(tester, rig, location: '/itinerarios');

    expect(find.textContaining('no hay un perfil disponible'), findsOneWidget);
    expect(find.byKey(loadKey), findsNothing);
    expect(rig.service.calls, 0);
  });

  testWidgets('consulta inicial, carga, error, reintento y lista vacía', (
    tester,
  ) async {
    final rig = MapTestRig();
    final pending = Completer<List<UserItinerary>>();
    rig.authService.emit(testAuthUser);
    rig.service.fetch = () => pending.future;
    await mount(tester, rig, location: '/itinerarios');

    expect(find.text('Consultar mis itinerarios'), findsOneWidget);
    expect(rig.service.calls, 0);
    await tester.tap(find.byKey(loadKey));
    await tester.pump();
    expect(find.text('Consultando tus itinerarios...'), findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(find.byKey(loadKey)).onPressed,
      isNull,
    );

    pending.completeError(
      const ItineraryServiceException(ItineraryFailure.network),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('itinerary-error')), findsOneWidget);

    rig.service.fetch = () async => [];
    await tap(tester, find.byKey(loadKey));
    expect(find.text('No tienes itinerarios disponibles.'), findsOneWidget);
    expect(find.byKey(const Key('itinerary-error')), findsNothing);
    expect(rig.service.calls, 2);

    await tap(tester, find.widgetWithText(NavigationDestination, 'Explorar'));
    await tap(
      tester,
      find.widgetWithText(NavigationDestination, 'Itinerarios'),
    );
    expect(find.text('No tienes itinerarios disponibles.'), findsOneWidget);
    expect(rig.service.calls, 2);
  });

  testWidgets('comparte selección y simulación con Presupuesto y Mapa', (
    tester,
  ) async {
    final rig = MapTestRig();
    rig.authService.emit(testAuthUser);
    await mount(tester, rig, location: '/itinerarios');

    final select = find.byKey(const Key('select-itinerary-$ownItineraryId'));
    await tap(tester, find.byKey(loadKey));
    await tap(tester, select);
    final selected = rig.itineraries.selected;
    expect(selected, same(rig.source));

    await tester.scrollUntilVisible(
      find.text('Continuar a Presupuesto'),
      140,
      scrollable: verticalScroll,
    );
    await tap(tester, find.text('Continuar a Presupuesto'));
    expect(find.text('Presupuesto provisional'), findsOneWidget);
    expect(rig.budget.selectedItineraryId, ownItineraryId);
    await tester.enterText(find.byType(TextFormField), '500');
    await tester.pumpAndSettle();
    final simulate = find.byKey(const Key('request-simulation'));
    expect(tester.widget<FilledButton>(simulate).onPressed, isNotNull);
    await tap(tester, simulate);
    final simulation = rig.budget.simulation;
    expect(simulation, isNotNull, reason: rig.budget.simulationError);
    expect(find.byKey(const Key('simulation-result')), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ver itinerario en Mapa VIEX'),
      -140,
      scrollable: verticalScroll,
    );
    await tap(tester, find.text('Ver itinerario en Mapa VIEX'));
    expect(find.text('Mapa VIEX'), findsOneWidget);
    expect(find.text(rig.source.name), findsOneWidget);
    expect(rig.map.itinerary, same(selected));
    expect(rig.map.hasInconsistency, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.widgetWithText(NavigationDestination, 'Explorar'));
    await tap(tester, find.text('Expandir mapa'));
    expect(find.text('Mapa general'), findsOneWidget);
    expect(find.text(rig.source.name), findsNothing);
    expect(rig.itineraries.selected, same(selected));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Escanear cupón'), findsOneWidget);

    await tap(tester, find.widgetWithText(NavigationDestination, 'Inicio'));
    await tap(
      tester,
      find.widgetWithText(NavigationDestination, 'Itinerarios'),
    );
    expect(find.text('Elegido'), findsOneWidget);
    expect(rig.itineraries.selected, same(selected));
    expect(rig.budget.simulation, same(simulation));
    expect(rig.service.calls, 1);

    await tap(tester, find.byKey(loadKey));
    expect(rig.service.calls, 2);
    expect(rig.itineraries.selected, isNull);
    expect(rig.budget.simulation, isNull);
  });

  testWidgets('al cambiar de cuenta o cerrar sesión se descarta la selección', (
    tester,
  ) async {
    final rig = MapTestRig();
    rig.authService.fetchProfile = (id) async => UserProfile.fromJson(
      profileFixture(authId: id)
        ..['id'] = id == testAuthId ? testProfileId : otherProfileId,
    );
    rig.authService.emit(testAuthUser);
    await mount(tester, rig, location: '/itinerarios');
    await tap(tester, find.byKey(loadKey));
    await tap(
      tester,
      find.byKey(const Key('select-itinerary-$ownItineraryId')),
    );

    rig.authService.emit(const AuthUser(id: otherAuthId));
    await tester.pumpAndSettle();
    expect(find.text(rig.source.name), findsNothing);
    expect(find.text('Continuar a Presupuesto'), findsNothing);
    expect(rig.budget.selectedItineraryId, isNull);
    expect(rig.service.calls, 1);

    rig.service.fetch = () async => [
      UserItinerary.fromJson(
        itineraryFixture(
          id: secondItineraryId,
          owner: otherProfileId,
          name: 'Viaje de B',
        ),
      ),
    ];
    await tap(tester, find.byKey(loadKey));
    await tap(
      tester,
      find.byKey(const Key('select-itinerary-$secondItineraryId')),
    );
    expect(find.text('Viaje de B'), findsOneWidget);
    await rig.auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Viaje de B'), findsNothing);
    expect(find.text('Continuar a Presupuesto'), findsNothing);
    expect(rig.budget.selectedItineraryId, isNull);
    expect(find.widgetWithText(FilledButton, 'Iniciar sesión'), findsOneWidget);
  });

  testWidgets(
    'el mapa general no descarta la consulta ni el filtro de Explorar',
    (tester) async {
      await mount(tester, MapTestRig(), location: '/explorar');
      await tap(tester, find.byTooltip('Filtros'));
      await tap(tester, find.text('Cultura'));
      await tester.enterText(find.byType(TextField), 'Barro');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Expandir mapa'));
      expect(find.text('Mapa general'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -120,
        scrollable: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'Barro',
      );
      expect(find.widgetWithText(InputChip, 'Cultura'), findsOneWidget);
    },
  );

  testWidgets(
    'la agenda original se conserva y solo se muestra la simulación de la revisión seleccionada',
    (tester) async {
      final rig = MapTestRig();
      final other = UserItinerary.fromJson(
        itineraryFixture(id: secondItineraryId),
      );
      rig.service.fetch = () async => [rig.source, other];
      await rig.prepare();
      await rig.budget.requestSimulation();
      expect(rig.budget.simulation, isNotNull);
      await mount(tester, rig, location: '/itinerarios');

      Future<void> see(String label) async {
        await tester.scrollUntilVisible(
          find.text(label),
          140,
          scrollable: verticalScroll,
        );
        await tester.pumpAndSettle();
        expect(find.text(label), findsOneWidget);
      }

      await see('Agenda original');
      expect(
        find.text(rig.source.originalActivities.first.name),
        findsOneWidget,
      );
      await see('Simulación de presupuesto');
      expect(find.textContaining('Costo simulado:'), findsOneWidget);
      expect(find.text('La agenda original se conserva.'), findsOneWidget);

      rig.budget.selectItinerary(rig.source.id, contentRevision: Object());
      await rig.budget.requestSimulation();
      expect(rig.budget.simulation, isNotNull);
      await tester.pumpAndSettle();
      expect(find.text('Estimación del plan original'), findsOneWidget);
      expect(find.textContaining('Costo simulado:'), findsNothing);

      expect(rig.itineraries.selectItinerary(other.id), isTrue);
      await tester.pumpAndSettle();
      expect(rig.budget.simulation, isNull);
      await see('Estimación del plan original');
      expect(find.textContaining('Costo simulado:'), findsNothing);
    },
  );

  testWidgets('lista y acciones se pueden recorrer en pantalla estrecha', (
    tester,
  ) async {
    final rig = MapTestRig(
      json: mapItineraryFixture()
        ..['nombre'] =
            'Itinerario sintético con un nombre deliberadamente largo'
        ..['destino'] =
            'Destino sintético con una etiqueta extensa para la prueba',
    );
    rig.authService.emit(testAuthUser);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(
      tester,
      rig,
      location: '/itinerarios',
      size: const Size(320, 640),
    );

    await tap(tester, find.byKey(loadKey));
    await tap(
      tester,
      find.byKey(const Key('select-itinerary-$ownItineraryId')),
    );
    expect(rig.itineraries.selected, same(rig.source));
    final mapAction = find.text('Ver itinerario en Mapa VIEX');
    await tester.scrollUntilVisible(mapAction, 120, scrollable: verticalScroll);
    await tester.pumpAndSettle();
    expect(mapAction.hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Continuar a Presupuesto'),
      140,
      scrollable: verticalScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('Continuar a Presupuesto').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
