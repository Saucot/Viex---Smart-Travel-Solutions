import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viex/main.dart';
import 'package:viex/views/map_view.dart';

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
}
