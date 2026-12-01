import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../controllers/itinerary_map_controller.dart';
import '../models/commercial_place.dart';
import 'commercial_catalog_view.dart';
import 'commercial_map_view.dart';
import 'widgets/viex_ui.dart';

typedef MapCanvasBuilder = Widget Function(BuildContext, List<MappedActivity>);
typedef NativeMapBuilder = Widget Function(
  CameraViewportState,
  Future<void> Function(MapboxMap),
);

Map<CommercialPoint, List<MappedActivity>> groupItineraryMarkers(
  Iterable<MappedActivity> markers,
) {
  final groups = <CommercialPoint, List<MappedActivity>>{};
  for (final item in markers) {
    if (!item.hasMarker) continue;
    final point = (
      latitude: item.activity.latitude!,
      longitude: item.activity.longitude!,
    );
    groups.putIfAbsent(point, () => []).add(item);
  }
  return groups;
}

/// La misma vista de mapa, alimentada por la selección autenticada.
class MapView extends StatefulWidget {
  const MapView({
    super.key,
    this.controller,
    this.mapCanvasBuilder,
    this.nativeMapBuilder,
    this.markerImageBuilder,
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

  @visibleForTesting
  final CommercialMarkerImageBuilder? markerImageBuilder;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  CommercialPoint? _selectedPoint;
  Object? _lastContextKey;
  Object? _lastRetryContext;

  void _selectPoint(CommercialPoint point) {
    if (!mounted) return;
    setState(() => _selectedPoint = point);
  }

  void _clearSelection() {
    if (!mounted || _selectedPoint == null) return;
    setState(() => _selectedPoint = null);
  }

  @override
  Widget build(BuildContext context) => widget.controller == null
      ? _content(context)
      : ListenableBuilder(
          listenable: widget.controller!,
          builder: (context, _) => _content(context),
        );

  Widget _content(BuildContext context) {
    final controller = widget.controller;
    final candidate = widget.general
        ? null
        : widget.originalOnly
        ? controller?.originalItinerary
        : controller?.itinerary;
    final itinerary =
        widget.expectedItineraryId == null ||
            candidate?.id == widget.expectedItineraryId
        ? candidate
        : null;
    final contextKey = (
      widget.originalOnly,
      itinerary?.id,
      itinerary?.contentRevision,
      widget.expectedItineraryId,
    );
    if (_lastContextKey != contextKey) {
      _lastContextKey = contextKey;
      _selectedPoint = null;
    }
    if (itinerary != null &&
        controller != null &&
        controller.canRetryCatalogVerification &&
        !controller.hasCatalogVerificationError &&
        _lastRetryContext != contextKey) {
      _lastRetryContext = contextKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(controller.retryCatalogVerification());
      });
    }
    final activities = itinerary == null
        ? const <MappedActivity>[]
        : (widget.originalOnly
              ? controller!.originalActivities
              : controller!.activities);
    final cameraTarget = MapCameraTarget.resolve(
      itinerary?.destination,
      activities,
    );
    final markers = activities
        .where((activity) => activity.hasMarker)
        .toList(growable: false);
    final groups = groupItineraryMarkers(markers);
    final selectedPoint =
        _selectedPoint != null && groups.containsKey(_selectedPoint)
        ? _selectedPoint
        : null;
    final selectedItems = selectedPoint == null ? null : groups[selectedPoint];
    final verifying =
        itinerary != null &&
        (controller?.isVerifyingCommercialLocations ?? false);
    final verificationError =
        itinerary != null && (controller?.hasCatalogVerificationError ?? false);

    return SafeArea(
      child: Column(
        children: [
          Expanded(
            flex: widget.general ? 6 : 2,
            child: KeyedSubtree(
              key: ValueKey((
                widget.originalOnly,
                itinerary,
                widget.originalOnly || itinerary == null
                    ? null
                    : controller?.renderContext,
              )),
              child:
                  widget.mapCanvasBuilder?.call(context, markers) ??
                  _NativeItineraryMap(
                    markers: markers,
                    cameraTarget: cameraTarget,
                    nativeMapBuilder: widget.nativeMapBuilder,
                    markerImageBuilder: widget.markerImageBuilder,
                    selectedPoint: selectedPoint,
                    onMarkerSelected: _selectPoint,
                  ),
            ),
          ),
          Expanded(
            flex: widget.general ? 1 : 3,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(overscroll: false),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    widget.general || itinerary == null
                        ? 'Vista regional de referencia alrededor de Torreón.'
                        : cameraTarget.label,
                    key: const Key('map-camera-reference'),
                  ),
                  const SizedBox(height: 8),
                  if (widget.general)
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
                    Builder(
                      builder: (_) {
                        final suggestedCount = activities
                            .where(
                              (item) => item.state == MapActivityState.suggested,
                            )
                            .length;
                        if (widget.originalOnly || suggestedCount == 0) {
                          return Text(
                            '${activities.length} actividades originales · ${markers.length} ubicaciones disponibles',
                          );
                        }
                        final keptCount = activities
                            .where((item) => item.state == MapActivityState.kept)
                            .length;
                        final removedCount = activities
                            .where(
                              (item) => item.state == MapActivityState.removed,
                            )
                            .length;
                        final activeCount = keptCount + suggestedCount;
                        return Text(
                          '$activeCount actividades en simulación ($keptCount conservadas, '
                          '$suggestedCount sugeridas · $removedCount retiradas) · '
                          '${markers.length} ubicaciones disponibles',
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    if (!widget.originalOnly && controller!.hasInconsistency)
                      const Text(
                        'No se puede relacionar de forma fiable esta simulación con el itinerario consultado. '
                        'Se muestran los originales sin asignar estados conservada/retirada.',
                        key: Key('map-inconsistency'),
                      ),
                    if (activities.any(
                      (item) =>
                          item.state == MapActivityState.kept ||
                          item.state == MapActivityState.removed ||
                          item.state == MapActivityState.suggested,
                    ))
                      const Text(
                        'Comparación con la versión consultada. Simulación no guardada; el itinerario original no cambió.',
                      ),
                    if (verifying) ...[
                      const LinearProgressIndicator(
                        semanticsLabel: 'Verificando ubicaciones comerciales',
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Verificando ubicaciones con el catálogo comercial…',
                      ),
                    ] else if (markers.isEmpty) ...[
                      const Text(
                        'No hay coordenadas utilizables con procedencia aceptada. '
                        'El mapa permanece disponible, sin marcadores del itinerario.',
                        key: Key('map-no-coordinates'),
                      ),
                      if (verificationError)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            onPressed: () =>
                                unawaited(controller!.retryCatalogVerification()),
                            child: const Text('Reintentar verificación'),
                          ),
                        ),
                    ],
                    if (selectedItems != null) ...[
                      const SizedBox(height: 8),
                      _SelectedMarkerCard(
                        items: selectedItems,
                        originalOnly: widget.originalOnly,
                        onClear: _clearSelection,
                      ),
                    ],
                    const SizedBox(height: 8),
                    for (final (index, item) in activities.indexed)
                      _ActivityMapCard(
                        key: ValueKey(
                          widget.originalOnly
                              ? (index, item.activity.id)
                              : 'map-activity-${item.activity.id}',
                        ),
                        item: item,
                        originalOnly: widget.originalOnly,
                        selected:
                            item.hasMarker &&
                            selectedPoint ==
                                (
                                  latitude: item.activity.latitude!,
                                  longitude: item.activity.longitude!,
                                ),
                        onTap: item.hasMarker
                            ? () => _selectPoint((
                                latitude: item.activity.latitude!,
                                longitude: item.activity.longitude!,
                              ))
                            : null,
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

class _SelectedMarkerCard extends StatelessWidget {
  const _SelectedMarkerCard({
    required this.items,
    required this.originalOnly,
    required this.onClear,
  });

  final List<MappedActivity> items;
  final bool originalOnly;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final first = items.first;
    final place = items
        .map((item) => item.commercialPlace)
        .whereType<CommercialPlace>()
        .firstOrNull;
    final heading =
        first.activity.placeName ?? place?.name ?? first.activity.name;
    final address = first.activity.address ?? place?.address;
    return Card(
      key: const Key('map-selected-marker'),
      color: ViexPalette.sand,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                items.length == 1
                    ? heading
                    : '$heading · ${items.length} actividades en este establecimiento',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (items.length > 1)
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    originalOnly
                        ? item.activity.name
                        : [
                            '${item.activity.name} (${item.stateLabel})',
                            if (item.replacesActivityName != null)
                              'Sustituye a: ${item.replacesActivityName!}',
                          ].join(' · '),
                  ),
                )
            else ...[
              if (first.activity.name != heading) Text(first.activity.name),
              if (!originalOnly && first.replacesActivityName != null)
                Text('Sustituye a: ${first.replacesActivityName!}'),
            ],
            if (address != null) ...[
              const SizedBox(height: 2),
              Text(address, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (place != null)
                  FilledButton.tonalIcon(
                    key: Key('map-open-commercial-${place.id}'),
                    onPressed: () =>
                        openCommercialPlace(context, place, fromMap: true),
                    icon: const Icon(Icons.storefront_outlined),
                    label: const Text('Ver establecimiento'),
                  ),
                TextButton(
                  onPressed: onClear,
                  child: const Text('Ver todos'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityMapCard extends StatelessWidget {
  const _ActivityMapCard({
    super.key,
    required this.item,
    required this.originalOnly,
    required this.selected,
    required this.onTap,
  });

  final MappedActivity item;
  final bool originalOnly;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final place = item.commercialPlace;
    return Card(
      color: selected ? ViexPalette.sand : null,
      shape: selected
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: ViexPalette.blue),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            onTap: onTap,
            leading: Icon(
              markerIcon(item.state),
              color: markerColor(item.state),
            ),
            title: Text(item.activity.name),
            subtitle: Text(
              [
                if (item.activity.placeName != null) item.activity.placeName!,
                if (item.activity.address != null) item.activity.address!,
                originalOnly ? 'Actividad original' : item.stateLabel,
                if (!originalOnly && item.replacesActivityName != null)
                  'Sustituye a: ${item.replacesActivityName!}',
                if (!originalOnly && item.replacedByName != null)
                  'Sustituida por: ${item.replacedByName!}',
                item.locationLabel,
              ].join('\n'),
            ),
          ),
          if (place != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () =>
                      openCommercialPlace(context, place, fromMap: true),
                  icon: const Icon(Icons.storefront_outlined),
                  label: const Text('Ver establecimiento'),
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
  MapActivityState.suggested => ViexPalette.blueDeep,
  MapActivityState.original => ViexPalette.blue,
  MapActivityState.inconsistent => ViexPalette.muted,
};

IconData markerIcon(MapActivityState state) => switch (state) {
  MapActivityState.kept => Icons.check_circle_outline,
  MapActivityState.removed => Icons.remove_circle_outline,
  MapActivityState.suggested => Icons.swap_horizontal_circle_outlined,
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

PointAnnotationOptions groupedMarkerOptionsFor(List<MappedActivity> items) {
  if (items.isEmpty || items.any((item) => !item.hasMarker)) {
    throw ArgumentError('La ubicación no está aprobada.');
  }
  if (items.length == 1) return markerOptionsFor(items.single);
  final first = items.first;
  final placeName = first.activity.placeName ?? first.commercialPlace?.name;
  final label = placeName != null && placeName.isNotEmpty
      ? '$placeName · ${items.length} actividades'
      : '${first.activity.name} (+${items.length - 1})';
  final states = items.map((item) => item.state).toSet();
  final color = states.length == 1
      ? markerColor(states.single)
      : ViexPalette.blue;
  return PointAnnotationOptions(
    geometry: Point(
      coordinates: Position(first.activity.longitude!, first.activity.latitude!),
    ),
    textField: label,
    textColor: color.toARGB32(),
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
    this.markerImageBuilder,
    this.selectedPoint,
    this.onMarkerSelected,
  });
  final List<MappedActivity> markers;
  final MapCameraTarget cameraTarget;
  final NativeMapBuilder? nativeMapBuilder;
  final CommercialMarkerImageBuilder? markerImageBuilder;
  final CommercialPoint? selectedPoint;
  final ValueChanged<CommercialPoint>? onMarkerSelected;
  @override
  State<_NativeItineraryMap> createState() => _NativeItineraryMapState();
}

class _NativeItineraryMapState extends State<_NativeItineraryMap> {
  bool _failed = false;
  int _nativeGeneration = 0;
  MapboxMap? _map;
  PointAnnotationManager? _manager;
  Cancelable? _tap;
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

  bool _sameGroups(
    Map<CommercialPoint, List<MappedActivity>> a,
    Map<CommercialPoint, List<MappedActivity>> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null || other.length != entry.value.length) return false;
      for (var i = 0; i < other.length; i++) {
        if (other[i].activity.id != entry.value[i].activity.id ||
            other[i].activity.name != entry.value[i].activity.name ||
            other[i].state != entry.value[i].state ||
            other[i].commercialPlace?.id != entry.value[i].commercialPlace?.id) {
          return false;
        }
      }
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant _NativeItineraryMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final groupsChanged = !_sameGroups(
      groupItineraryMarkers(oldWidget.markers),
      groupItineraryMarkers(widget.markers),
    );
    final selectionChanged = oldWidget.selectedPoint != widget.selectedPoint;
    if (_map != null && (groupsChanged || selectionChanged)) {
      unawaited(_syncAnnotations(moveCamera: true));
    }
  }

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

  Future<PointAnnotationOptions> _buildGroupOption(
    List<MappedActivity> items, {
    required bool selected,
  }) async {
    final base = groupedMarkerOptionsFor(items);
    final builder =
        widget.markerImageBuilder ??
        (widget.nativeMapBuilder != null ? null : renderCommercialMarkerPng);
    if (builder == null) return base;
    final first = items.first;
    final icon = commercialCategoryIcon(
      first.commercialPlace?.category ?? first.activity.category,
    );
    final image = await builder(icon, items.length, selected: selected);
    if (image == null) return base;
    return PointAnnotationOptions(
      geometry: base.geometry,
      image: image,
      iconAnchor: IconAnchor.BOTTOM,
      iconSize: selected ? 0.82 : 0.72,
      symbolSortKey: selected ? 10 : 1,
      textField: base.textField,
      textAnchor: TextAnchor.TOP,
      textOffset: const [0, 0.35],
      textColor: base.textColor,
      textHaloColor: base.textHaloColor,
      textHaloWidth: base.textHaloWidth,
      textSize: 12,
    );
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    if (!mounted) return;
    _map = map;
    _manager = null;
    _tap?.cancel();
    _tap = null;
    final generation = ++_nativeGeneration;
    await _configureMetricScaleBar(map);
    if (!_isCurrent(generation)) return;
    try {
      final manager = await map.annotations.createPointAnnotationManager();
      if (!_isCurrent(generation)) {
        unawaited(_cleanupManager(map, manager));
        return;
      }
      _manager = manager;
      await manager.setTextAllowOverlap(true);
      if (!_isCurrent(generation)) return;
      try {
        await manager.setIconAllowOverlap(true);
      } catch (_) {
        // Dobles mínimos de prueba pueden no implementar setIconAllowOverlap.
      }
      if (!_isCurrent(generation) || widget.markers.isEmpty) return;
      await _syncAnnotations(generation: generation, moveCamera: true);
    } catch (_) {
      // Sin cuerpos remotos, tokens ni datos de usuario en los diagnósticos.
      if (_isCurrent(generation)) {
        debugPrint('VIEX Mapbox: no se pudo preparar la capa de anotaciones.');
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _syncAnnotations({
    int? generation,
    required bool moveCamera,
  }) async {
    final map = _map;
    if (!mounted || map == null) return;
    final currentGeneration = generation ?? ++_nativeGeneration;
    _tap?.cancel();
    _tap = null;
    final groups = groupItineraryMarkers(widget.markers);
    final entries = groups.entries.toList(growable: false);
    try {
      var manager = _manager;
      if (manager == null) {
        if (entries.isEmpty) {
          if (_failed && mounted) setState(() => _failed = false);
          if (moveCamera) {
            await map.setCamera(
              CameraOptions(
                center: Point(
                  coordinates: Position(
                    widget.cameraTarget.longitude,
                    widget.cameraTarget.latitude,
                  ),
                ),
                zoom: widget.cameraTarget.zoom,
              ),
            );
          }
          return;
        }
        manager = await map.annotations.createPointAnnotationManager();
        if (!_isCurrent(currentGeneration)) {
          unawaited(_cleanupManager(map, manager));
          return;
        }
        _manager = manager;
        await manager.setTextAllowOverlap(true);
        if (!_isCurrent(currentGeneration)) return;
        try {
          await manager.setIconAllowOverlap(true);
        } catch (_) {}
        if (!_isCurrent(currentGeneration)) return;
      } else if (generation == null) {
        try {
          await manager.deleteAll();
        } catch (_) {}
        if (!_isCurrent(currentGeneration)) return;
      }

      if (entries.isEmpty) {
        if (_failed && mounted) setState(() => _failed = false);
        if (moveCamera) {
          await map.setCamera(
            CameraOptions(
              center: Point(
                coordinates: Position(
                  widget.cameraTarget.longitude,
                  widget.cameraTarget.latitude,
                ),
              ),
              zoom: widget.cameraTarget.zoom,
            ),
          );
        }
        return;
      }

      final options = <PointAnnotationOptions>[];
      for (final entry in entries) {
        options.add(
          await _buildGroupOption(
            entry.value,
            selected: entry.key == widget.selectedPoint,
          ),
        );
        if (!_isCurrent(currentGeneration)) return;
      }
      final created = await manager.createMulti(options);
      if (!_isCurrent(currentGeneration)) return;
      final byId = <String, CommercialPoint>{};
      for (var i = 0; i < entries.length && i < created.length; i++) {
        if (created[i] case final annotation?) {
          byId[annotation.id] = entries[i].key;
        }
      }
      try {
        _tap = manager.tapEvents(
          onTap: (annotation) {
            if (!_isCurrent(currentGeneration)) return;
            if (byId[annotation.id] case final point?) {
              widget.onMarkerSelected?.call(point);
            }
          },
        );
      } catch (_) {
        // Dobles mínimos de prueba pueden no implementar tapEvents.
      }
      if (_failed && mounted) setState(() => _failed = false);
      if (moveCamera) {
        final selected = widget.selectedPoint;
        if (selected != null && groups.containsKey(selected)) {
          await map.setCamera(
            CameraOptions(
              center: Point(
                coordinates: Position(selected.longitude, selected.latitude),
              ),
              zoom: 15,
            ),
          );
        } else if (entries.length == 1) {
          final point = entries.single.key;
          await map.setCamera(
            CameraOptions(
              center: Point(
                coordinates: Position(point.longitude, point.latitude),
              ),
              zoom: 14,
            ),
          );
        } else {
          final camera = await map.cameraForCoordinatesPadding(
            entries
                .map(
                  (entry) => Point(
                    coordinates: Position(
                      entry.key.longitude,
                      entry.key.latitude,
                    ),
                  ),
                )
                .toList(growable: false),
            CameraOptions(),
            MbxEdgeInsets(top: 32, left: 32, bottom: 32, right: 32),
            14,
            null,
          );
          if (_isCurrent(currentGeneration)) await map.setCamera(camera);
        }
      }
    } catch (_) {
      // Sin cuerpos remotos, tokens ni datos de usuario en los diagnósticos.
      if (_isCurrent(currentGeneration)) {
        debugPrint('VIEX Mapbox: no se pudo preparar la capa de anotaciones.');
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _cleanupManager(
    MapboxMap map,
    PointAnnotationManager manager,
  ) async {
    try {
      await manager.deleteAll();
      await map.annotations.removeAnnotationManager(manager);
    } catch (_) {
      // La superficie nativa puede haberse liberado al desmontar la vista.
    }
  }

  @override
  void dispose() {
    ++_nativeGeneration;
    _tap?.cancel();
    _tap = null;
    final map = _map;
    final manager = _manager;
    _map = null;
    _manager = null;
    if (map != null && manager != null) {
      unawaited(_cleanupManager(map, manager));
    }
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
