import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/itinerary_draft.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/itinerary_service.dart';
import 'package:viex/views/widgets/viex_ui.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/device_location_fixture.dart';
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
    bool settle = true,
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
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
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
    await mount(tester, rig, location: '/itinerarios', settle: false);

    expect(find.text('Consultando tus itinerarios…'), findsOneWidget);
    expect(
      find.textContaining('No tienes itinerarios disponibles'),
      findsNothing,
    );
    expect(rig.service.calls, 1);
    expect(find.byKey(loadKey), findsNothing);
    pending.completeError(
      const ItineraryServiceException(ItineraryFailure.network),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('itinerary-error')), findsOneWidget);

    rig.service.fetch = () async => [];
    await tap(tester, find.byKey(loadKey));
    expect(
      find.textContaining('No tienes itinerarios disponibles.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('itinerary-error')), findsNothing);
    expect(rig.service.calls, 2);

    await tap(tester, find.widgetWithText(NavigationDestination, 'Explorar'));
    await tap(
      tester,
      find.widgetWithText(NavigationDestination, 'Itinerarios'),
    );
    expect(
      find.textContaining('No tienes itinerarios disponibles.'),
      findsOneWidget,
    );
    expect(rig.service.calls, 2);
  });

  testWidgets('comparte selección y simulación con Presupuesto y Mapa', (
    tester,
  ) async {
    final rig = MapTestRig();
    rig.authService.emit(testAuthUser);
    await mount(tester, rig, location: '/itinerarios');

    final select = find.byKey(const Key('select-itinerary-$ownItineraryId'));
    await tap(tester, select);
    final selected = rig.itineraries.selected;
    expect(selected, same(rig.source));

    await tester.scrollUntilVisible(
      find.text('Simular ajuste'),
      140,
      scrollable: verticalScroll,
    );
    await tap(tester, find.text('Simular ajuste'));
    expect(find.text('Simular ajuste'), findsOneWidget);
    expect(find.text('Demostración local'), findsNothing);
    expect(rig.budget.selectedItineraryId, ownItineraryId);
    await tester.enterText(find.byType(TextFormField), '500');
    await tester.pumpAndSettle();
    final simulate = find.byKey(const Key('request-simulation'));
    expect(tester.widget<FilledButton>(simulate).onPressed, isNotNull);
    await tap(tester, simulate);
    final simulation = rig.budget.simulation;
    expect(simulation, isNotNull, reason: rig.budget.simulationError);
    expect(rig.budget.budgetCents, isNull);
    expect(find.byKey(const Key('simulation-result')), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ver mapa'),
      -140,
      scrollable: verticalScroll,
    );
    await tap(tester, find.text('Ver mapa'));
    expect(find.text('Mapa VIEX'), findsOneWidget);
    expect(find.text(rig.source.name), findsOneWidget);
    expect(rig.map.itinerary, same(selected));
    expect(find.textContaining('Actividad original'), findsWidgets);
    expect(find.textContaining('Retirada · simulación'), findsNothing);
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
    await tester.scrollUntilVisible(
      find.text('Consultar cupón'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Consultar cupón'), findsOneWidget);

    await tap(tester, find.widgetWithText(NavigationDestination, 'Inicio'));
    await tap(
      tester,
      find.widgetWithText(NavigationDestination, 'Itinerarios'),
    );
    expect(tester.widget<ListTile>(select).selected, isTrue);
    expect(rig.itineraries.selected, same(selected));
    expect(rig.budget.simulation, same(simulation));
    expect(rig.service.calls, 1);

    await tap(tester, find.byKey(loadKey));
    expect(rig.service.calls, 2);
    expect(rig.itineraries.selected, same(selected));
    expect(rig.budget.simulation, same(simulation));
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
    await tap(
      tester,
      find.byKey(const Key('select-itinerary-$ownItineraryId')),
    );

    rig.service.fetch = () async => [
      UserItinerary.fromJson(
        itineraryFixture(
          id: secondItineraryId,
          owner: otherProfileId,
          name: 'Viaje de B',
        ),
      ),
    ];
    rig.authService.emit(const AuthUser(id: otherAuthId));
    await tester.pumpAndSettle();
    expect(find.text(rig.source.name), findsNothing);
    expect(rig.budget.selectedItineraryId, secondItineraryId);
    expect(rig.service.calls, 2);
    expect(find.text('Viaje de B'), findsWidgets);
    await rig.auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Viaje de B'), findsNothing);
    expect(find.text('Simular ajuste'), findsNothing);
    expect(rig.budget.selectedItineraryId, isNull);
    expect(find.widgetWithText(FilledButton, 'Iniciar sesión'), findsOneWidget);
  });

  testWidgets(
    'el mapa general no descarta la consulta ni el filtro de Explorar',
    (tester) async {
      await mount(tester, MapTestRig(), location: '/explorar');
      await tap(tester, find.byTooltip('Filtros'));
      await tap(tester, find.widgetWithText(ChoiceChip, 'Cultura'));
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

      final estimate = rig.source.estimatedCost!;
      expect(
        find.text('Costo estimado: ${estimate.toStringAsFixed(2)} MXN'),
        findsOneWidget,
      );
      expect(find.textContaining('Costo simulado:'), findsNothing);
      await see('Agenda original');
      expect(
        find.text(rig.source.originalActivities.first.name),
        findsOneWidget,
      );

      rig.budget.selectItinerary(rig.source.id, contentRevision: Object());
      await rig.budget.requestSimulation();
      await tester.pumpAndSettle();
      expect(find.textContaining('Costo simulado:'), findsNothing);

      expect(rig.itineraries.selectItinerary(other.id), isTrue);
      await tester.pumpAndSettle();
      expect(rig.budget.simulation, isNull);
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

    await tap(
      tester,
      find.byKey(const Key('select-itinerary-$ownItineraryId')),
    );
    expect(rig.itineraries.selected, same(rig.source));
    final mapAction = find.text('Ver mapa');
    await tester.scrollUntilVisible(mapAction, 120, scrollable: verticalScroll);
    await tester.pumpAndSettle();
    expect(mapAction.hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Simular ajuste'),
      140,
      scrollable: verticalScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('Simular ajuste').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Map<String, dynamic> agendaFixture(int days, {String id = ownItineraryId}) =>
      itineraryFixture(
          id: id,
          name: id == ownItineraryId ? 'Viaje claro' : 'Otro viaje',
        )
        ..['fecha_inicio'] = '2026-11-25'
        ..['fecha_fin'] = DateTime.utc(
          2026,
          11,
          24 + days,
        ).toIso8601String().split('T').first
        ..['presupuesto'] = 300.5
        ..['itinerario_generado'] = {
          'dias': [
            for (var index = 1; index <= days; index++)
              {
                'dia': index,
                'actividades': [
                  if (index != 2)
                    {
                      'nombre': index == 1
                          ? 'Recorrido de prueba con un nombre deliberadamente largo para un teléfono estrecho'
                          : 'Actividad del día $index',
                      'categoria': 'Cultura',
                      'costo_estimado': index == 1 ? 0 : 25,
                      'descripcion':
                          '${'Texto extenso para comprobar la lectura accesible. ' * 4}$index',
                      'ubicacion': {
                        'direccion':
                            '${'Referencia amplia para una caminata por el centro. ' * 3}$index',
                      },
                    },
                ],
              },
          ],
        };

  for (final (size, scale, days) in [
    (const Size(320, 640), 1.5, 2),
    (const Size(360, 800), 1.3, 1),
    (const Size(390, 844), 1.0, 7),
    (const Size(412, 915), 1.5, 45),
  ]) {
    testWidgets(
      'jerarquía y agenda de $days días en $size al escalado $scale',
      (tester) async {
        final rig = MapTestRig(json: agendaFixture(days));
        rig.authService.emit(testAuthUser);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await mount(tester, rig, location: '/itinerarios', size: size);
        expect(find.text('Mis viajes').hitTestable(), findsOneWidget);
        expect(find.text('Crear itinerario').hitTestable(), findsOneWidget);
        expect(rig.itineraries.selected?.id, ownItineraryId);
        await tester.scrollUntilVisible(
          find.text('Agenda original'),
          120,
          scrollable: verticalScroll,
        );
        final day = find.byKey(const Key('itinerary-day'));
        expect(day, days == 1 ? findsNothing : findsOneWidget);
        final activity = find.textContaining(
          'Recorrido de prueba con un nombre',
        );
        await tester.scrollUntilVisible(
          activity,
          110,
          scrollable: verticalScroll,
        );
        await tap(tester, activity);
        final address = find.textContaining('Dirección sugerida:');
        await tester.scrollUntilVisible(
          address,
          110,
          scrollable: verticalScroll,
        );
        expect(address, findsOneWidget);
        expect(find.text('Ubicación no disponible'), findsOneWidget);
        await tap(tester, activity);
        expect(address, findsNothing);
        if (days > 1) {
          await tester.scrollUntilVisible(
            day,
            -110,
            scrollable: verticalScroll,
          );
          tester.widget<DropdownButton<int>>(day).onChanged!(1);
          await tester.pumpAndSettle();
          expect(
            find.text('Este día no tiene actividades registradas.'),
            findsOneWidget,
          );
          expect(activity, findsNothing);
        }
        expect(tester.takeException(), isNull);
        expect(rig.service.calls, 1);
      },
    );
  }

  testWidgets(
    'el listado extenso selecciona por UUID y mantiene la agenda accesible',
    (tester) async {
      final rig = MapTestRig();
      final rows = List.generate(
        23,
        (index) => UserItinerary.fromJson(
          itineraryFixture(
            id: '${(index + 1).toString().padLeft(8, '0')}-4444-4444-8444-444444444444',
            name: 'Viaje alterno $index',
          ),
        ),
      );
      rig.service.fetch = () async => rows;
      rig.authService.emit(testAuthUser);
      await mount(tester, rig, location: '/itinerarios');
      await tap(tester, find.text('Ver todos los viajes (23)'));
      await tester.scrollUntilVisible(
        find.text('Viaje alterno 22'),
        320,
        scrollable: find.descendant(
          of: find.byType(BottomSheet),
          matching: verticalScroll,
        ),
      );
      await tap(tester, find.text('Viaje alterno 22'));
      expect(rig.itineraries.selected?.id, rows.last.id);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Crear itinerario').hitTestable(), findsOneWidget);
      expect(rig.service.calls, 1);
    },
  );

  testWidgets('cambiar de viaje restablece el día sin trasladar detalles', (
    tester,
  ) async {
    final rig = MapTestRig(json: agendaFixture(7));
    final alternate = UserItinerary.fromJson(
      agendaFixture(1, id: secondItineraryId),
    );
    rig.service.fetch = () async => [rig.source, alternate];
    rig.authService.emit(testAuthUser);
    await mount(tester, rig, location: '/itinerarios');
    await tap(
      tester,
      find.byKey(const Key('select-itinerary-$ownItineraryId')),
    );
    final day = find.byKey(const Key('itinerary-day'));
    await tester.scrollUntilVisible(day, 130, scrollable: verticalScroll);
    tester.widget<DropdownButton<int>>(day).onChanged!(6);
    await tester.pumpAndSettle();
    expect(find.text('Actividad del día 7'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('select-itinerary-$secondItineraryId')),
      -150,
      scrollable: verticalScroll,
    );
    await tap(
      tester,
      find.byKey(const Key('select-itinerary-$secondItineraryId')),
    );
    await tester.scrollUntilVisible(
      find.text('Agenda original'),
      150,
      scrollable: verticalScroll,
    );
    expect(day, findsNothing);
    expect(find.textContaining('Recorrido de prueba'), findsOneWidget);
    expect(find.text('Actividad del día 7'), findsNothing);
  });

  for (final (state, content, message, action) in [
    ('planeado', null, 'Borrador', 'Abrir borrador'),
    ('generando', null, 'Confirmación pendiente', 'Consultar estado'),
    ('extraño', null, 'Estado sin confirmar', null),
    (
      'generado',
      {'dias': []},
      'La agenda guardada no contiene actividades.',
      null,
    ),
    (
      'generado',
      {'dias': 'malformado'},
      'No se pudo interpretar la agenda guardada.',
      null,
    ),
  ]) {
    testWidgets('viaje $state con $content presenta su estado real', (
      tester,
    ) async {
      final rig = MapTestRig(
        json: itineraryFixture()
          ..['estado'] = state
          ..['itinerario_generado'] = content,
      );
      rig.authService.emit(testAuthUser);
      await mount(tester, rig, location: '/itinerarios');
      if (find.textContaining(message).evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          find.textContaining(message),
          130,
          scrollable: verticalScroll,
        );
      }
      expect(find.textContaining(message), findsWidgets);
      expect(find.text('Estimación pendiente'), findsOneWidget);
      expect(find.text('Simular ajuste'), findsNothing);
      expect(find.text('Ver mapa'), findsNothing);
      if (action != null) expect(find.text(action), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'el día consultado se conserva al volver del mapa y del simulador',
    (tester) async {
      final rig = MapTestRig(json: agendaFixture(7));
      rig.authService.emit(testAuthUser);
      await mount(tester, rig, location: '/itinerarios');
      final day = find.byKey(const Key('itinerary-day'));
      await tester.scrollUntilVisible(day, 130, scrollable: verticalScroll);
      await tap(tester, day);
      await tap(tester, find.textContaining('Día 3 ·').hitTestable().last);
      expect(find.text('Actividad del día 3'), findsOneWidget);
      for (final label in ['Ver mapa', 'Simular ajuste']) {
        final action = find.text(label);
        if (action.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            action,
            -130,
            scrollable: verticalScroll,
          );
        }
        await tap(tester, action);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(day, 130, scrollable: verticalScroll);
        expect(tester.widget<DropdownButton<int>>(day).value, 2);
      }
      expect(rig.service.calls, 1);
    },
  );

  testWidgets(
    'simulación contextual cierra el acceso a datos al cambiar de cuenta',
    (tester) async {
      final rig = MapTestRig();
      await rig.prepare();
      final uri = '/presupuesto?viaje=$ownItineraryId';
      await mount(tester, rig, location: uri);
      expect(find.text(rig.source.name), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '999.75');
      await tester.pumpAndSettle();
      final request = Completer<Map<String, dynamic>>();
      rig.respond = () => request.future;
      await tester.tap(find.byKey(const Key('request-simulation')));
      await tester.pump();
      expect(rig.budget.isSimulating, isTrue);
      await rig.auth.signOut();
      request.complete(mapSimulation(rig.source));
      await tester.pumpAndSettle();
      expect(find.text(rig.source.name), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.byKey(const Key('simulation-result')), findsNothing);
      expect(rig.budget.budgetCents, 50000);
    },
  );

  for (final (budget, estimate, margin) in [
    (0, 0, 'Margen estimado: 0.00 MXN'),
    (0, 12.5, 'Excede el presupuesto: 12.50 MXN'),
    (100000000, 23.75, 'Margen estimado: 99999976.25 MXN'),
    (null, null, null),
  ]) {
    testWidgets('resumen respeta presupuesto $budget y costo $estimate', (
      tester,
    ) async {
      final json = itineraryFixture()
        ..['presupuesto'] = budget
        ..['itinerario_generado'] = {
          'dias': [
            {
              'dia': 1,
              'actividades': [
                {'nombre': 'Visita histórica', 'costo_estimado': ?estimate},
              ],
            },
          ],
        };
      final rig = MapTestRig(json: json);
      rig.authService.emit(testAuthUser);
      await mount(tester, rig, location: '/itinerarios');
      final ratio = find.byWidgetPredicate(
        (w) =>
            w is LinearProgressIndicator &&
            w.semanticsLabel == 'Proporción del presupuesto estimado',
      );
      if (margin == null) {
        expect(find.text('Presupuesto sin definir'), findsOneWidget);
        expect(find.text('Estimación pendiente'), findsOneWidget);
        expect(ratio, findsNothing);
        await tester.scrollUntilVisible(
          find.text('Visita histórica'),
          130,
          scrollable: verticalScroll,
        );
        expect(find.text('Costo estimado no disponible'), findsOneWidget);
      } else {
        expect(find.text(margin), findsOneWidget);
        expect(
          tester.widget<LinearProgressIndicator>(ratio).value,
          inInclusiveRange(0, 1),
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('un borrador confirmado deja disponible crear otro viaje', (
    tester,
  ) async {
    final rig = MapTestRig(
      json: itineraryFixture(generated: false)..['estado'] = 'planeado',
    );
    var inserts = 0;
    rig.service
      ..findDraft = (_, _) async {
        return rig.source;
      }
      ..insertDraft = (_, _) async {
        inserts++;
        return secondItineraryId;
      };
    rig.authService.emit(testAuthUser);
    final router = await mount(tester, rig, location: '/itinerarios');
    await tester.scrollUntilVisible(
      find.text('Abrir borrador'),
      120,
      scrollable: verticalScroll,
    );
    await tap(tester, find.text('Abrir borrador'));
    expect(find.text('Generar desde este borrador'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Crear itinerario'),
      -130,
      scrollable: verticalScroll,
    );
    await tap(tester, find.text('Crear itinerario'));
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      '/itinerarios/crear',
    );
    expect(find.text('Planifica tu viaje'), findsOneWidget);
    expect(find.text('Generar desde este borrador'), findsNothing);
    expect(inserts, 0);
    expect(rig.itineraries.itineraries.single.id, ownItineraryId);
  });

  testWidgets('la ruta con ver espera la carga y elige el UUID propio', (
    tester,
  ) async {
    final rig = MapTestRig();
    final alternate = UserItinerary.fromJson(
      itineraryFixture(id: secondItineraryId, name: 'Viaje solicitado'),
    );
    final pending = Completer<List<UserItinerary>>();
    rig.service.fetch = () => pending.future;
    rig.authService.emit(testAuthUser);
    await mount(
      tester,
      rig,
      location: '/itinerarios?ver=$secondItineraryId',
      settle: false,
    );
    expect(rig.itineraries.selected, isNull);
    pending.complete([rig.source, alternate]);
    await tester.pumpAndSettle();
    expect(rig.itineraries.selected?.id, secondItineraryId);
    expect(find.text('Viaje solicitado'), findsWidgets);
  });

  testWidgets(
    'el alta incierta mantiene Continuar solicitud sin un segundo INSERT',
    (tester) async {
      final rig = MapTestRig();
      rig.authService.emit(testAuthUser);
      final router = await mount(tester, rig, location: '/itinerarios');
      var inserts = 0;
      rig.service.insertDraft = (_, _) async {
        inserts++;
        throw const ItineraryServiceException(ItineraryFailure.outcomeUnknown);
      };
      await rig.itineraries.submitDraft(
        ItineraryDraft(
          name: 'Viaje de prueba',
          start: DateTime(2026, 11, 30),
          end: DateTime(2026, 11, 30),
          budgetCents: 10050,
          interests: ['Cultura'],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Crear itinerario'), findsNothing);
      await tap(tester, find.text('Continuar solicitud'));
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/itinerarios/crear',
      );
      expect(find.text('Resultado pendiente de confirmar'), findsOneWidget);
      expect(find.text('Consultar estado'), findsOneWidget);
      expect(find.text('Planifica tu viaje'), findsNothing);
      expect(inserts, 1);
      expect(rig.itineraries.draftId, isNull);
    },
  );

  testWidgets('la confirmación tardía conserva B hasta que el usuario abre A', (
    tester,
  ) async {
    final rig = MapTestRig();
    final planned = UserItinerary.fromJson(
      itineraryFixture(generated: false)..['estado'] = 'planeado',
    );
    final another = UserItinerary.fromJson(
      itineraryFixture(id: secondItineraryId, name: 'Viaje B'),
    );
    final completed = UserItinerary.fromJson(
      itineraryFixture(name: 'Viaje A confirmado'),
    );
    final request = Completer<void>();
    final invoked = <String>[];
    rig.service.fetch = () async => [planned, another];
    rig.service.findDraft = (_, _) async => planned;
    rig.service.invokeGeneration = (_, id, _) {
      invoked.add(id);
      return request.future;
    };
    rig.authService.emit(testAuthUser);
    final router = await mount(tester, rig, location: '/itinerarios');
    expect(rig.itineraries.canOpenDraft(planned), isTrue);
    await rig.itineraries.openDraft(planned);
    expect(
      rig.itineraries.creation,
      ItineraryCreationStatus.retryable,
      reason: rig.itineraries.creationMessage,
    );
    final generation = rig.itineraries.retryGeneration();
    await tester.pumpAndSettle();
    expect(
      rig.itineraries.creation,
      ItineraryCreationStatus.requesting,
      reason: rig.itineraries.creationMessage,
    );
    expect(find.text('Continuar solicitud'), findsOneWidget);
    expect(invoked, [planned.id]);
    await tap(
      tester,
      find.byKey(const Key('select-itinerary-$secondItineraryId')),
    );
    rig.service.findDraft = (_, _) async => completed;
    request.complete();
    await generation;
    await tester.pumpAndSettle();
    expect(rig.itineraries.selected?.id, secondItineraryId);
    await tap(tester, find.text('Ver mi itinerario'));
    expect(router.routeInformationProvider.value.uri.path, '/itinerarios');
    expect(rig.itineraries.selected, same(completed));
    expect(find.text('Viaje A confirmado'), findsWidgets);
  });

  testWidgets(
    'un UUID ausente o de otra cuenta da el mismo aviso y conserva la selección',
    (tester) async {
      final rig = MapTestRig();
      await rig.prepare();
      final other = UserItinerary.fromJson(
        itineraryFixture(
          id: secondItineraryId,
          owner: otherProfileId,
          name: 'Nombre privado',
        ),
      );
      final router = await mount(
        tester,
        rig,
        location: '/itinerarios?ver=77777777-7777-4777-8777-777777777777',
      );
      expect(
        find.text('El itinerario solicitado no está disponible.'),
        findsOneWidget,
      );
      expect(rig.itineraries.selected, same(rig.source));
      router.go('/itinerarios?ver=${other.id}');
      await tester.pumpAndSettle();
      expect(
        find.text('El itinerario solicitado no está disponible.'),
        findsOneWidget,
      );
      expect(find.text(other.name), findsNothing);
      expect(rig.itineraries.selected, same(rig.source));
      expect(rig.service.calls, 1);
    },
  );

  testWidgets(
    'una selección explícita más reciente invalida ver durante una recarga',
    (tester) async {
      final rig = MapTestRig();
      final alternate = UserItinerary.fromJson(
        itineraryFixture(id: secondItineraryId),
      );
      rig.service.fetch = () async => [rig.source, alternate];
      await rig.prepare();
      final router = await mount(tester, rig, location: '/itinerarios');
      final pending = Completer<List<UserItinerary>>();
      rig.service.fetch = () => pending.future;
      final refresh = rig.itineraries.load();
      router.go('/itinerarios?ver=${alternate.id}');
      await tester.pump();
      // El viajero ratifica el viaje que ya aparecía seleccionado.
      await tester.tap(
        find.byKey(const Key('select-itinerary-$ownItineraryId')),
      );
      pending.complete([rig.source, alternate]);
      await refresh;
      await tester.pumpAndSettle();
      expect(rig.itineraries.selected, same(rig.source));
      expect(
        find.text('El itinerario solicitado no está disponible.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'ver se invalida al cambiar de sesión antes de completar la consulta',
    (tester) async {
      final rig = MapTestRig();
      rig.authService.fetchProfile = (id) async => UserProfile.fromJson(
        profileFixture(authId: id)
          ..['id'] = id == testAuthId ? testProfileId : otherProfileId,
      );
      rig.authService.emit(testAuthUser);
      final pending = Completer<List<UserItinerary>>();
      rig.service.fetch = () => pending.future;
      await mount(
        tester,
        rig,
        location: '/itinerarios?ver=$ownItineraryId',
        settle: false,
      );
      expect(rig.service.calls, 1);
      final accountB = UserItinerary.fromJson(
        itineraryFixture(owner: otherProfileId, id: secondItineraryId),
      );
      rig.service.fetch = () async => [accountB];
      rig.authService.emit(const AuthUser(id: otherAuthId));
      pending.complete([rig.source]);
      await tester.pumpAndSettle();
      expect(rig.itineraries.itineraries.single, same(accountB));
      expect(rig.itineraries.selected, isNull);
      expect(find.text(rig.source.name), findsNothing);
      expect(
        find.text('El itinerario solicitado no está disponible.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'estado histórico legible ofrece mapa pero rechaza simulación y generación',
    (tester) async {
      final rig = MapTestRig(
        json: mapItineraryFixture(count: 1)..['estado'] = null,
      );
      rig.authService.emit(testAuthUser);
      await mount(tester, rig, location: '/itinerarios');
      expect(find.text('Ver mapa'), findsOneWidget);
      expect(find.text('Simular ajuste'), findsNothing);
      expect(find.text('Abrir borrador'), findsNothing);
      expect(rig.itineraries.canOpenDraft(rig.source), isFalse);
      expect(rig.budget.selectedItineraryId, isNull);
      await tester.scrollUntilVisible(
        find.text('Actividad sintética 1'),
        100,
        scrollable: verticalScroll,
      );
      expect(find.text('Actividad sintética 1'), findsOneWidget);
    },
  );

  testWidgets('continuar un viaje desde Inicio conserva su UUID explícito', (
    tester,
  ) async {
    final rig = MapTestRig();
    await rig.prepare();
    final router = await mount(tester, rig);
    final trip = find.text(rig.source.name);
    await tester.scrollUntilVisible(trip, 130, scrollable: verticalScroll);
    await tap(tester, trip);
    final location = router.routeInformationProvider.value.uri;
    expect(location.path, '/itinerarios');
    expect(location.queryParameters['ver'], rig.source.id);
    expect(rig.itineraries.selected, same(rig.source));
    expect(rig.service.calls, 1);
  });

  testWidgets(
    'selectores de fecha usan hoy local, exigen fin >= inicio, validan cambio de día y conservan históricos',
    (tester) async {
      var localClock = DateTime(2026, 12, 1, 23, 30);
      final authService = FakeAuthService()..user = testAuthUser;
      final auth = AuthController(authService);
      final budget = BudgetController();
      final location = FakeDeviceLocationService();
      final historical = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Viaje histórico 2024')
          ..['fecha_inicio'] = '2024-05-01'
          ..['fecha_fin'] = '2024-05-03',
      );
      var inserts = 0;
      final service = FakeItineraryService();
      service.fetch = () async => [historical];
      service.insertDraft = (_, _) async {
        inserts++;
        return secondItineraryId;
      };
      final controller = ItineraryController(
        authController: auth,
        budgetController: budget,
        itineraryService: service,
        locationService: location,
        clock: () => localClock,
      );
      final router = buildViexRouter(
        authController: auth,
        budgetController: budget,
        itineraryController: controller,
        clock: () => localClock,
      );
      addTearDown(() async {
        router.dispose();
        controller.dispose();
        budget.dispose();
        auth.dispose();
        await authService.close();
      });

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      router.go('/itinerarios');
      await tester.pumpAndSettle();

      // Itinerarios históricos con fechas pasadas siguen visibles y seleccionables.
      expect(find.text('Viaje histórico 2024'), findsWidgets);
      expect(find.textContaining('1/5/2024 – 3/5/2024'), findsWidgets);

      await tap(tester, find.text('Crear itinerario'));
      await tester.enterText(find.byType(TextFormField).at(0), 'Nuevo viaje');
      await tap(tester, find.text('Cultura'));
      await tester.enterText(find.byType(TextFormField).at(1), '400');

      // El selector de Inicio tiene como fecha mínima el día local (2026-12-01).
      await tap(tester, find.textContaining('Inicio').first);
      var picker = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(picker.firstDate, DateTime(2026, 12, 1));
      final startDay = DateTime(2026, 12, 1);
      picker.onDateChanged(startDay);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Aceptar'));

      // El selector de Finalización exige >= fecha de inicio seleccionada.
      await tap(tester, find.textContaining('Finalización').first);
      picker = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(picker.firstDate, startDay);
      picker.onDateChanged(startDay);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Aceptar'));

      await tap(tester, find.text('Revisar preferencias'));
      expect(find.text('Resumen del viaje'), findsOneWidget);

      // Si el dispositivo cambia de día antes de generar, se bloquea GPS e INSERT.
      localClock = DateTime(2026, 12, 2, 0, 5);
      await tap(tester, find.widgetWithText(FilledButton, 'Generar itinerario'));
      expect(find.text('Planifica tu viaje'), findsOneWidget);
      expect(
        find.text('La fecha de inicio debe ser hoy o posterior'),
        findsOneWidget,
      );
      expect(location.reads, 0);
      expect(inserts, 0);
    },
  );

  testWidgets(
    'pulsación prolongada fuera del modal no activa selección; en el modal permite seleccionar, cancelar y eliminar múltiples viajes',
    (tester) async {
      const thirdId = '77777777-7777-4777-8777-777777777777';
      final first = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Viaje Alfa'),
      );
      final second = UserItinerary.fromJson(
        itineraryFixture(id: secondItineraryId, name: 'Viaje Beta'),
      );
      final third = UserItinerary.fromJson(
        itineraryFixture(id: thirdId, name: 'Viaje Gamma'),
      );
      final rig = MapTestRig();
      final deletedBatches = <List<String>>[];
      rig.service.fetch = () async => [first, second, third];
      rig.service.removeItineraries = (_, ids) async {
        deletedBatches.add(ids);
        return ids;
      };
      rig.authService.emit(testAuthUser);
      await mount(tester, rig, location: '/itinerarios');

      // Selecciona Viaje Alfa como activo.
      await tap(tester, find.byKey(const Key('select-itinerary-$ownItineraryId')));
      expect(rig.itineraries.selected?.id, ownItineraryId);

      // Pulsación prolongada fuera del modal no activa modo selección.
      await tester.longPress(
        find.byKey(const Key('select-itinerary-$ownItineraryId')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('selected-itineraries-count')), findsNothing);
      expect(find.byKey(const Key('delete-selected-itineraries')), findsNothing);

      // Abrir modal «Todos los viajes».
      await tap(tester, find.byKey(const Key('open-all-trips')));
      expect(find.text('Todos los viajes'), findsOneWidget);

      // Navegación habitual cuando no está activo el modo de selección.
      await tap(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$secondItineraryId')),
        ),
      );
      expect(find.byType(BottomSheet), findsNothing);
      expect(rig.itineraries.selected?.id, secondItineraryId);

      // Reabrir modal y activar selección múltiple con pulsación prolongada.
      await tap(tester, find.byKey(const Key('open-all-trips')));
      await tester.longPress(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$ownItineraryId')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 seleccionado'), findsOneWidget);
      expect(find.byKey(const Key('delete-selected-itineraries')), findsOneWidget);

      // Resaltado visual del ítem seleccionado.
      final selectedCard = tester.widget<Card>(
        find
            .ancestor(
              of: find.descendant(
                of: find.byType(BottomSheet),
                matching: find.byKey(const Key('select-itinerary-$ownItineraryId')),
              ),
              matching: find.byType(Card),
            )
            .first,
      );
      expect(selectedCard.color, ViexPalette.sky);

      // Pulsaciones normales seleccionan y deseleccionan otros itinerarios.
      final thirdTile = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byKey(const Key('select-itinerary-$thirdId')),
      );
      await tap(tester, thirdTile);
      expect(find.text('2 seleccionados'), findsOneWidget);
      await tap(tester, thirdTile);
      expect(find.text('1 seleccionado'), findsOneWidget);

      // Cancelar sale del modo selección y restaura navegación normal.
      await tap(tester, find.byKey(const Key('cancel-itinerary-selection')));
      expect(find.byKey(const Key('selected-itineraries-count')), findsNothing);
      await tap(tester, thirdTile);
      expect(find.byType(BottomSheet), findsNothing);
      expect(rig.itineraries.selected?.id, thirdId);

      // Seleccionar Viaje Alfa y Viaje Gamma (incluido el activo), cancelar diálogo y luego confirmar.
      await tap(tester, find.byKey(const Key('open-all-trips')));
      await tester.longPress(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$ownItineraryId')),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, thirdTile);
      expect(find.text('2 seleccionados'), findsOneWidget);

      // Cancelar el diálogo de confirmación no llama al servicio.
      await tap(tester, find.byKey(const Key('delete-selected-itineraries')));
      expect(find.text('¿Eliminar 2 itinerarios?'), findsOneWidget);
      await tap(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancelar'),
        ),
      );
      expect(deletedBatches, isEmpty);

      // Confirmar eliminación borra realmente vía servicio, actualiza lista, contador y activo.
      await tap(tester, find.byKey(const Key('delete-selected-itineraries')));
      await tap(tester, find.byKey(const Key('confirm-delete-itineraries')));
      expect(deletedBatches.single, containsAll([ownItineraryId, thirdId]));
      expect(rig.itineraries.itineraries.map((r) => r.id), [secondItineraryId]);
      expect(rig.itineraries.selected?.id, secondItineraryId);
      expect(find.byKey(const Key('selected-itineraries-count')), findsNothing);
      expect(find.text('1 viaje · Mantén presionado para seleccionar'), findsOneWidget);

      await tap(tester, find.byTooltip('Cerrar'));
      expect(find.text('Ver todos los viajes (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'error del Backend y operación duplicada en modal conservan itinerarios reales',
    (tester) async {
      final first = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Viaje Alfa'),
      );
      final second = UserItinerary.fromJson(
        itineraryFixture(id: secondItineraryId, name: 'Viaje Beta'),
      );
      final rig = MapTestRig();
      final pending = Completer<List<String>>();
      rig.service.fetch = () async => [first, second];
      rig.service.removeItineraries = (_, _) => pending.future;
      rig.authService.emit(testAuthUser);
      await mount(tester, rig, location: '/itinerarios');

      await tap(tester, find.byKey(const Key('open-all-trips')));
      await tester.longPress(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$ownItineraryId')),
        ),
      );
      await tester.pumpAndSettle();

      await tap(tester, find.byKey(const Key('delete-selected-itineraries')));
      await tester.tap(find.byKey(const Key('confirm-delete-itineraries')));
      await tester.pump();
      await tester.pump();

      // Durante la operación en curso, el botón Eliminar está deshabilitado y no duplica llamadas.
      final deleteButton = tester.widget<FilledButton>(
        find.byKey(const Key('delete-selected-itineraries')),
      );
      expect(deleteButton.onPressed, isNull);
      expect(rig.service.deleteCalls, 1);

      pending.completeError(
        const ItineraryServiceException(ItineraryFailure.forbidden),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('itinerary-delete-error')), findsOneWidget);
      expect(
        find.text('Tu sesión no tiene autorización para eliminar itinerarios.'),
        findsOneWidget,
      );
      expect(rig.itineraries.itineraries.length, 2);
      expect(find.text('1 seleccionado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'aislamiento entre usuarios en modal y diseño sin desbordes a 150% en pantalla estrecha',
    (tester) async {
      final first = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Viaje de cuenta A'),
      );
      final second = UserItinerary.fromJson(
        itineraryFixture(
          id: secondItineraryId,
          name: 'Segundo viaje con título extenso para prueba accesible',
        ),
      );
      final rig = MapTestRig();
      rig.authService.fetchProfile = (id) async => UserProfile.fromJson(
        profileFixture(authId: id)
          ..['id'] = id == testAuthId ? testProfileId : otherProfileId,
      );
      rig.service.fetch = () async => [first, second];
      rig.authService.emit(testAuthUser);

      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(
        tester,
        rig,
        location: '/itinerarios',
        size: const Size(320, 640),
      );

      await tap(tester, find.byKey(const Key('open-all-trips')));
      await tester.longPress(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$ownItineraryId')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 seleccionado'), findsOneWidget);
      expect(find.byKey(const Key('delete-selected-itineraries')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Cambio de cuenta con el modal abierto bloquea datos de A.
      rig.service.fetch = () async => [
        UserItinerary.fromJson(
          itineraryFixture(
            id: secondItineraryId,
            owner: otherProfileId,
            name: 'Viaje de cuenta B',
          ),
        ),
      ];
      rig.authService.emit(const AuthUser(id: otherAuthId));
      await tester.pumpAndSettle();
      expect(find.text('La sesión cambió.'), findsOneWidget);
      expect(find.text('Viaje de cuenta A'), findsNothing);
    },
  );

  testWidgets(
    'eliminación parcial en modal actualiza solo confirmados, cambia activo y conserva pendiente marcado',
    (tester) async {
      const thirdId = '77777777-7777-4777-8777-777777777777';
      final first = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Viaje Alfa'),
      );
      final second = UserItinerary.fromJson(
        itineraryFixture(id: secondItineraryId, name: 'Viaje Beta'),
      );
      final third = UserItinerary.fromJson(
        itineraryFixture(id: thirdId, name: 'Viaje Gamma'),
      );
      final rig = MapTestRig();
      rig.service.fetch = () async => [first, second, third];
      rig.service.removeItineraries = (_, _) async => [ownItineraryId];
      rig.authService.emit(testAuthUser);
      await mount(tester, rig, location: '/itinerarios');

      await tap(tester, find.byKey(const Key('select-itinerary-$ownItineraryId')));
      expect(rig.itineraries.selected?.id, ownItineraryId);

      await tap(tester, find.byKey(const Key('open-all-trips')));
      await tester.longPress(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$ownItineraryId')),
        ),
      );
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$secondItineraryId')),
        ),
      );
      expect(find.text('2 seleccionados'), findsOneWidget);

      await tap(tester, find.byKey(const Key('delete-selected-itineraries')));
      await tap(tester, find.byKey(const Key('confirm-delete-itineraries')));

      expect(rig.itineraries.itineraries.map((r) => r.id), [
        secondItineraryId,
        thirdId,
      ]);
      expect(rig.itineraries.selected?.id, secondItineraryId);
      expect(find.text('1 seleccionado'), findsOneWidget);
      expect(find.byKey(const Key('itinerary-delete-error')), findsOneWidget);
      expect(find.textContaining('1 de 2'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$ownItineraryId')),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byKey(const Key('select-itinerary-$secondItineraryId')),
        ),
        findsOneWidget,
      );
      await tap(tester, find.byKey(const Key('cancel-itinerary-selection')));
      await tap(tester, find.byTooltip('Cerrar'));
      expect(find.text('Ver todos los viajes (2)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
