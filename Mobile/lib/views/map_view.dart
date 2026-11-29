import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../controllers/itinerary_map_controller.dart';
import 'widgets/viex_ui.dart';

typedef MapCanvasBuilder = Widget Function(BuildContext, List<MappedActivity>);
typedef NativeMapBuilder = Widget Function(
  CameraViewportState,
  Future<void> Function(MapboxMap),
);

/// La misma vista de mapa, alimentada por la selección autenticada.
class MapView extends StatelessWidget {
  const MapView({
    super.key,
    this.controller,
    this.mapCanvasBuilder,
    this.nativeMapBuilder,
    this.general = false,
    this.originalOnly = false,
    this.expectedItineraryId,
  });
  final ItineraryMapController? controller;
  final bool general;
  final bool originalOnly;
  final String? expectedItineraryId;

  /// Sustituye solo la superficie nativa en pruebas sin token, red ni plataforma.
  final MapCanvasBuilder? mapCanvasBuilder;

  /// Permite probar el ciclo de vida real de esta vista sin iniciar el SDK nativo.
  @visibleForTesting
  final NativeMapBuilder? nativeMapBuilder;

  @override
  Widget build(BuildContext context) => controller == null
      ? _content(context)
      : ListenableBuilder(
          listenable: controller!,
          builder: (context, _) => _content(context),
        );

