import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:viex/controllers/itinerary_map_controller.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/itinerary_activity.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/views/map_view.dart';

import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/commercial_experience_fixture.dart';
import '../fixtures/itinerary_fixture.dart';
import '../fixtures/map_itinerary_fixture.dart';

// Dobles del SDK: prueban las llamadas/cancelación, no el renderizado Android.
class _Points implements PointAnnotationManager {
  int overlapCalls = 0;
  List<PointAnnotationOptions> added = [];
  @override
  Future<void> setTextAllowOverlap(bool value) async {
    overlapCalls++;
  }

  @override
  Future<List<PointAnnotation?>> createMulti(
    List<PointAnnotationOptions> options,
  ) async {
    added = options;
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Annotations implements AnnotationManager {
  final points = _Points();
  int createCalls = 0;
  Completer<PointAnnotationManager>? pending;
  @override
  Future<PointAnnotationManager> createPointAnnotationManager({
    String? id,
    String? below,
  }) async {
    createCalls++;
    return pending == null ? points : pending!.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ScaleBar implements ScaleBarSettingsInterface {
  ScaleBarSettings? lastSettings;
  int updateCalls = 0;

  @override
  Future<void> updateSettings(ScaleBarSettings settings) async {
    updateCalls++;
    lastSettings = settings;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Map implements MapboxMap {
  @override
  final _Annotations annotations = _Annotations();
  @override
  final _ScaleBar scaleBar = _ScaleBar();
  List<Point> fitted = [];
  final applied = <CameraOptions>[];
  Completer<CameraOptions>? pendingFit;
  @override
  Future<CameraOptions> cameraForCoordinatesPadding(
    List<Point> coordinates,
    CameraOptions camera,
    MbxEdgeInsets? padding,
    double? maxZoom,
    ScreenCoordinate? offset,
  ) async {
    fitted = coordinates;
    return pendingFit == null ? CameraOptions(zoom: 12) : pendingFit!.future;
  }

  @override
  Future<void> setCamera(CameraOptions camera) async {
    applied.add(camera);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  MapTestRig rig({
    String destination = 'Torreón, Coahuila',
    bool coordinates = false,
    bool approve = false,
  }) {
    final r = MapTestRig(
      json: mapItineraryFixture(coordinates: coordinates)
        ..['destino'] = destination,
      approveFixtures: approve,
    );
    addTearDown(r.dispose);
    return r;
  }

  for (final destination in [
    'Torreón, Coahuila',
    ' TORREON , COAHUILA ',
    'Torreón, Coahuila, México',
    'torreon coahuila de zaragoza mexico',
  ]) {
    test('referencia urbana acreditada para $destination', () {
      final target = MapCameraTarget.resolve(destination, const []);
      expect(target, same(MapCameraTarget.torreon));
      expect(target.latitude, 25.54389);
      expect(target.longitude, -103.41898);
      expect(target.zoom, 11);
      expect(target.kind, MapCameraKind.destination);
      expect(target.label, contains('no ubica actividades'));
    });
  }

  for (final destination in [
    'Saltillo, Coahuila',
    'Torreón, Chihuahua',
    'Torreón, Coahuila, Estados Unidos',
    'Torreón',
    '',
    null,
  ]) {
    test('fallback explícito, no geocodifica $destination', () {
      final target = MapCameraTarget.resolve(destination, const []);
      expect(target, same(MapCameraTarget.regional));
      expect(target.zoom, 8);
      expect(target.label, contains('No representa la ubicación del destino'));
    });
  }

  test('marcadores aceptados tienen prioridad sobre destino; rango solo no acredita', () {
    // Coordenadas sintéticas de pruebas, no un establecimiento.
    const activity = ItineraryActivity(
      id: 'fixture',
      positionalId: false,
      name: 'Actividad sintética',
      cost: 0,
      protected: false,
      latitude: 25,
      longitude: -103,
    );
    final accepted = MapCameraTarget.resolve('Torreón, Coahuila', [
      const MappedActivity(activity, MapActivityState.kept, true),
    ]);
    expect(accepted.kind, MapCameraKind.verifiedActivities);
    expect(accepted.latitude, 25);
    expect(accepted.longitude, -103);
    expect(
      MapCameraTarget.resolve('Torreón, Coahuila', [
        const MappedActivity(activity, MapActivityState.kept, false),
      ]),
      same(MapCameraTarget.torreon),
    );
  });

  testWidgets(
    'siete actividades sin coordenadas: viewport Torreón y cero anotaciones',
    (tester) async {
      final r = rig();
      await r.prepare();
      CameraViewportState? initial;
      Future<void> Function(MapboxMap)? created;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              nativeMapBuilder: (viewport, onCreated) {
                initial = viewport;
                created = onCreated;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      expect(initial!.center!.coordinates.lng, -103.41898);
      expect(initial!.center!.coordinates.lat, 25.54389);
      expect(initial!.zoom, 11);
      expect(r.map.activities, hasLength(7));
      expect(
        r.map.activities.every(
          (a) => a.activity.latitude == null && a.activity.longitude == null,
        ),
        isTrue,
      );
      expect(r.map.markers, isEmpty);
      expect(find.byKey(const Key('map-no-coordinates')), findsOneWidget);
      final map = _Map();
      await created!(map);
      expect(map.annotations.points.added, isEmpty);
      expect(map.fitted, isEmpty);
      expect(
        map.applied,
        isEmpty,
      ); // La posición inicial la establece viewport.
    },
  );

  testWidgets(
    'sin selección mantiene referencia regional y petición de selección',
    (tester) async {
      final r = rig();
      CameraViewportState? initial;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              nativeMapBuilder: (viewport, _) {
                initial = viewport;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      expect(initial!.zoom, 8);
      expect(
        find.textContaining('Mis itinerarios o en Presupuesto'),
        findsOneWidget,
      );
      expect(
        find.text('Vista regional de referencia alrededor de Torreón.'),
        findsOneWidget,
      );
      expect(r.map.activities, isEmpty);
    },
  );

  testWidgets(
    'cambio de itinerario/destino reemplaza viewport; destino desconocido es fallback',
    (tester) async {
      final r = rig();
      await r.prepare();
      final viewports = <CameraViewportState>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              nativeMapBuilder: (viewport, _) {
                viewports.add(viewport);
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      final first = viewports.last;
      r.source = UserItinerary.fromJson(
        mapItineraryFixture(id: secondItineraryId)
          ..['destino'] = 'Destino desconocido',
      );
      await r.itineraries.load();
      r.itineraries.selectItinerary(secondItineraryId);
      await tester.pump();
      expect(viewports.last, isNot(same(first)));
      expect(viewports.last.zoom, 8);
      expect(
        find.textContaining('No representa la ubicación del destino'),
        findsOneWidget,
      );
      // Mismo ID, nueva instantánea y destino: tampoco conserva el encuadre anterior.
      r.source = UserItinerary.fromJson(
        mapItineraryFixture(id: secondItineraryId)
          ..['destino'] = 'Torreón, Coahuila',
      );
      await r.itineraries.load();
      r.itineraries.selectItinerary(secondItineraryId);
      await tester.pump();
      expect(viewports.last.zoom, 11);
      expect(r.map.markers, isEmpty);
    },
  );

  testWidgets(
    'reconstrucción y presupuesto sin simulación reutilizan viewport, sin recentrar',
    (tester) async {
      final r = rig();
      await r.prepare();
      final viewports = <CameraViewportState>[];
      Widget screen() => MaterialApp(
        home: Scaffold(
          body: MapView(
            controller: r.map,
            nativeMapBuilder: (viewport, _) {
              viewports.add(viewport);
              return const SizedBox.expand();
            },
          ),
        ),
      );
      await tester.pumpWidget(screen());
      final initial = viewports.last;
      r.budget.updateBudget('450');
      await tester.pump();
      expect(viewports.last, same(initial));
      await tester.pumpWidget(screen());
      expect(viewports.last, same(initial));
    },
  );

  testWidgets('simulación, descarte y logout preservan el Incremento 4', (
    tester,
  ) async {
    final r = rig();
    await r.prepare();
    final viewports = <CameraViewportState>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapView(
            controller: r.map,
            nativeMapBuilder: (viewport, _) {
              viewports.add(viewport);
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    await r.budget.requestSimulation();
    await tester.pump();
    expect(r.map.activities.last.state, MapActivityState.removed);
    expect(viewports.last.zoom, 11);
    r.budget.discardSimulation();
    await tester.pump();
    expect(
      r.map.activities.every((a) => a.state == MapActivityState.original),
      isTrue,
    );
    expect(viewports.last.zoom, 11);
    expect(r.map.markers, isEmpty);
    await r.auth.signOut();
    await tester.pump();
    expect(viewports.last.zoom, 8);
    expect(r.map.activities, isEmpty);
  });

  testWidgets(
    'encuadra únicamente marcadores aprobados mediante el SDK simulado',
    (tester) async {
      final r = rig(coordinates: true, approve: true);
      await r.prepare();
      CameraViewportState? initial;
      Future<void> Function(MapboxMap)? created;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              nativeMapBuilder: (viewport, callback) {
                initial = viewport;
                created = callback;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      expect(
        initial!.center!.coordinates.lat,
        25,
      ); // Fixture, no referencia urbana.
      final map = _Map();
      await created!(map);
      expect(map.annotations.points.added, hasLength(7));
      expect(map.fitted, hasLength(7));
      expect(map.applied.single.zoom, 12);
    },
  );

  testWidgets(
    'callback después de destruir la vista no toca el controlador nativo',
    (tester) async {
      final r = rig();
      await r.prepare();
      Future<void> Function(MapboxMap)? created;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              nativeMapBuilder: (_, callback) {
                created = callback;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      final map = _Map();
      await created!(map);
      expect(map.annotations.createCalls, 0);
      expect(map.applied, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'logout durante inicialización no continúa con anotaciones antiguas',
    (tester) async {
      final r = rig();
      await r.prepare();
      Future<void> Function(MapboxMap)? created;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              nativeMapBuilder: (_, callback) {
                created = callback;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      final map = _Map();
      map.annotations.pending = Completer<PointAnnotationManager>();
      final operation = created!(map);
      await r.auth.signOut();
      await tester.pump();
      map.annotations.pending!.complete(map.annotations.points);
      await operation;
      expect(map.annotations.points.overlapCalls, 0);
      expect(map.applied, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'resultado de encuadre tras logout no aplica cámara al mapa destruido',
    (tester) async {
      final r = rig(coordinates: true, approve: true);
      await r.prepare();
      Future<void> Function(MapboxMap)? created;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              nativeMapBuilder: (_, callback) {
                created = callback;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      final map = _Map()..pendingFit = Completer<CameraOptions>();
      final operation = created!(map);
      await tester.pump();
      expect(map.fitted, hasLength(7));
      await r.auth.signOut();
      await tester.pump();
      map.pendingFit!.complete(CameraOptions(zoom: 12));
      await operation;
      expect(map.applied, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'creación nativa reemplazada invalida la operación anterior aun montada',
    (tester) async {
      final r = rig();
      await r.prepare();
      Future<void> Function(MapboxMap)? created;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              nativeMapBuilder: (_, callback) {
                created = callback;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      final first = _Map();
      first.annotations.pending = Completer<PointAnnotationManager>();
      final operation = created!(first);
      final second = _Map();
      await created!(second);
      first.annotations.pending!.complete(first.annotations.points);
      await operation;
      expect(first.annotations.points.overlapCalls, 0);
      expect(second.annotations.points.overlapCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cámara y marcadores cambian con el contexto efectivo del UUID', (
    tester,
  ) async {
    final r = rig(coordinates: true, approve: true);
    final other = UserItinerary.fromJson(
      mapItineraryFixture(id: secondItineraryId),
    );
    r.service.fetch = () async => [r.source, other];
    await r.prepare();
    await r.budget.requestSimulation();
    late CameraViewportState lastViewport;
    late Future<void> Function(MapboxMap) onCreated;

    Future<void> show({
      required bool originalOnly,
      required String expectedId,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapView(
              controller: r.map,
              originalOnly: originalOnly,
              expectedItineraryId: expectedId,
              nativeMapBuilder: (viewport, created) {
                lastViewport = viewport;
                onCreated = created;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
    }

    await show(originalOnly: false, expectedId: r.source.id);
    final comparison = _Map();
    await onCreated(comparison);
    expect(comparison.scaleBar.updateCalls, 1);
    expect(comparison.scaleBar.lastSettings?.enabled, isTrue);
    expect(comparison.scaleBar.lastSettings?.isMetricUnits, isTrue);
    expect(
      comparison.scaleBar.lastSettings?.distanceUnits,
      DistanceUnits.METRIC,
    );
    expect(
      comparison.annotations.points.added.last.textField,
      contains('Retirada'),
    );
    final comparedViewport = lastViewport;

    await show(originalOnly: true, expectedId: r.source.id);
    final originalViewport = lastViewport;
    expect(originalViewport, isNot(same(comparedViewport)));
    final original = _Map();
    await onCreated(original);
    expect(original.scaleBar.updateCalls, 1);
    expect(original.scaleBar.lastSettings?.enabled, isTrue);
    expect(original.scaleBar.lastSettings?.isMetricUnits, isTrue);
    expect(
      original.scaleBar.lastSettings?.distanceUnits,
      DistanceUnits.METRIC,
    );
    expect(
      original.annotations.points.added.length,
      r.source.originalActivities.length,
    );
    expect(
      original.annotations.points.added.map((item) => item.textField),
      everyElement(endsWith(' · Original')),
    );
    r.budget.discardSimulation();
    await tester.pump();
    expect(lastViewport, same(originalViewport));

    r.itineraries.selectItinerary(other.id);
    await tester.pump();
    expect(lastViewport, isNot(same(originalViewport)));
    expect(lastViewport.zoom, MapCameraTarget.regional.zoom);
    final empty = _Map();
    await onCreated(empty);
    expect(empty.annotations.points.added, isEmpty);
    expect(find.text(r.source.name), findsNothing);
    expect(find.text(other.name), findsNothing);
    await r.auth.signOut();
    await tester.pump();
    expect(
      find.textContaining('Selecciona un itinerario propio'),
      findsOneWidget,
    );
    expect(lastViewport.zoom, MapCameraTarget.regional.zoom);
  });

  group('Fase 07.3.1 — Mapa de itinerarios con coordenadas comerciales', () {
    testWidgets(
      'C68 con una actividad gratuita dibuja pin en lng/lat y encuadra directo con zoom 14',
      (tester) async {
        final r = MapTestRig(
          json: c68ItineraryRowFixture(),
          catalogService: FakeCommercialCatalog([c68CommercialPlace()]),
          experienceService: FakeCommercialExperienceService([
            c68CommercialExperience(),
          ]),
        );
        addTearDown(r.dispose);
        await r.prepare();
        await tester.pump();

        CameraViewportState? initial;
        Future<void> Function(MapboxMap)? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MapView(
                controller: r.map,
                originalOnly: true,
                expectedItineraryId: r.source.id,
                markerImageBuilder: (_, _, {selected = false}) async =>
                    Uint8List.fromList([selected ? 2 : 1]),
                nativeMapBuilder: (viewport, onCreated) {
                  initial = viewport;
                  created = onCreated;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        expect(initial!.center!.coordinates.lng, c68Longitude);
        expect(initial!.center!.coordinates.lat, c68Latitude);
        expect(
          find.textContaining('Ubicación comercial verificada'),
          findsOneWidget,
        );

        final map = _InteractiveMap();
        await created!(map);
        expect(map.annotations.points.added, hasLength(1));
        final option = map.annotations.points.lastOptions.single;
        expect(option.geometry.coordinates.lng, c68Longitude);
        expect(option.geometry.coordinates.lat, c68Latitude);
        expect(option.image, Uint8List.fromList([1]));
        expect(map.fitted, isEmpty);
        expect(map.applied.single.zoom, 14);
        expect(map.applied.single.center!.coordinates.lng, c68Longitude);
        expect(map.applied.single.center!.coordinates.lat, c68Latitude);
      },
    );

    testWidgets(
      'múltiples establecimientos comerciales encuadran todos los puntos mediante padding',
      (tester) async {
        const secondCommerce = 'd3e00000-0000-4000-8000-000000000007';
        const secondExperience = '18a84863-cdbd-47af-9846-a70442f28403';
        final json = c68ItineraryRowFixture();
        rawMapActivities(json).add({
          'actividad_id': 'dia-1-actividad-2',
          'nombre': 'Recorrido botánico',
          'categoria': 'Naturaleza',
          'costo_estimado': 85,
          'comercio_id': secondCommerce,
          'experiencia_id': secondExperience,
          'ubicacion': {
            'nombre_lugar': 'Jardín Nazas',
            'direccion': 'Av. Hidalgo 200',
            'municipio': 'Torreón',
            'latitud': 25.5451,
            'longitud': -103.4212,
          },
        });
        final r = MapTestRig(
          json: json,
          catalogService: FakeCommercialCatalog([
            c68CommercialPlace(),
            c68CommercialPlace(
              id: secondCommerce,
              name: 'Jardín Nazas',
              category: 'Naturaleza',
              latitude: 25.5451,
              longitude: -103.4212,
            ),
          ]),
        );
        addTearDown(r.dispose);
        await r.prepare();
        await tester.pump();

        Future<void> Function(MapboxMap)? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MapView(
                controller: r.map,
                nativeMapBuilder: (_, onCreated) {
                  created = onCreated;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        final map = _InteractiveMap();
        await created!(map);
        expect(map.annotations.points.added, hasLength(2));
        expect(map.fitted, hasLength(2));
        expect(map.fitted[0].coordinates.lng, c68Longitude);
        expect(map.fitted[0].coordinates.lat, c68Latitude);
        expect(map.fitted[1].coordinates.lng, -103.4212);
        expect(map.fitted[1].coordinates.lat, 25.5451);
        expect(map.applied.single.zoom, 12);
      },
    );

    testWidgets(
      'varias experiencias en el mismo establecimiento se agrupan en 1 marcador y selección muestra todas',
      (tester) async {
        const secondExperience = '18a84863-cdbd-47af-9846-a70442f28499';
        final json = c68ItineraryRowFixture();
        rawMapActivities(json).add({
          'actividad_id': 'dia-1-actividad-2',
          'nombre': 'Taller de cerámica',
          'categoria': 'Cultura',
          'costo_estimado': 120,
          'comercio_id': c68CommerceId,
          'experiencia_id': secondExperience,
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

        Future<void> Function(MapboxMap)? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MapView(
                controller: r.map,
                markerImageBuilder: (_, count, {selected = false}) async =>
                    Uint8List.fromList([count, selected ? 1 : 0]),
                nativeMapBuilder: (_, onCreated) {
                  created = onCreated;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        final map = _InteractiveMap();
        await created!(map);
        expect(map.annotations.points.added, hasLength(1));
        expect(
          map.annotations.points.lastOptions.single.textField,
          'Taller Luz del Desierto · 2 actividades',
        );
        expect(
          map.annotations.points.lastOptions.single.image,
          Uint8List.fromList([2, 0]),
        );
        expect(map.fitted, isEmpty);
        expect(map.applied.single.zoom, 14);

        map.annotations.points.tap!(map.annotations.points.added.single);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('map-selected-marker')), findsOneWidget);
        expect(
          find.text('Taller Luz del Desierto · 2 actividades en este establecimiento'),
          findsOneWidget,
        );
        expect(find.textContaining('Galería creativa'), findsWidgets);
        expect(find.textContaining('Taller de cerámica'), findsWidgets);
        expect(map.applied.last.zoom, 15);
        expect(
          map.annotations.points.lastOptions.single.image,
          Uint8List.fromList([2, 1]),
        );

        await tester.tap(find.text('Ver todos'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('map-selected-marker')), findsNothing);
        expect(map.applied.last.zoom, 14);
      },
    );

    testWidgets(
      'catálogo tardío sincroniza anotaciones y cámara sin recrear la superficie nativa',
      (tester) async {
        final pendingCatalog = Completer<List<CommercialPlace>>();
        final catalogService = FakeCommercialCatalog(const [])
          ..handler = () => pendingCatalog.future;
        final r = MapTestRig(
          json: c68ItineraryRowFixture(),
          catalogService: catalogService,
        );
        addTearDown(r.dispose);
        await r.prepare();
        await tester.pump();

        var buildCount = 0;
        Future<void> Function(MapboxMap)? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MapView(
                controller: r.map,
                nativeMapBuilder: (_, onCreated) {
                  buildCount++;
                  created = onCreated;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        expect(
          find.text('Verificando ubicaciones con el catálogo comercial…'),
          findsOneWidget,
        );
        final map = _InteractiveMap();
        await created!(map);
        expect(map.annotations.points.added, isEmpty);
        expect(map.applied, isEmpty);

        final initialBuilds = buildCount;
        pendingCatalog.complete([c68CommercialPlace()]);
        await tester.pumpAndSettle();

        expect(buildCount, greaterThanOrEqualTo(initialBuilds));
        expect(map.annotations.points.added, hasLength(1));
        expect(map.applied.last.zoom, 14);
        expect(map.applied.last.center!.coordinates.lng, c68Longitude);
        expect(map.applied.last.center!.coordinates.lat, c68Latitude);
        expect(find.byKey(const Key('map-no-coordinates')), findsNothing);
      },
    );
  });

  group('Fase 08.2 — Mapbox nativo con sustituciones comerciales', () {
    testWidgets(
      'alternativa comercial sugerida dibuja pin en lng/lat, muestra sustitución al tocar y desaparece al descartar',
      (tester) async {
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
        await tester.pump();

        CameraViewportState? initial;
        Future<void> Function(MapboxMap)? created;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MapView(
                controller: r.map,
                markerImageBuilder: (_, _, {selected = false}) async =>
                    Uint8List.fromList([selected ? 2 : 1]),
                nativeMapBuilder: (viewport, onCreated) {
                  initial = viewport;
                  created = onCreated;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        expect(initial!.center!.coordinates.lng, c68Longitude);
        expect(initial!.center!.coordinates.lat, c68Latitude);

        final map = _InteractiveMap();
        await created!(map);
        expect(map.annotations.points.added, hasLength(1));
        final option = map.annotations.points.lastOptions.single;
        expect(option.geometry.coordinates.lng, c68Longitude);
        expect(option.geometry.coordinates.lat, c68Latitude);
        expect(option.textField, contains('Sugerida · simulación no guardada'));
        expect(map.applied.single.zoom, 14);

        map.annotations.points.tap!(map.annotations.points.added.single);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('map-selected-marker')), findsOneWidget);
        expect(
          find.text('Sustituye a: Actividad sintética 2'),
          findsOneWidget,
        );

        r.budget.discardSimulation();
        await tester.pumpAndSettle();
        expect(r.map.markers, isEmpty);
        expect(find.byKey(const Key('map-no-coordinates')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _TapSubscription implements Cancelable {
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
}

class _InteractivePoints implements PointAnnotationManager {
  List<PointAnnotation> added = [];
  List<PointAnnotationOptions> lastOptions = [];
  Function(PointAnnotation)? tap;
  int overlapCalls = 0;
  int createMultiCalls = 0;
  int deleteAllCalls = 0;

  @override
  Future<void> setTextAllowOverlap(bool value) async {
    overlapCalls++;
  }

  @override
  Future<void> setIconAllowOverlap(bool value) async {}

  @override
  Future<void> deleteAll() async {
    deleteAllCalls++;
    added = [];
  }

  @override
  Future<List<PointAnnotation?>> createMulti(
    List<PointAnnotationOptions> options,
  ) async {
    createMultiCalls++;
    lastOptions = List.of(options);
    added = [
      for (final (i, option) in options.indexed)
        PointAnnotation(
          id: 'itinerary-pin-$createMultiCalls-$i',
          geometry: option.geometry,
          image: option.image,
          iconAnchor: option.iconAnchor,
          textField: option.textField,
        ),
    ];
    return added;
  }

  @override
  Cancelable tapEvents({required Function(PointAnnotation) onTap}) {
    tap = onTap;
    return _TapSubscription();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InteractiveAnnotations implements AnnotationManager {
  final points = _InteractivePoints();

  @override
  Future<PointAnnotationManager> createPointAnnotationManager({
    String? id,
    String? below,
  }) async => points;

  @override
  Future<void> removeAnnotationManager(BaseAnnotationManager manager) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InteractiveMap implements MapboxMap {
  @override
  final _InteractiveAnnotations annotations = _InteractiveAnnotations();
  @override
  final _ScaleBar scaleBar = _ScaleBar();
  List<Point> fitted = [];
  final applied = <CameraOptions>[];

  @override
  Future<CameraOptions> cameraForCoordinatesPadding(
    List<Point> coordinates,
    CameraOptions camera,
    MbxEdgeInsets? padding,
    double? maxZoom,
    ScreenCoordinate? offset,
  ) async {
    fitted = coordinates;
    return CameraOptions(zoom: 12);
  }

  @override
  Future<void> setCamera(CameraOptions camera) async {
    applied.add(camera);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
