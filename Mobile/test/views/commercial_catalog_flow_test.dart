import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/commercial_catalog_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/itinerary_draft.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/services/itinerary_service.dart';
import 'package:viex/views/commercial_map_view.dart';
import 'package:viex/views/map_view.dart';
import 'package:viex/views/widgets/natural_ui.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/device_location_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

class _TapSubscription implements Cancelable {
  bool cancelled = false;
  @override
  void cancel() => cancelled = true;
}

class _Points implements PointAnnotationManager {
  List<PointAnnotation> added = [];
  List<PointAnnotationOptions> lastOptions = [];
  Function(PointAnnotation)? tap;
  final subscriptions = <_TapSubscription>[];
  _TapSubscription get subscription => subscriptions.last;
  int createMultiCalls = 0;
  int deleteAllCalls = 0;
  bool iconOverlapEnabled = false;
  bool textOverlapEnabled = false;

  @override
  Future<void> setIconAllowOverlap(bool value) async =>
      iconOverlapEnabled = value;

  @override
  Future<void> setTextAllowOverlap(bool value) async =>
      textOverlapEnabled = value;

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
          id: 'fixture-$createMultiCalls-$i',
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
    final sub = _TapSubscription();
    subscriptions.add(sub);
    return sub;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Annotations implements AnnotationManager {
  final points = _Points();
  int createManagerCalls = 0;
  int removeManagerCalls = 0;

  @override
  Future<PointAnnotationManager> createPointAnnotationManager({
    String? id,
    String? below,
  }) async {
    createManagerCalls++;
    return points;
  }

  @override
  Future<void> removeAnnotationManager(BaseAnnotationManager manager) async {
    removeManagerCalls++;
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
  final cameras = <CameraOptions>[];
  int cameraForCoordinatesCalls = 0;
  Completer<CameraOptions>? pendingFit;

  @override
  Future<CameraOptions> cameraForCoordinatesPadding(
    List<Point> coordinates,
    CameraOptions camera,
    MbxEdgeInsets? padding,
    double? maxZoom,
    ScreenCoordinate? offset,
  ) async {
    cameraForCoordinatesCalls++;
    if (pendingFit != null) return pendingFit!.future;
    return CameraOptions(zoom: 12);
  }

  @override
  Future<void> setCamera(CameraOptions camera) async => cameras.add(camera);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

CommercialPlace _place(
  int id,
  String name, {
  String? category = 'Cafetería',
  double? latitude = 25,
}) => CommercialPlace.fromRows(
  commercialRow(id, name: name, category: category, latitude: latitude),
  [],
)!;

class _Rig {
  _Rig(
    List<CommercialPlace> places, {
    this.clock,
    this.markerImageBuilder,
    ItineraryService? itineraryService,
    bool authenticated = true,
  }) : backend = FakeCommercialCatalog(places),
       _itineraryService = itineraryService ?? const UnavailableItineraryService(),
       backendAuth = FakeAuthService()
         ..user = authenticated ? testAuthUser : null;
  final FakeAuthService backendAuth;
  final FakeCommercialCatalog backend;
  final ItineraryService _itineraryService;
  final gps = FakeDeviceLocationService();
  final maps = <_Map>[];
  final DateTime Function()? clock;
  final CommercialMarkerImageBuilder? markerImageBuilder;
  late final auth = AuthController(backendAuth);
  late final catalog = CommercialCatalogController(auth, backend);
  late final budget = BudgetController();
  late final itineraries = ItineraryController(
    authController: auth,
    budgetController: budget,
    itineraryService: _itineraryService,
    locationService: gps,
    clock: clock ?? () => DateTime.utc(2026, 10, 28, 12, 0, 10),
  );
  late final router = buildViexRouter(
    authController: auth,
    itineraryController: itineraries,
    budgetController: budget,
    catalog: catalog,
    proximityService: gps,
    clock: clock,
    commercialMarkerImageBuilder: markerImageBuilder,
    mapCanvasBuilder: (_, _) => const Text('Canvas de itinerario'),
    commercialMapBuilder: (_, created) => _FakeCanvas(
      ready: () {
        final map = _Map();
        maps.add(map);
        unawaited(created(map));
      },
    ),
  );

  Future<void> mount(
    WidgetTester tester,
    String path, {
    bool settle = true,
  }) async {
    addTearDown(() async {
      router.dispose();
      catalog.dispose();
      itineraries.dispose();
      budget.dispose();
      auth.dispose();
      await backendAuth.close();
    });
    await tester.pumpWidget(
      MaterialApp.router(routerConfig: router, theme: naturalTheme()),
    );
    router.go(path);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }
}

class _FakeCanvas extends StatefulWidget {
  const _FakeCanvas({required this.ready});
  final VoidCallback ready;

  @override
  State<_FakeCanvas> createState() => _FakeCanvasState();
}

class _FakeCanvasState extends State<_FakeCanvas> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.ready();
    });
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.white);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      220,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: .35);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _scrollToTop(WidgetTester tester) async {
  final content = find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  );
  tester.state<ScrollableState>(content.first).position.jumpTo(0);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Inicio → ficha → mapa por UUID y regreso; Explorar conserva búsqueda y categoría',
    (tester) async {
      final caf = _place(1, 'Café de prueba');
      final pos = _place(
        2,
        'Posada de prueba',
        category: 'Hotel',
        latitude: 24,
      );
      final rig = _Rig([caf, pos]);
      await rig.mount(tester, '/inicio');
      expect(rig.backend.requests, 1);
      await _tap(tester, find.text(caf.name));
      expect(find.text('Establecimiento'), findsOneWidget);
      await _tap(tester, find.text('Ver en mapa'));
      expect(find.text('Establecimiento seleccionado'), findsOneWidget);
      expect(find.text(caf.name), findsOneWidget);
      expect(find.text(pos.name), findsNothing);
      expect(
        rig.maps.last.annotations.points.added.first.geometry.coordinates.lng,
        -103,
      );
      rig.router.pop();
      rig.router.pop();
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.widgetWithText(NavigationDestination, 'Explorar'),
      );
      await _tap(tester, find.byTooltip('Filtros'));
      await _tap(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.widgetWithText(ChoiceChip, 'Cafetería'),
        ),
      );
      await tester.enterText(find.byType(TextField), 'cafe');
      await tester.pumpAndSettle();
      await _tap(tester, find.text(caf.name));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _scrollToTop(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'cafe',
      );
      expect(find.widgetWithText(InputChip, 'Cafetería'), findsOneWidget);
      await _tap(tester, find.widgetWithText(NavigationDestination, 'Inicio'));
      await _tap(
        tester,
        find.widgetWithText(NavigationDestination, 'Explorar'),
      );
      await _scrollToTop(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'cafe',
      );
      await _tap(tester, find.text('Consultar cupón'));
      expect(find.text('Consultar cupón'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _scrollToTop(tester);
      await _tap(tester, find.text('Mapa general'));
      expect(find.byType(CommercialMapView), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _scrollToTop(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'cafe',
      );
      expect(find.widgetWithText(InputChip, 'Cafetería'), findsOneWidget);
      expect(rig.backend.requests, 1);
      expect(rig.gps.reads, 0);
    },
  );

  testWidgets(
    'mapa selecciona puntos, conserva comercios coincidentes y actualiza la capa',
    (tester) async {
      final first = _place(1, 'Café de prueba');
      final second = _place(2, 'Comercio coincidente');
      final third = _place(3, 'Comercio sin punto', latitude: null);
      final rig = _Rig([first, second, third]);
      await rig.mount(tester, '/mapa?vista=general');
      final oldMap = rig.maps.last;
      final annotations = oldMap.annotations.points;
      expect(annotations.added, hasLength(1));
      expect(find.text(third.name), findsNothing);
      annotations.tap!(annotations.added.single);
      await tester.pumpAndSettle();
      expect(oldMap.cameras.last.center!.coordinates.lat, 25);
      expect(find.text('Establecimientos en el mismo punto'), findsOneWidget);
      await _tap(tester, find.text(second.name));
      expect(find.text(second.name), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final firstSub = annotations.subscription;
      rig.backend.places = [_place(2, second.name, latitude: 23)];
      await rig.catalog.refresh();
      await tester.pumpAndSettle();
      // REV-06: conserva la instancia nativa del mapa y reemplaza anotaciones in-place.
      expect(rig.maps, hasLength(1));
      expect(firstSub.cancelled, true);
      expect(annotations.deleteAllCalls, greaterThanOrEqualTo(1));
      expect(
        rig.maps.last.annotations.points.added.single.geometry.coordinates.lat,
        23,
      );
      expect(find.textContaining(first.name), findsNothing);

      for (final route in [
        '/mapa?vista=itinerario&viaje=abc',
        '/mapa?viaje=abc',
      ]) {
        rig.router.go(route);
        await tester.pumpAndSettle();
        expect(find.byType(CommercialMapView), findsNothing);
        expect(find.byType(MapView), findsOneWidget);
      }
      rig.router.go('/mapa?vista=general');
      await tester.pumpAndSettle();
      await rig.auth.signOut();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Vista regional de referencia'),
        findsOneWidget,
      );
      expect(find.text(second.name), findsNothing);
      expect(rig.maps.last.annotations.points.added, isEmpty);
    },
  );

  testWidgets(
    'GPS explícito: ordena en catálogo único, conserva sin ubicación al final y conserva distancia en la ficha',
    (tester) async {
      final rig = _Rig([
        _place(1, 'Café distante', latitude: 26),
        _place(2, 'Café próximo'),
        _place(3, 'Café sin punto', latitude: null),
      ]);
      rig.gps.result = DeviceLocation(
        latitude: 25,
        longitude: -103,
        horizontalAccuracy: 100,
        timestamp: DateTime.now(),
        accuracyStatus: DeviceLocationAccuracy.approximate,
      );
      await rig.mount(tester, '/explorar');
      expect(rig.gps.reads, 0);
      await _tap(tester, find.text('Ordenar por mi ubicación'));
      expect(rig.gps.reads, 1);
      expect(rig.gps.requestedTimeout, const Duration(seconds: 20));
      final near = find.text('Café próximo');
      final far = find.text('Café distante');
      final unlocated = find.text('Café sin punto');
      expect(near, findsOneWidget);
      expect(far, findsOneWidget);
      expect(unlocated, findsOneWidget);
      expect(tester.getTopLeft(near).dy, lessThan(tester.getTopLeft(far).dy));
      expect(
        tester.getTopLeft(far).dy,
        lessThan(tester.getTopLeft(unlocated).dy),
      );
      expect(find.textContaining('Sin ubicación disponible'), findsOneWidget);
      await _tap(tester, near);
      expect(find.text('Distancia: 0 m aprox. en línea recta'), findsOneWidget);
      expect(find.text('Precisión informada: ±100 m.'), findsOneWidget);
      expect(
        find.text('Android compartió tu ubicación aproximada.'),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final pending = Completer<DeviceLocation>();
      rig.gps.pending = pending;
      await _scrollToTop(tester);
      await tester.ensureVisible(find.text('Actualizar mi ubicación'));
      await tester.tap(find.text('Actualizar mi ubicación'));
      await tester.pump();
      final before = rig.gps.cancellations;
      await rig.auth.signOut();
      pending.complete(rig.gps.result);
      await tester.pumpAndSettle();
      expect(rig.gps.cancellations, greaterThan(before));
      expect(find.text('Café próximo'), findsNothing);
      expect(find.text('Catálogo de demostración'), findsOneWidget);
    },
  );

  for (final failure in [
    DeviceLocationFailure.denied,
    DeviceLocationFailure.deniedForever,
    DeviceLocationFailure.serviceDisabled,
    DeviceLocationFailure.timeout,
  ]) {
    testWidgets('degradación GPS: $failure conserva el catálogo', (
      tester,
    ) async {
      final rig = _Rig([_place(1, 'Café de prueba')]);
      rig.gps.error = DeviceLocationException(failure);
      await rig.mount(tester, '/explorar');
      await _tap(tester, find.text('Ordenar por mi ubicación'));
      expect(
        find.text(DeviceLocationException(failure).message),
        findsOneWidget,
      );
      expect(find.text('Café de prueba'), findsOneWidget);
      await _scrollToTop(tester);
      expect(find.text('Mapa general'), findsOneWidget);
    });
  }

  testWidgets('catálogo vacío o con error y reintento sin pedir GPS', (
    tester,
  ) async {
    final rig = _Rig([]);
    await rig.mount(tester, '/explorar');
    expect(
      find.text('No hay establecimientos disponibles para esta cuenta.'),
      findsOneWidget,
    );
    rig.backend.handler = () async => throw StateError('falla simulada');
    await _tap(tester, find.byTooltip('Actualizar catálogo'));
    expect(
      find.textContaining('No se pudo conectar con el catálogo'),
      findsOneWidget,
    );
    expect(
      find.text('No hay establecimientos disponibles para esta cuenta.'),
      findsNothing,
    );
    rig.backend.handler = null;
    rig.backend.places = [_place(7, 'Comercio sin ubicación', latitude: null)];
    await _tap(tester, find.text('Reintentar'));
    expect(find.text('Comercio sin ubicación'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(
            find.widgetWithText(ChoiceChip, 'Por distancia'),
          )
          .onSelected,
      isNull,
    );
    expect(rig.gps.reads, 0);
  });

  for (final size in [
    const Size(320, 640),
    const Size(360, 800),
    const Size(390, 844),
    const Size(412, 915),
  ]) {
    for (final scale in [1.0, 1.3, 1.5]) {
      testWidgets('catálogo extenso y ficha con accesibilidad $size, $scale', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final rig = _Rig(
          List.generate(
            30,
            (i) =>
                _place(i + 1, 'Café de prueba y corredores de la comarca $i'),
          ),
        );
        await rig.mount(tester, '/explorar');
        await _tap(tester, find.text('Ver más establecimientos'));
        await _tap(
          tester,
          find.text('Café de prueba y corredores de la comarca 10'),
        );
        expect(tester.takeException(), isNull);
        await _tap(tester, find.text('Ver en mapa'));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'navegación repetida mapa ↔ ficha reutiliza el mapa existente y libera recursos al salir (AUD-05)',
    (tester) async {
      final caf = _place(1, 'Café de prueba');
      final res = _place(
        2,
        'Restaurante de prueba',
        category: 'Restaurante',
        latitude: 24,
      );
      final rig = _Rig([caf, res]);
      await rig.mount(tester, '/inicio');
      await _tap(tester, find.text(caf.name));
      await _tap(tester, find.text('Ver en mapa'));
      expect(rig.maps, hasLength(1));
      final map = rig.maps.single;

      // Ciclo repetido mapa → ficha → volver al mapa sin acumular instancias Mapbox.
      for (var i = 0; i < 3; i++) {
        await _tap(tester, find.text(caf.name));
        expect(find.text('Volver al mapa'), findsOneWidget);
        expect(find.text('Ver en mapa'), findsNothing);
        await _tap(tester, find.text('Volver al mapa'));
        expect(find.byType(CommercialMapView), findsOneWidget);
        expect(rig.maps, hasLength(1));
      }

      // Salir del mapa limpia suscripción y manager nativo.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(map.annotations.points.subscription.cancelled, true);
      expect(map.annotations.removeManagerCalls, 1);
    },
  );

  testWidgets(
    'Ver todos los puntos reajusta cámara y un refresh sin cambios conserva mapa y selección (REV-05, REV-06)',
    (tester) async {
      final caf = _place(1, 'Café norte', latitude: 25.5);
      final mus = _place(2, 'Museo sur', category: 'Museo', latitude: 25.4);
      final rig = _Rig([caf, mus]);
      await rig.mount(tester, '/mapa?vista=general&comercio=${caf.id}');
      expect(rig.maps, hasLength(1));
      final map = rig.maps.single;
      final points = map.annotations.points;
      expect(find.text('Establecimiento seleccionado'), findsOneWidget);
      final createCallsBefore = points.createMultiCalls;

      // Refresh con los mismos datos no recrea mapa ni borra/redibuja anotaciones ni pierde selección.
      rig.backend.places = [
        _place(1, 'Café norte', latitude: 25.5),
        _place(2, 'Museo sur', category: 'Museo', latitude: 25.4),
      ];
      await rig.catalog.refresh();
      await tester.pumpAndSettle();
      expect(rig.maps, hasLength(1));
      expect(points.createMultiCalls, createCallsBefore);
      expect(find.text('Establecimiento seleccionado'), findsOneWidget);

      // Ver todos los puntos reajusta cámara a todos los puntos.
      final fitCallsBefore = map.cameraForCoordinatesCalls;
      await _tap(tester, find.text('Ver todos los puntos'));
      expect(map.cameraForCoordinatesCalls, fitCallsBefore + 1);
      expect(map.cameras.last.zoom, 12);
      expect(find.text('Establecimiento seleccionado'), findsNothing);

      // Si llega un reencuadre tardío después de seleccionar otro punto, no sobreescribe la cámara.
      await _tap(tester, find.text(caf.name));
      final delayedFit = Completer<CameraOptions>();
      map.pendingFit = delayedFit;
      await _tap(tester, find.text('Ver todos los puntos'));
      await _tap(tester, find.text(mus.name));
      final camerasBeforeLate = map.cameras.length;
      delayedFit.complete(CameraOptions(zoom: 11));
      await tester.pumpAndSettle();
      expect(map.cameras.length, camerasBeforeLate);
      expect(map.cameras.last.center!.coordinates.lat, 25.4);

      // Refresh dejando catálogo vacío limpia anotaciones obsoletas sin recrear mapa.
      rig.backend.places = [];
      await rig.catalog.refresh();
      await tester.pumpAndSettle();
      expect(rig.maps, hasLength(1));
      expect(points.added, isEmpty);
      expect(points.deleteAllCalls, greaterThanOrEqualTo(1));
    },
  );

  testWidgets(
    'marcadores por categoría en Mapbox con agrupación coincidente, selección visual y escala métrica (REV-03)',
    (tester) async {
      final rendered = <(IconData, int, bool)>[];
      final caf = _place(1, 'Café centro', category: 'Cafetería', latitude: 25.5);
      final res = _place(
        2,
        'Restaurante norte',
        category: 'Restaurante',
        latitude: 25.6,
      );
      final mix = _place(3, 'Hotel centro', category: 'Hotel', latitude: 25.5);
      final rig = _Rig(
        [caf, res, mix],
        markerImageBuilder: (icon, count, {selected = false}) async {
          rendered.add((icon, count, selected));
          return Uint8List.fromList([137, 80, 78, 71]);
        },
      );
      await rig.mount(tester, '/mapa?vista=general');
      final map = rig.maps.single;
      expect(map.scaleBar.updateCalls, 1);
      expect(map.scaleBar.lastSettings?.enabled, true);
      expect(map.scaleBar.lastSettings?.isMetricUnits, true);
      expect(map.scaleBar.lastSettings?.distanceUnits, DistanceUnits.METRIC);

      final points = map.annotations.points;
      expect(points.iconOverlapEnabled, true);
      expect(rendered, contains((Icons.layers_outlined, 2, false)));
      expect(rendered, contains((Icons.restaurant_outlined, 1, false)));
      expect(points.lastOptions, hasLength(2));
      expect(points.lastOptions.every((o) => o.image != null), true);
      expect(
        points.lastOptions.every((o) => o.iconAnchor == IconAnchor.BOTTOM),
        true,
      );
      expect(points.lastOptions.every((o) => o.iconSize == 0.72), true);
      expect(find.byIcon(Icons.layers_outlined), findsOneWidget);
      expect(find.byIcon(Icons.restaurant_outlined), findsOneWidget);

      // Seleccionar un marcador actualiza su estado visual (selected: true, mayor escala y prioridad).
      rendered.clear();
      await _tap(tester, find.text(res.name));
      expect(rendered, contains((Icons.restaurant_outlined, 1, true)));
      expect(rendered, contains((Icons.layers_outlined, 2, false)));
      final selectedOption = points.lastOptions.firstWhere(
        (o) => o.geometry.coordinates.lat == 25.6,
      );
      expect(selectedOption.iconSize, 0.82);
      expect(selectedOption.symbolSortKey, 10);

      // También verifica los generadores PNG reales (normal, seleccionado y ubicación de usuario).
      final png = await tester.runAsync(
        () => renderCommercialMarkerPng(Icons.coffee_outlined, 2),
      );
      final selectedPng = await tester.runAsync(
        () => renderCommercialMarkerPng(
          Icons.coffee_outlined,
          1,
          selected: true,
        ),
      );
      final userPng = await tester.runAsync(renderUserLocationMarkerPng);
      expect(png, isNotNull);
      expect(png!.take(4).toList(), [137, 80, 78, 71]);
      expect(selectedPng, isNotNull);
      expect(selectedPng!.take(4).toList(), [137, 80, 78, 71]);
      expect(userPng, isNotNull);
      expect(userPng!.take(4).toList(), [137, 80, 78, 71]);
    },
  );

  testWidgets(
    'caducidad GPS en vivo en Explorar y ficha, y cierre con timers pendientes (AUD-04, AUD-08, REV-01)',
    (tester) async {
      var currentTime = DateTime.utc(2026, 11, 28, 12, 0, 0);
      final rig = _Rig(
        [_place(1, 'Café lejano', latitude: 26)],
        clock: () => currentTime,
      );
      rig.gps.result = DeviceLocation(
        latitude: 25,
        longitude: -103,
        horizontalAccuracy: 85,
        timestamp: currentTime.subtract(const Duration(seconds: 119)),
        accuracyStatus: DeviceLocationAccuracy.precise,
      );
      await rig.mount(tester, '/explorar');
      expect(find.text('Lugares cercanos'), findsNothing);

      await _tap(tester, find.text('Ordenar por mi ubicación'));
      expect(find.text('Precisión informada: ±85 m.'), findsOneWidget);

      // Abrir ficha antes de vencer y observar caducidad con pantalla abierta.
      await _tap(tester, find.text('Café lejano'));
      expect(find.textContaining('Distancia:'), findsOneWidget);
      expect(find.text('Precisión informada: ±85 m.'), findsOneWidget);

      currentTime = currentTime.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Distancia:'), findsNothing);
      expect(find.text('Precisión informada: ±85 m.'), findsNothing);

      // Regresar a Explorar: el temporizador de Explorar también oculta la lectura caducada.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('La lectura es antigua o poco precisa.'),
        findsOneWidget,
      );

      // Nueva lectura vigente seguida de salida inmediata durante timer pendiente sin fallo post-dispose.
      rig.gps.result = DeviceLocation(
        latitude: 25,
        longitude: -103,
        horizontalAccuracy: 50,
        timestamp: currentTime,
        accuracyStatus: DeviceLocationAccuracy.precise,
      );
      await _tap(tester, find.text('Actualizar mi ubicación'));
      rig.router.go('/inicio');
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'modal de filtros con cierre de sesión, estados carga/vacío sin duplicados y 150% con error (AUD-01, AUD-08, UX-01, UX-02)',
    (tester) async {
      final pending = Completer<List<CommercialPlace>>();
      final rig = _Rig([_place(1, 'Café de prueba')]);
      rig.backend.handler = () => pending.future;
      await rig.mount(tester, '/explorar', settle: false);

      // UX-01: durante carga inicial no afirma ausencia de ubicaciones.
      expect(
        find.text('Consultando ubicaciones comerciales…'),
        findsOneWidget,
      );
      expect(
        find.text('Todavía no hay ubicaciones comerciales disponibles.'),
        findsNothing,
      );

      // En mapa durante carga inicial tampoco muestra ausencia de ubicaciones.
      rig.router.push('/mapa?vista=general');
      await tester.pump();
      await tester.pump();
      expect(
        find.text(
          'Vista regional de referencia. Consultando ubicaciones comerciales…',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Vista regional de referencia. No hay ubicaciones comerciales disponibles.',
        ),
        findsNothing,
      );
      expect(find.byType(SafeArea), findsWidgets);

      // Completar con catálogo vacío: sin avisos duplicados en mapa ni ficha (AUD-08).
      rig.backend.handler = null;
      pending.complete(const []);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Vista regional de referencia. No hay ubicaciones comerciales disponibles.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('No hay establecimientos disponibles para esta cuenta.'),
        findsNothing,
      );

      rig.router.go('/comercio/${commercialId(1)}');
      await tester.pumpAndSettle();
      expect(
        find.text('El establecimiento no está disponible en esta sesión.'),
        findsOneWidget,
      );
      expect(
        find.text('No hay establecimientos disponibles para esta cuenta.'),
        findsNothing,
      );

      // UX-02: error activo en mapa a 320x640 con texto 150% sin overflow.
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      rig.backend.handler = () async => throw StateError('error simulado');
      await rig.catalog.refresh();
      rig.router.go('/mapa?vista=general');
      await tester.pumpAndSettle();
      expect(find.text('Reintentar'), findsOneWidget);
      expect(
        find.text(
          'Vista regional de referencia. No hay ubicaciones comerciales disponibles.',
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);

      // AUD-01: modal de filtros abierto durante cierre de sesión sin error de BuildContext.
      rig.backend.handler = null;
      rig.backend.places = [_place(1, 'Café de prueba')];
      await rig.catalog.refresh();
      rig.router.go('/explorar');
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Filtros'));
      expect(find.text('Filtrar por categoría'), findsOneWidget);
      await rig.auth.signOut();
      await tester.pumpAndSettle();
      expect(
        find.text('Los filtros ya no están disponibles en esta sesión.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Inicio: jerarquía accionable, recuperación controlada de viajes, diversidad determinista y misiones compactas sin contar demo',
    (tester) async {
      final trip = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Escapada Laguna'),
      );
      final tripService = FakeItineraryService()..fetch = () async => [trip];
      final places = [
        CommercialPlace.fromRows(
          commercialRow(1, name: 'Café A', category: 'Cafetería'),
          [commercialAddress(1)],
        )!,
        CommercialPlace.fromRows(
          commercialRow(2, name: 'Café B', category: 'Cafetería'),
          [commercialAddress(2)],
        )!,
        CommercialPlace.fromRows(
          commercialRow(3, name: 'Museo A', category: 'Museo'),
          [commercialAddress(3)],
        )!,
        CommercialPlace.fromRows(
          commercialRow(4, name: 'Restaurante A', category: 'Restaurante'),
          [commercialAddress(4)],
        )!,
      ];
      final rig = _Rig(places, itineraryService: tripService);
      await rig.mount(tester, '/inicio');

      // Recuperación controlada de 1 viaje sin visitar /itinerarios y sin consultas duplicadas.
      expect(tripService.calls, 1);
      expect(find.text('Planifica tu itinerario'), findsOneWidget);
      expect(find.text('Crear itinerario'), findsOneWidget);
      expect(find.text('Escapada Laguna'), findsOneWidget);

      // Diversidad determinista: 3 categorías distintas (Café A, Museo A, Restaurante A) y conteo real.
      expect(find.text('Ver todos (4)'), findsOneWidget);
      expect(find.text('4 establecimientos registrados'), findsOneWidget);
      expect(find.text('Café A'), findsOneWidget);
      expect(find.text('Museo A'), findsOneWidget);
      expect(find.text('Restaurante A'), findsOneWidget);
      expect(find.text('Café B'), findsNothing);

      // Misiones compactas: no cuenta misiones demo como progreso real de la cuenta.
      await tester.scrollUntilVisible(
        find.text('Progreso de misiones'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('Aún no hay misiones reales para esta cuenta'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Ver progreso'));
      expect(
        find.text('Aún no hay misiones reales para esta cuenta.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('no se contabilizan como progreso real'),
        findsOneWidget,
      );
      expect(find.textContaining('completadas'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Al pasar a Mis itinerarios no repite la consulta ya cargada desde Inicio.
      await _tap(
        tester,
        find.widgetWithText(NavigationDestination, 'Itinerarios'),
      );
      expect(tripService.calls, 1);
      expect(rig.itineraries.selected?.id, trip.id);
      expect(find.text('Escapada Laguna'), findsWidgets);
    },
  );

  testWidgets(
    'Inicio: varios viajes no eligen uno arbitrariamente y respeta requiresCreationRecovery',
    (tester) async {
      final first = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Viaje Uno'),
      );
      final second = UserItinerary.fromJson(
        itineraryFixture(id: secondItineraryId, name: 'Viaje Dos'),
      );
      final tripService = FakeItineraryService()
        ..fetch = (() async => [first, second])
        ..insertDraft = ((_, _) async =>
            throw const ItineraryServiceException(
              ItineraryFailure.outcomeUnknown,
            ));
      final rig = _Rig([_place(1, 'Café Centro')], itineraryService: tripService);
      await rig.mount(tester, '/inicio');

      expect(rig.itineraries.selected, isNull);
      expect(find.text('Tienes 2 viajes guardados'), findsOneWidget);

      // Simular una escritura incierta que activa requiresCreationRecovery.
      final draft = ItineraryDraft(
        name: 'Viaje Incierto',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 3),
        budgetCents: 120000,
        interests: const ['Cultura'],
      );
      await rig.itineraries.submitDraft(draft);
      await tester.pumpAndSettle();
      expect(rig.itineraries.requiresCreationRecovery, isTrue);
      expect(find.text('Retoma tu solicitud de viaje'), findsOneWidget);
      expect(find.text('Continuar solicitud'), findsOneWidget);
      expect(find.text('Solicitud de itinerario pendiente'), findsNothing);
    },
  );

  testWidgets(
    'Explorar: catálogo único con chips, búsqueda en descripción, >5 ordenados por distancia, homónimos y Experiencias según sesión',
    (tester) async {
      final places = <CommercialPlace>[
        for (var i = 1; i <= 10; i++)
          CommercialPlace.fromRows(
            commercialRow(
              i,
              name: i <= 2 ? 'Nevería Centro' : 'Comercio $i',
              category: i.isEven ? 'Heladería' : 'Cafetería',
              latitude: 25 + i * 0.01,
              longitude: -103,
            )..['descripcion'] = i == 3 ? 'Panadería y pastelería artesanal' : null,
            [
              commercialAddress(
                i,
                id: 500 + i,
                latitude: 25 + i * 0.01,
                longitude: -103,
              )..['calle'] = 'Calle $i',
            ],
          )!,
        CommercialPlace.fromRows(
          commercialRow(
            11,
            name: 'Galería Sin GPS',
            category: 'Museo',
            latitude: null,
          ),
          [],
        )!,
        CommercialPlace.fromRows(
          commercialRow(
            12,
            name: 'Taller Sin GPS',
            category: 'Artesanías',
            latitude: null,
          ),
          [],
        )!,
      ];
      final rig = _Rig(places);
      rig.gps.result = DeviceLocation(
        latitude: 25.005,
        longitude: -103,
        horizontalAccuracy: 32,
        timestamp: DateTime.now(),
        accuracyStatus: DeviceLocationAccuracy.precise,
      );
      await rig.mount(tester, '/explorar');

      // Autenticado: oculta Experiencias vacías, muestra conteo inequívoco de mapa y sin duplicados.
      expect(find.text('Experiencias'), findsNothing);
      expect(
        find.text('10 de 12 establecimientos con ubicación en el mapa'),
        findsOneWidget,
      );
      expect(find.text('12 establecimientos'), findsOneWidget);

      // Homónimos con distinto UUID se conservan y muestran su ubicación pública para distinguirlos.
      expect(find.text('Nevería Centro'), findsNWidgets(2));
      expect(find.textContaining('Calle 1 #12, Torreón'), findsOneWidget);
      expect(find.textContaining('Calle 2 #12, Torreón'), findsOneWidget);

      // Búsqueda en descripción sin acentos y Limpiar filtros.
      await tester.enterText(find.byType(TextField), 'pasteleria');
      await tester.pumpAndSettle();
      expect(find.text('1 de 12 establecimientos'), findsOneWidget);
      expect(find.text('Comercio 3'), findsOneWidget);
      await _tap(tester, find.byTooltip('Limpiar búsqueda'));

      // Filtro por chip visible de categoría y limpiar filtros en estado vacío.
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Museo'));
      expect(find.text('1 de 12 establecimientos'), findsOneWidget);
      expect(find.text('Galería Sin GPS'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'inexistente');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Limpiar filtros'));
      expect(find.text('12 establecimientos'), findsOneWidget);

      // Ordenar por distancia: permite más de 5 resultados, pagina progresivamente y deja sin ubicación al final.
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Por distancia'));
      expect(rig.gps.reads, 1);
      expect(find.text('Precisión informada: ±32 m.'), findsOneWidget);
      expect(
        find.text('2 establecimientos sin ubicación aparecen al final.'),
        findsOneWidget,
      );
      expect(find.text('Ver más establecimientos'), findsOneWidget);
      await _tap(tester, find.text('Ver más establecimientos'));
      await tester.scrollUntilVisible(
        find.text('Taller Sin GPS'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Galería Sin GPS'), findsOneWidget);
      expect(find.text('Taller Sin GPS'), findsOneWidget);
      expect(find.textContaining('Sin ubicación disponible'), findsNWidgets(2));

      // Al cerrar sesión vuelve a modo demostración y muestra Experiencias con etiqueta demo.
      await rig.auth.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Experiencias'), findsOneWidget);
      expect(find.text('Catálogo de demostración'), findsOneWidget);
    },
  );

  testWidgets(
    'Mapa comercial: Mi ubicación bajo demanda, leyenda POI, caducidad GPS, degradación e instancia nativa única',
    (tester) async {
      var currentTime = DateTime.utc(2026, 11, 28, 12, 0, 0);
      final caf = _place(1, 'Café Laguna', latitude: 25.5);
      final mus = _place(2, 'Museo Laguna', category: 'Museo', latitude: 25.4);
      final rig = _Rig(
        [caf, mus],
        clock: () => currentTime,
      );
      rig.gps.result = DeviceLocation(
        latitude: 25.51,
        longitude: -103.01,
        horizontalAccuracy: 45,
        timestamp: currentTime,
        accuracyStatus: DeviceLocationAccuracy.precise,
      );
      await rig.mount(tester, '/mapa?vista=general');
      expect(rig.gps.reads, 0);
      expect(rig.maps, hasLength(1));
      final map = rig.maps.single;
      final points = map.annotations.points;
      expect(
        find.text(
          'Pines azules: establecimientos VIEX. Otros puntos pertenecen al mapa base.',
        ),
        findsOneWidget,
      );
      expect(points.lastOptions, hasLength(2));

      // Pulsar Mi ubicación agrega marcador diferenciado del usuario y muestra precisión.
      await _tap(tester, find.byTooltip('Mi ubicación'));
      expect(rig.gps.reads, 1);
      expect(rig.maps, hasLength(1));
      expect(points.lastOptions, hasLength(3));
      expect(points.lastOptions.last.symbolSortKey, 20);
      expect(
        find.text('Tu ubicación en el mapa (precisión ±45 m).'),
        findsOneWidget,
      );

      // Pulsar el marcador de usuario no selecciona un establecimiento.
      points.tap!(points.added.last);
      await tester.pumpAndSettle();
      expect(find.text('Establecimiento seleccionado'), findsNothing);

      // Al vencer 2 minutos, la ubicación del usuario se retira automáticamente.
      currentTime = currentTime.add(const Duration(minutes: 2, seconds: 1));
      await tester.pump(const Duration(minutes: 2, seconds: 1));
      expect(points.lastOptions, hasLength(2));
      expect(
        find.text('Tu ubicación en el mapa (precisión ±45 m).'),
        findsNothing,
      );

      // Si el permiso GPS es denegado, muestra aviso sin romper el mapa ni sus pines.
      rig.gps.error = const DeviceLocationException(
        DeviceLocationFailure.denied,
      );
      await _tap(tester, find.byTooltip('Mi ubicación'));
      expect(
        find.text(
          const DeviceLocationException(DeviceLocationFailure.denied).message,
        ),
        findsOneWidget,
      );
      expect(rig.maps, hasLength(1));
      expect(points.lastOptions, hasLength(2));

      // Botón flotante Ver todos los puntos reencuadra la cámara sin reconstruir el mapa.
      final fitBefore = map.cameraForCoordinatesCalls;
      await _tap(tester, find.byTooltip('Ver todos los puntos'));
      expect(map.cameraForCoordinatesCalls, fitBefore + 1);
      expect(rig.maps, hasLength(1));

      // Lectura GPS en vuelo en mapa se cancela al cerrar sesión sin dejar marcador obsoleto.
      rig.gps.error = null;
      final pendingGps = Completer<DeviceLocation>();
      rig.gps.pending = pendingGps;
      await tester.tap(find.byTooltip('Mi ubicación'));
      await tester.pump();
      final cancelsBefore = rig.gps.cancellations;
      await rig.auth.signOut();
      pendingGps.complete(rig.gps.result);
      await tester.pumpAndSettle();
      expect(rig.gps.cancellations, greaterThan(cancelsBefore));
    },
  );

  testWidgets(
    'regresión F42-01 y F42-02: loading en mapa no recrea instancia nativa y Explorar limpia tarjeta GPS si desaparecen ubicaciones',
    (tester) async {
      // F42-01: abrir mapa durante loading == true y luego refresh lento conserva 1 sola instancia nativa.
      final initialLoad = Completer<List<CommercialPlace>>();
      final caf = _place(1, 'Café Centro', latitude: 25.5);
      final rig = _Rig([caf]);
      rig.backend.handler = () => initialLoad.future;
      await rig.mount(tester, '/mapa?vista=general', settle: false);
      expect(rig.maps, hasLength(1));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      rig.backend.handler = null;
      initialLoad.complete([caf]);
      await tester.pumpAndSettle();
      expect(rig.maps, hasLength(1));
      expect(rig.maps.single.annotations.points.lastOptions, hasLength(1));

      final slowRefresh = Completer<List<CommercialPlace>>();
      rig.backend.handler = () => slowRefresh.future;
      final refreshing = rig.catalog.refresh();
      await tester.pump();
      expect(rig.maps, hasLength(1));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      rig.backend.handler = null;
      slowRefresh.complete([caf]);
      await refreshing;
      await tester.pumpAndSettle();
      expect(rig.maps, hasLength(1));

      // F42-02: en Explorar con Por distancia activo, refresh sin ubicaciones o vacío oculta tarjeta GPS contradictoria.
      rig.gps.result = DeviceLocation(
        latitude: 25.5,
        longitude: -103,
        horizontalAccuracy: 30,
        timestamp: DateTime.now(),
        accuracyStatus: DeviceLocationAccuracy.precise,
      );
      rig.router.go('/explorar');
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Por distancia'));
      expect(find.text('Precisión informada: ±30 m.'), findsOneWidget);

      rig.backend.places = [_place(2, 'Comercio sin punto', latitude: null)];
      await rig.catalog.refresh();
      await tester.pumpAndSettle();
      expect(
        find.text('Todavía no hay ubicaciones comerciales disponibles.'),
        findsNothing,
      );
      expect(find.text('Precisión informada: ±30 m.'), findsNothing);
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, 'Por distancia'),
            )
            .onSelected,
        isNull,
      );

      rig.backend.places = [];
      await rig.catalog.refresh();
      await tester.pumpAndSettle();
      expect(
        find.text('No hay establecimientos disponibles para esta cuenta.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Ordenados por distancia aproximada'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'regresión Inicio: respuesta tardía de itinerarios tras cambio de cuenta se descarta y error no duplica estado vacío',
    (tester) async {
      final slowFirstAccount = Completer<List<UserItinerary>>();
      final tripA = UserItinerary.fromJson(
        itineraryFixture(
          id: ownItineraryId,
          owner: testProfileId,
          name: 'Viaje Cuenta A',
        ),
      );
      final tripB = UserItinerary.fromJson(
        itineraryFixture(
          id: secondItineraryId,
          owner: otherProfileId,
          name: 'Viaje Cuenta B',
        ),
      );
      final tripService = FakeItineraryService()
        ..fetch = () => slowFirstAccount.future;
      final rig = _Rig([_place(1, 'Café Centro')], itineraryService: tripService);
      rig.backendAuth.fetchProfile = (id) async => UserProfile.fromJson(
        profileFixture(authId: id)
          ..['id'] = id == testAuthId ? testProfileId : otherProfileId,
      );
      await rig.mount(tester, '/inicio', settle: false);

      // Cambia a otra cuenta antes de que responda la consulta de la primera cuenta.
      tripService.fetch = () async => [tripB];
      rig.backendAuth.emit(
        const AuthUser(id: otherAuthId, email: 'other@example.invalid'),
      );
      await tester.pumpAndSettle();
      slowFirstAccount.complete([tripA]);
      await tester.pumpAndSettle();
      expect(find.text('Viaje Cuenta A'), findsNothing);
      expect(find.text('Viaje Cuenta B'), findsOneWidget);

      // Si falla la carga en una nueva cuenta, muestra error y NO el card de estado vacío (UX-2).
      tripService.fetch = () async =>
          throw const ItineraryServiceException(ItineraryFailure.network);
      rig.backendAuth.emit(testAuthUser);
      await tester.pumpAndSettle();
      expect(
        find.text('Reintentar consulta de itinerarios'),
        findsOneWidget,
      );
      expect(
        find.text('Elige un itinerario o una misión para retomar aquí.'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'al perder elegibilidad un comercio se retira de Ficha, Mapa, Explorar e Inicio y un catálogo vacío no muestra datos demostrativos',
    (tester) async {
      final primero = _place(1, 'Café Elegible', latitude: 25.54);
      final segundo = _place(2, 'Museo Vigente', category: 'Cultura', latitude: 25.56);
      final rig = _Rig([primero, segundo]);

      // 1. Ficha abierta: el comercio aparece inicialmente y desaparece tras revalidar.
      await rig.mount(tester, '/comercio/${primero.id}');
      expect(find.text('Café Elegible'), findsOneWidget);

      rig.backend.places = [segundo];
      await rig.catalog.revalidate(force: true);
      await tester.pumpAndSettle();
      expect(find.text('Café Elegible'), findsNothing);
      expect(
        find.text('El establecimiento no está disponible en esta sesión.'),
        findsOneWidget,
      );

      // 2. Mapa general: muestra solo el comercio aún elegible y retira pines cuando queda vacío.
      rig.router.go('/mapa?vista=general');
      await tester.pumpAndSettle();
      final points = rig.maps.single.annotations.points;
      expect(points.lastOptions, hasLength(1));
      expect(find.text('Museo Vigente'), findsOneWidget);
      expect(find.text('Café Elegible'), findsNothing);

      rig.backend.places = const [];
      await rig.catalog.revalidate(force: true);
      await tester.pumpAndSettle();
      expect(points.added, isEmpty);
      expect(
        find.text(
          'Vista regional de referencia. No hay ubicaciones comerciales disponibles.',
        ),
        findsOneWidget,
      );

      // 3. Explorar con catálogo elegible vacío: sin comercios ni experiencias demo.
      rig.router.go('/explorar');
      await tester.pumpAndSettle();
      expect(
        find.text('No hay establecimientos disponibles para esta cuenta.'),
        findsOneWidget,
      );
      expect(find.text('Museo Vigente'), findsNothing);
      expect(find.text('Catálogo de demostración'), findsNothing);

      // 4. Inicio con catálogo elegible vacío: sin comercios ni selección demostrativa.
      rig.router.go('/inicio');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('No hay establecimientos disponibles para esta cuenta.'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('No hay establecimientos disponibles para esta cuenta.'),
        findsOneWidget,
      );
      expect(find.text('Selección de demostración'), findsNothing);
      expect(find.text('Museo Vigente'), findsNothing);
    },
  );
}