  Widget _content(BuildContext context) {
    final candidate = general
        ? null
        : originalOnly
        ? controller?.originalItinerary
        : controller?.itinerary;
    final itinerary =
        expectedItineraryId == null || candidate?.id == expectedItineraryId
        ? candidate
        : null;
    final activities = itinerary == null
        ? const <MappedActivity>[]
        : (originalOnly
              ? controller!.originalActivities
              : controller!.activities);
    final cameraTarget = MapCameraTarget.resolve(
      itinerary?.destination,
      activities,
    );
    final markers = activities
        .where((activity) => activity.hasMarker)
        .toList(growable: false);
    return SafeArea(
      child: Column(
        children: [
          Expanded(
            flex: general ? 6 : 2,
            child: KeyedSubtree(
              key: ValueKey((
                originalOnly,
                itinerary,
                originalOnly || itinerary == null
                    ? null
                    : controller?.renderContext,
              )),
              child:
                  mapCanvasBuilder?.call(context, markers) ??
                  _NativeItineraryMap(
                    markers: markers,
                    cameraTarget: cameraTarget,
                    nativeMapBuilder: nativeMapBuilder,
                  ),
            ),
          ),
          Expanded(
            flex: general ? 1 : 3,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(overscroll: false),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    general || itinerary == null
                        ? 'Vista regional de referencia alrededor de Torreón.'
                        : cameraTarget.label,
                    key: const Key('map-camera-reference'),
                  ),
                  const SizedBox(height: 8),
                  if (general)
                    const Text(
                      'El catálogo todavía no tiene ubicaciones publicadas en este mapa.',
                    )
                  else if (itinerary == null)
                    const Text(
                      'Selecciona un itinerario propio en Mis itinerarios o en Presupuesto para verlo aquí.',
                    )
                  else ...[
                    Text(
                      itinerary.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${activities.length} actividades originales · ${markers.length} ubicaciones disponibles',
                    ),
                    const SizedBox(height: 8),
                    if (!originalOnly && controller!.hasInconsistency)
                      const Text(
                        'No se puede relacionar de forma fiable esta simulación con el itinerario consultado. '
                        'Se muestran los originales sin asignar estados conservada/retirada.',
                        key: Key('map-inconsistency'),
                      ),
                    if (activities.any(
                      (item) =>
                          item.state == MapActivityState.kept ||
                          item.state == MapActivityState.removed,
                    ))
                      const Text(
                        'Comparación con la versión consultada. Simulación no guardada; el itinerario original no cambió.',
                      ),
                    if (markers.isEmpty)
                      const Text(
                        'No hay coordenadas utilizables con procedencia aceptada. '
                        'El mapa permanece disponible, sin marcadores del itinerario.',
                        key: Key('map-no-coordinates'),
                      ),
                    const SizedBox(height: 8),
                    for (final (index, item) in activities.indexed)
                      Card(
                        child: ListTile(
                          key: ValueKey(
                            originalOnly
                                ? (index, item.activity.id)
                                : 'map-activity-${item.activity.id}',
                          ),
                          leading: Icon(
                            markerIcon(item.state),
                            color: markerColor(item.state),
                          ),
                          title: Text(item.activity.name),
                          subtitle: Text(
                            [
                              if (item.activity.placeName != null)
                                item.activity.placeName!,
                              if (item.activity.address != null)
                                item.activity.address!,
                              originalOnly
                                  ? 'Actividad original'
                                  : item.stateLabel,
                              item.locationLabel,
                            ].join('\n'),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Color markerColor(MapActivityState state) => switch (state) {
  MapActivityState.kept => ViexPalette.success,
  MapActivityState.removed => ViexPalette.warning,
  MapActivityState.original => ViexPalette.blue,
  MapActivityState.inconsistent => ViexPalette.muted,
};

IconData markerIcon(MapActivityState state) => switch (state) {
  MapActivityState.kept => Icons.check_circle_outline,
  MapActivityState.removed => Icons.remove_circle_outline,
  MapActivityState.original => Icons.place_outlined,
  MapActivityState.inconsistent => Icons.help_outline,
};

PointAnnotationOptions markerOptionsFor(MappedActivity item) {
  if (!item.hasMarker) throw ArgumentError('La ubicación no está aprobada.');
  return PointAnnotationOptions(
    geometry: Point(
      coordinates: Position(item.activity.longitude!, item.activity.latitude!),
    ),
    textField: '${item.activity.name} · ${item.stateLabel}',
    textColor: markerColor(item.state).toARGB32(),
    textHaloColor: Colors.white.toARGB32(),
    textHaloWidth: 1.5,
    textSize: 14,
  );
}

class _NativeItineraryMap extends StatefulWidget {
  const _NativeItineraryMap({
    required this.markers,
    required this.cameraTarget,
    this.nativeMapBuilder,
  });
  final List<MappedActivity> markers;
  final MapCameraTarget cameraTarget;
  final NativeMapBuilder? nativeMapBuilder;
  @override
  State<_NativeItineraryMap> createState() => _NativeItineraryMapState();
}

class _NativeItineraryMapState extends State<_NativeItineraryMap> {
  bool _failed = false;
  int _nativeGeneration = 0;
  // MapWidget compara viewport durante didUpdateWidget: conservar la misma
  // instancia evita transiciones que deshagan pan/zoom tras reconstrucciones.
  late final _initialViewport = CameraViewportState(
    center: Point(
      coordinates: Position(
        widget.cameraTarget.longitude,
        widget.cameraTarget.latitude,
      ),
    ),
    zoom: widget.cameraTarget.zoom,
  );
  bool _isCurrent(int generation) => mounted && generation == _nativeGeneration;

  Future<void> _configureMetricScaleBar(MapboxMap map) async {
    try {
      await map.scaleBar.updateSettings(
        ScaleBarSettings(
          enabled: true,
          isMetricUnits: true,
          distanceUnits: DistanceUnits.METRIC,
        ),
      );
    } catch (_) {
      // Dobles de prueba sin scaleBar no bloquean la creación de anotaciones.
    }
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    if (!mounted) return;
    final generation = ++_nativeGeneration;
    await _configureMetricScaleBar(map);
    if (!_isCurrent(generation)) return;
    try {
      final annotations = await map.annotations.createPointAnnotationManager();
      if (!_isCurrent(generation)) return;
      await annotations.setTextAllowOverlap(true);
      if (!_isCurrent(generation) || widget.markers.isEmpty) return;
      await annotations.createMulti(
        widget.markers.map(markerOptionsFor).toList(growable: false),
      );
      if (!_isCurrent(generation)) return;
      final camera = await map.cameraForCoordinatesPadding(
        widget.markers
            .map(
              (item) => Point(
                coordinates: Position(
                  item.activity.longitude!,
                  item.activity.latitude!,
                ),
              ),
            )
            .toList(growable: false),
        CameraOptions(),
        MbxEdgeInsets(top: 32, left: 32, bottom: 32, right: 32),
        14,
        null,
      );
      if (_isCurrent(generation)) await map.setCamera(camera);
    } catch (_) {
      // Sin cuerpos remotos, tokens ni datos de usuario en los diagnósticos.
      if (_isCurrent(generation)) {
        debugPrint('VIEX Mapbox: no se pudo preparar la capa de anotaciones.');
        setState(() => _failed = true);
      }
    }
  }

  @override
  void dispose() {
    ++_nativeGeneration;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.nativeMapBuilder?.call(_initialViewport, _onMapCreated) ??
          MapWidget(viewport: _initialViewport, onMapCreated: _onMapCreated),
      if (_failed)
        const Align(
          alignment: Alignment.topCenter,
          child: Material(
            child: Text(
              'No se pudieron mostrar las ubicaciones. La lista sigue disponible.',
            ),
          ),
        ),
    ],
  );
}
