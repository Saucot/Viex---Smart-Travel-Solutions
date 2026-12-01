import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viex/main.dart';
import 'package:viex/views/map_view.dart';

import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/commercial_experience_fixture.dart';
import '../fixtures/map_itinerary_fixture.dart';

void main() {
  testWidgets(
    'siete actividades sin coordenadas conservan mapa y lista desplazable',
    (tester) async {
      final r = MapTestRig();
      addTearDown(r.dispose);
      await r.prepare();
      final markerCounts = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              mapCanvasBuilder: (_, markers) {
                markerCounts.add(markers.length);
                return const ColoredBox(
                  color: Colors.blueGrey,
                  child: Text('Mapa simulado'),
                );
              },
            ),
          ),
        ),
      );
      expect(find.text('Mapa simulado'), findsOneWidget);
      expect(
        find.text('7 actividades originales · 0 ubicaciones disponibles'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('map-no-coordinates')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Actividad sintética 7'),
        150,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Actividad sintética 7'), findsOneWidget);
      expect(find.textContaining('Ubicación no disponible'), findsWidgets);
      expect(markerCounts.every((count) => count == 0), isTrue);
      expect(find.textContaining('Punto técnico'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('lista y capa simulada actualizan estados, descarte y logout', (
    tester,
  ) async {
    final r = MapTestRig(
      json: mapItineraryFixture(count: 2, coordinates: true),
      approveFixtures: true,
    );
    addTearDown(r.dispose);
    await r.prepare();
    await r.budget.requestSimulation();
    final markerCounts = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapView(
            controller: r.map,
            mapCanvasBuilder: (_, markers) {
              markerCounts.add(markers.length);
              return const Text('Mapa simulado');
            },
          ),
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.textContaining('Retirada · simulación no guardada'),
      100,
      scrollable: find.byType(Scrollable),
    );
    expect(
      find.textContaining('Retirada · simulación no guardada'),
      findsOneWidget,
    );
    r.budget.discardSimulation();
    await tester.pump();
    expect(
      find.textContaining('Retirada · simulación no guardada'),
      findsNothing,
    );
    expect(
      r.map.activities.every((a) => a.stateLabel.contains('Original')),
      isTrue,
    );
    await r.auth.signOut();
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Selecciona un itinerario propio'),
      findsOneWidget,
    );
    expect(find.textContaining('Actividad sintética'), findsNothing);
    expect(markerCounts.last, 0);
    expect(find.textContaining('Punto técnico'), findsNothing);
  });

  testWidgets('inconsistencia muestra aviso, no estados falsos', (
    tester,
  ) async {
    final r = MapTestRig(json: mapItineraryFixture(count: 2));
    addTearDown(r.dispose);
    await r.prepare();
    r.respond = () async {
      final response = mapSimulation(r.source);
      (response['actividades_retiradas'] as List).first['actividad_id'] =
          'desconocida';
      return response;
    };
    await r.budget.requestSimulation();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapView(
            controller: r.map,
            mapCanvasBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('map-inconsistency')), findsOneWidget);
    expect(
      find.textContaining('Retirada · simulación no guardada'),
      findsNothing,
    );
  });

  testWidgets(
    'presupuesto abre /mapa con la misma selección, sin otra sesión',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final r = MapTestRig();
      addTearDown(r.dispose);
      await r.prepare();
      final router = buildViexRouter(
        budgetController: r.budget,
        authController: r.auth,
        itineraryController: r.itineraries,
        mapController: r.map,
        mapCanvasBuilder: (_, markers) =>
            Text('Marcadores sintéticos: ${markers.length}'),
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      router.go('/presupuesto');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('open-itinerary-map')));
      await tester.tap(find.byKey(const Key('open-itinerary-map')));
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/mapa',
      );
      expect(find.text('Mapa VIEX'), findsOneWidget);
      expect(
        tester.widget<MapView>(find.byType(MapView)).controller,
        same(r.map),
      );
      expect(find.text('Marcadores sintéticos: 0'), findsOneWidget);
      expect(find.textContaining('Punto técnico'), findsNothing);
      expect(r.authService.loginCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'el mapa original protege marcadores y rótulos tras una simulación',
    (tester) async {
      final rig = MapTestRig(
        json: mapItineraryFixture(count: 2, coordinates: true),
        approveFixtures: true,
      );
      addTearDown(rig.dispose);
      await rig.prepare();
      await rig.budget.requestSimulation();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: rig.map,
              originalOnly: true,
              expectedItineraryId: rig.source.id,
              mapCanvasBuilder: (_, markers) => Column(
                children: [
                  for (final item in markers)
                    Text(markerOptionsFor(item).textField!),
                ],
              ),
            ),
          ),
        ),
      );
      expect(
        find.text('2 actividades originales · 2 ubicaciones disponibles'),
        findsOneWidget,
      );
      expect(find.textContaining('sin simulación vigente'), findsNothing);
      expect(
        find.textContaining('Comparación con la versión consultada'),
        findsNothing,
      );
      expect(find.textContaining('simulación no guardada'), findsNothing);
      expect(find.textContaining(' · Original'), findsNWidgets(2));
    },
  );

  testWidgets(
    'navegación completa de C68: /itinerarios -> /mapa -> selección -> ficha /comercio/:id y regreso',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final r = MapTestRig(
        json: c68ItineraryRowFixture(),
        catalogService: FakeCommercialCatalog([c68CommercialPlace()]),
        experienceService: FakeCommercialExperienceService([
          c68CommercialExperience(),
        ]),
      );
      addTearDown(r.dispose);
      await r.prepare();

      final router = buildViexRouter(
        budgetController: r.budget,
        authController: r.auth,
        itineraryController: r.itineraries,
        mapController: r.map,
        catalog: r.catalog,
        experiences: r.experiences,
        itineraryMapBuilder: (_, _) => const ColoredBox(
          color: Colors.blueGrey,
          child: Text('Superficie Mapbox simulada'),
        ),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      router.go('/itinerarios');
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Galería creativa'), 120);
      await tester.tap(find.text('Galería creativa'));
      await tester.pumpAndSettle();
      expect(find.text('Ubicación disponible en el mapa'), findsOneWidget);

      await tester.drag(
        find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Ver mapa'));
      await tester.tap(find.text('Ver mapa'));
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/mapa',
      );
      expect(
        find.text('1 actividades originales · 1 ubicaciones disponibles'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Ubicación comercial verificada'),
        findsOneWidget,
      );

      final firstTitle = find.text('Galería creativa').first;
      await tester.ensureVisible(firstTitle);
      await tester.pumpAndSettle();
      await tester.tap(firstTitle);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map-selected-marker')), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('map-open-commercial-$c68CommerceId')),
      );
      await tester.tap(
        find.byKey(const Key('map-open-commercial-$c68CommerceId')),
      );
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/comercio/$c68CommerceId',
      );
      expect(find.text('Taller Luz del Desierto'), findsOneWidget);
      expect(find.text('Galería creativa'), findsOneWidget);
      expect(find.text('Volver al mapa'), findsOneWidget);

      await tester.ensureVisible(find.text('Volver al mapa'));
      await tester.tap(find.text('Volver al mapa'));
      await tester.pumpAndSettle();

      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/mapa',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'selección de marcador con múltiples experiencias soporta escala de texto 150% sin desbordamiento',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final json = c68ItineraryRowFixture();
      rawMapActivities(json).add({
        'actividad_id': 'dia-1-actividad-2',
        'nombre': 'Taller de cerámica',
        'categoria': 'Cultura',
        'costo_estimado': 120,
        'comercio_id': c68CommerceId,
        'experiencia_id': '18a84863-cdbd-47af-9846-a70442f28499',
        'ubicacion': {
          'nombre_lugar': 'Taller Luz del Desierto',
          'direccion':
              'Referencia: Boulevard Forjadores, S/N, Brittingham, 35030, Gómez Palacio, Durango, México',
          'municipio': 'Gómez Palacio',
          'latitud': c68Latitude,
          'longitud': c68Longitude,
        },
      });
      final r = MapTestRig(
        json: json,
        catalogService: FakeCommercialCatalog([c68CommercialPlace()]),
      );
      addTearDown(r.dispose);
      await r.prepare();
      await tester.pump();

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: MapView(
                controller: r.map,
                originalOnly: true,
                mapCanvasBuilder: (_, _) => const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );

      final firstTitle = find.text('Galería creativa').first;
      await tester.ensureVisible(firstTitle);
      await tester.pumpAndSettle();
      await tester.tap(firstTitle);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('map-selected-marker')), findsOneWidget);
      expect(find.text('Ver establecimiento'), findsWidgets);
      expect(find.text('Ver todos'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mapa simulado muestra actividad sugerida con sustitución, navega al comercio y soporta texto al 150%',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final r = MapTestRig(
        json: mapItineraryFixture(count: 2, explicitIds: true),
        catalogService: FakeCommercialCatalog([c68CommercialPlace()]),
        experienceService: FakeCommercialExperienceService([
          c68CommercialExperience(),
        ]),
      );
      r.respond = () async => mapSimulationWithSubstitutions(r.source);
      addTearDown(r.dispose);
      await r.prepare();
      await r.budget.requestSimulation();

      final router = buildViexRouter(
        budgetController: r.budget,
        authController: r.auth,
        itineraryController: r.itineraries,
        mapController: r.map,
        catalog: r.catalog,
        experiences: r.experiences,
        itineraryMapBuilder: (_, _) => const ColoredBox(
          color: Colors.blueGrey,
          child: Text('Mapa simulado'),
        ),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
        ),
      );
      router.go('/mapa?viaje=${r.source.id}');
      await tester.pumpAndSettle();

      expect(
        find.text(
          '2 actividades en simulación (1 conservadas, 1 sugeridas · 1 retiradas) · 1 ubicaciones disponibles',
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.textContaining('Sustituida por: Galería creativa'),
        120,
        scrollable: find.byType(Scrollable),
      );
      expect(
        find.textContaining('Sustituida por: Galería creativa'),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.text('Galería creativa'),
        120,
        scrollable: find.byType(Scrollable),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Sustituye a: Actividad sintética 2'),
        findsOneWidget,
      );

      await tester.tap(find.text('Galería creativa').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('map-open-commercial-$c68CommerceId')),
        -120,
        scrollable: find.byType(Scrollable),
      );
      await tester.ensureVisible(
        find.byKey(const Key('map-open-commercial-$c68CommerceId')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map-selected-marker')), findsOneWidget);
      expect(
        find.byKey(const Key('map-open-commercial-$c68CommerceId')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('map-open-commercial-$c68CommerceId')),
      );
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/comercio/$c68CommerceId',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
