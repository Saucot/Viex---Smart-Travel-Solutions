import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../controllers/commercial_catalog_controller.dart';
import '../controllers/gps_controller.dart';
import '../controllers/gps_lifecycle_binding.dart';
import '../controllers/itinerary_map_controller.dart';
import '../models/commercial_place.dart';
import '../models/device_location.dart';
import '../services/device_location_service.dart';
import 'commercial_catalog_view.dart';
import 'gps_view.dart';
import 'map_view.dart';
import 'widgets/viex_ui.dart';

typedef CommercialMarkerImageBuilder =
    Future<Uint8List?> Function(IconData icon, int count, {bool selected});

Map<CommercialPoint, List<CommercialPlace>> groupCommercialPoints(
  Iterable<CommercialPlace> places,
) {
  final groups = <CommercialPoint, List<CommercialPlace>>{};
  for (final place in places) {
    if (place.point case final point?) {
      groups.putIfAbsent(point, () => []).add(place);
    }
  }
  return groups;
}

IconData commercialGroupIcon(List<CommercialPlace> places) {
  if (places.isEmpty) return Icons.storefront_outlined;
  final icons = places
      .map((place) => commercialCategoryIcon(place.category))
      .toSet();
  return icons.length == 1 ? icons.single : Icons.layers_outlined;
}

final Map<(int, int, bool), Uint8List> _markerPngCache = {};
Uint8List? _userMarkerPngCache;

/// Genera un pin PNG con punta inferior (IconAnchor.BOTTOM) e identidad VIEX.
Future<Uint8List?> renderCommercialMarkerPng(
  IconData icon,
  int count, {
  bool selected = false,
}) async {
  final normalizedCount = count <= 1 ? 1 : (count > 9 ? 10 : count);
  final cacheKey = (icon.codePoint, normalizedCount, selected);
  if (_markerPngCache[cacheKey] case final cached?) return cached;

  final width = selected ? 128 : 112;
  final height = selected ? 150 : 132;
  final w = width.toDouble();
  final h = height.toDouble();
  final cx = w / 2;
  final headRadius = selected ? 44.0 : 38.0;
  final headCy = selected ? 54.0 : 48.0;
  final tipY = h - 8.0;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  // Sombra suave bajo el pin para contraste sobre calles y POIs del mapa base.
  canvas.drawOval(
    Rect.fromCenter(center: Offset(cx, tipY + 1), width: 34, height: 10),
    Paint()..color = const Color(0x40000000),
  );

  Path pinPath(double inset) {
    final r = headRadius - inset;
    final path = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, headCy), radius: r))
      ..moveTo(cx - r * 0.62, headCy + r * 0.65)
      ..lineTo(cx, tipY - inset * 1.1)
      ..lineTo(cx + r * 0.62, headCy + r * 0.65)
      ..close();
    return path;
  }

  // Aro exterior de selección (alto contraste dentro de la paleta VIEX).
  if (selected) {
    canvas.drawCircle(
      Offset(cx, headCy),
      headRadius + 6,
      Paint()..color = ViexPalette.cyan,
    );
  }

  // Borde blanco y cuerpo principal VIEX.
  canvas.drawPath(pinPath(0), Paint()..color = Colors.white);
  canvas.drawPath(
    pinPath(6),
    Paint()..color = selected ? ViexPalette.blue : ViexPalette.blueDeep,
  );

  // Icono de categoría centrado en la cabeza del pin.
  final iconPainter = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        color: Colors.white,
        fontSize: selected ? 44 : 38,
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  iconPainter.paint(
    canvas,
    Offset(cx - iconPainter.width / 2, headCy - iconPainter.height / 2),
  );
  iconPainter.dispose();

  // Insignia numérica cuando existen múltiples comercios en la misma coordenada.
  if (normalizedCount > 1) {
    final badgeCenter = Offset(w - 24, 24);
    canvas.drawCircle(badgeCenter, 19, Paint()..color = Colors.white);
    canvas.drawCircle(
      badgeCenter,
      15.5,
      Paint()..color = selected ? ViexPalette.blueDeep : ViexPalette.blue,
    );
    final label = normalizedCount > 9 ? '9+' : '$normalizedCount';
    final countPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    countPainter.paint(
      canvas,
      Offset(
        badgeCenter.dx - countPainter.width / 2,
        badgeCenter.dy - countPainter.height / 2,
      ),
    );
    countPainter.dispose();
  }

  final picture = recorder.endRecording();
  ui.Image? image;
  try {
    image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    _markerPngCache[cacheKey] = bytes;
    return bytes;
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    picture.dispose();
  }
}

/// Indicador circular diferenciado para la ubicación puntual del usuario.
Future<Uint8List?> renderUserLocationMarkerPng() async {
  if (_userMarkerPngCache case final cached?) return cached;
  const size = 72;
  const center = Offset(36, 36);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawCircle(
    center,
    32,
    Paint()..color = ViexPalette.cyan.withValues(alpha: 0.28),
  );
  canvas.drawCircle(center, 18, Paint()..color = Colors.white);
  canvas.drawCircle(center, 13, Paint()..color = ViexPalette.blue);
  final picture = recorder.endRecording();
  ui.Image? image;
  try {
    image = await picture.toImage(size, size);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    _userMarkerPngCache = bytes;
    return bytes;
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    picture.dispose();
  }
}

class CommercialMapView extends StatelessWidget {
  const CommercialMapView({
    super.key,
    required this.catalog,
    this.focusId,
    this.nativeMapBuilder,
    this.markerImageBuilder,
    this.proximityService,
    this.now,
  });
  final CommercialCatalogController catalog;
  final String? focusId;
  final NativeMapBuilder? nativeMapBuilder;
  final CommercialMarkerImageBuilder? markerImageBuilder;
  final DeviceLocationService? proximityService;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        final groups = groupCommercialPoints(catalog.places);
        final focused = focusId == null ? null : catalog.find(focusId!)?.point;
        return _CommercialMapCanvas(
          key: ValueKey(catalog.sessionRevision),
          catalog: catalog,
          groups: groups,
          focused: focused,
          focusRequested: focusId != null,
          loading: catalog.loading,
          hasError: catalog.error != null,
          nativeMapBuilder: nativeMapBuilder,
          markerImageBuilder: markerImageBuilder,
          proximityService: proximityService,
          now: now,
        );
      },
    ),
  );
}

class _CommercialMapCanvas extends StatefulWidget {
  const _CommercialMapCanvas({
    super.key,
    required this.catalog,
    required this.groups,
    required this.focused,
    required this.focusRequested,
    required this.loading,
    required this.hasError,
    this.nativeMapBuilder,
    this.markerImageBuilder,
    this.proximityService,
    this.now,
  });
  final CommercialCatalogController catalog;
  final Map<CommercialPoint, List<CommercialPlace>> groups;
  final CommercialPoint? focused;
  final bool focusRequested;
  final bool loading;
  final bool hasError;
  final NativeMapBuilder? nativeMapBuilder;
  final CommercialMarkerImageBuilder? markerImageBuilder;
  final DeviceLocationService? proximityService;
  final DateTime Function()? now;

  @override
  State<_CommercialMapCanvas> createState() => _CommercialMapCanvasState();
}

class _CommercialMapCanvasState extends State<_CommercialMapCanvas>
    with RouteAware {
  late CommercialPoint? _selected = widget.focused;
  late final _start = widget.focused ?? widget.groups.keys.firstOrNull;
  late final _viewport = CameraViewportState(
    center: _start == null
        ? Point(
            coordinates: Position(
              MapCameraTarget.regional.longitude,
              MapCameraTarget.regional.latitude,
            ),
          )
        : _geometry(_start),
    zoom: _start == null ? MapCameraTarget.regional.zoom : 14,
  );
  late final _gps = GpsController(
    widget.proximityService ?? GeolocatorDeviceLocationService(),
  );
  late final GpsLifecycleBinding _lifecycle;
  ModalRoute<dynamic>? _route;
  Timer? _userExpiry;
  DeviceLocation? _lastCenteredUserLocation;
  bool _hadUserMarker = false;
  MapboxMap? _map;
  PointAnnotationManager? _manager;
  Cancelable? _tap;
  int _generation = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _gps.addListener(_onGpsChanged);
    _lifecycle = GpsLifecycleBinding(
      _gps,
      isCurrent: () => _route?.isCurrent ?? true,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    gpsRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) gpsRouteObserver.subscribe(this, route);
  }

  @override
  void didPushNext() {
    if (_gps.isBusy) _gps.cancelReading();
  }

  @override
  void didPopNext() => _gps.activate();

  DateTime _nowUtc() => (widget.now ?? DateTime.now)().toUtc();

  DeviceLocation? get _validUserLocation {
    final location = _gps.location;
    return location != null && usableCommercialPosition(location, _nowUtc())
        ? location
        : null;
  }

  void _onGpsChanged() {
    _userExpiry?.cancel();
    _userExpiry = null;
    final location = _validUserLocation;
    if (location != null) {
      final remaining = location.timestamp
          .add(commercialPositionMaxAge)
          .difference(_nowUtc());
      if (remaining > Duration.zero) {
        _userExpiry = Timer(remaining, _onUserExpiry);
      }
      final shouldCenter = _lastCenteredUserLocation != location;
      _lastCenteredUserLocation = location;
      _hadUserMarker = true;
      if (_map != null) {
        unawaited(_refreshWithUserLocation(location, center: shouldCenter));
      }
    } else if (_hadUserMarker) {
      _hadUserMarker = false;
      _lastCenteredUserLocation = null;
      if (_map != null) {
        unawaited(_syncAnnotations(moveCamera: false));
      }
    }
    if (mounted) setState(() {});
  }

  void _onUserExpiry() {
    if (!mounted) return;
    final location = _gps.location;
    if (location == null) return;
    final remaining = location.timestamp
        .add(commercialPositionMaxAge)
        .difference(_nowUtc());
    if (remaining > Duration.zero) {
      _userExpiry = Timer(remaining, _onUserExpiry);
      return;
    }
    if (_hadUserMarker) {
      _hadUserMarker = false;
      _lastCenteredUserLocation = null;
      if (_map != null) unawaited(_syncAnnotations(moveCamera: false));
    }
    setState(() {});
  }

  Future<void> _refreshWithUserLocation(
    DeviceLocation location, {
    required bool center,
  }) async {
    final synced = await _syncAnnotations(moveCamera: false);
    if (!synced || !mounted || !center || _validUserLocation != location) {
      return;
    }
    await _moveCameraTo(
      (latitude: location.latitude, longitude: location.longitude),
      zoom: 15,
    );
  }

  Point _geometry(CommercialPoint point) =>
      Point(coordinates: Position(point.longitude, point.latitude));

  bool _sameGroups(
    Map<CommercialPoint, List<CommercialPlace>> a,
    Map<CommercialPoint, List<CommercialPlace>> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null || other.length != entry.value.length) return false;
      for (var i = 0; i < other.length; i++) {
        if (other[i].id != entry.value[i].id ||
            other[i].name != entry.value[i].name ||
            other[i].category != entry.value[i].category) {
          return false;
        }
      }
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant _CommercialMapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    final groupsChanged = !_sameGroups(oldWidget.groups, widget.groups);
    var shouldMoveToFocused = false;
    var selectionChanged = false;
    if (widget.focused != oldWidget.focused && widget.focused != null) {
      if (_selected == null || _selected == oldWidget.focused) {
        selectionChanged = _selected != widget.focused;
        _selected = widget.focused;
        shouldMoveToFocused = true;
      }
    }
    if (_selected != null && !widget.groups.containsKey(_selected)) {
      _selected = null;
      selectionChanged = true;
    }
    if (_map == null) return;
    if (groupsChanged || selectionChanged) {
      final initialDataArrived =
          oldWidget.groups.isEmpty && widget.groups.isNotEmpty;
      unawaited(
        _syncAnnotations(
          moveCamera: initialDataArrived || shouldMoveToFocused,
        ),
      );
    } else if (shouldMoveToFocused && _selected != null) {
      unawaited(_moveCameraTo(_selected!, zoom: 15));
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

  Future<void> _created(MapboxMap map) async {
    if (!mounted) return;
    _map = map;
    _manager = null;
    await _configureMetricScaleBar(map);
    if (!mounted || _map != map) return;
    await _syncAnnotations(moveCamera: true);
  }

  Future<PointAnnotationOptions> _buildOption(
    CommercialPoint point,
    List<CommercialPlace> places, {
    required bool selected,
  }) async {
    final icon = commercialGroupIcon(places);
    final builder =
        widget.markerImageBuilder ??
        (widget.nativeMapBuilder != null ? null : renderCommercialMarkerPng);
    final image = builder == null
        ? null
        : await builder(icon, places.length, selected: selected);
    if (image != null) {
      return PointAnnotationOptions(
        geometry: _geometry(point),
        image: image,
        iconAnchor: IconAnchor.BOTTOM,
        iconSize: selected ? 0.82 : 0.72,
        symbolSortKey: selected ? 10 : 1,
      );
    }
    return PointAnnotationOptions(
      geometry: _geometry(point),
      textField: places.length > 1 ? '● ${places.length}' : '●',
      textSize: selected ? 34 : 28,
      textColor: (selected ? ViexPalette.blue : ViexPalette.blueDeep)
          .toARGB32(),
      textHaloColor: 0xFFFFFFFF,
      textHaloWidth: selected ? 3 : 2,
      symbolSortKey: selected ? 10 : 1,
    );
  }

  Future<PointAnnotationOptions> _buildUserOption(
    DeviceLocation location,
  ) async {
    final image = widget.nativeMapBuilder != null
        ? null
        : await renderUserLocationMarkerPng();
    final point = Point(
      coordinates: Position(location.longitude, location.latitude),
    );
    if (image != null) {
      return PointAnnotationOptions(
        geometry: point,
        image: image,
        iconAnchor: IconAnchor.CENTER,
        iconSize: 0.65,
        symbolSortKey: 20,
      );
    }
    return PointAnnotationOptions(
      geometry: point,
      textField: '◉',
      textSize: 26,
      textColor: ViexPalette.cyan.toARGB32(),
      textHaloColor: 0xFFFFFFFF,
      textHaloWidth: 2.5,
      symbolSortKey: 20,
    );
  }

  Future<bool> _syncAnnotations({required bool moveCamera}) async {
    final map = _map;
    if (!mounted || map == null) return false;
    final generation = ++_generation;
    bool current() => mounted && generation == _generation;
    _tap?.cancel();
    _tap = null;
    final entries = widget.groups.entries.toList(growable: false);
    final userLocation = _validUserLocation;
    try {
      var manager = _manager;
      if (entries.isEmpty && userLocation == null) {
        if (manager != null) {
          await manager.deleteAll();
        }
        if (!current()) return false;
        if (_failed) setState(() => _failed = false);
        if (moveCamera) await _fitAllPoints(generation: generation);
        return current();
      }
      if (manager == null) {
        manager = await map.annotations.createPointAnnotationManager();
        if (!current()) {
          unawaited(_cleanupManager(map, manager));
          return false;
        }
        _manager = manager;
        await manager.setIconAllowOverlap(true);
        if (!current()) return false;
        await manager.setTextAllowOverlap(true);
        if (!current()) return false;
      } else {
        await manager.deleteAll();
        if (!current()) return false;
      }
      final options = <PointAnnotationOptions>[];
      for (final entry in entries) {
        options.add(
          await _buildOption(
            entry.key,
            entry.value,
            selected: entry.key == _selected,
          ),
        );
        if (!current()) return false;
      }
      if (userLocation != null) {
        options.add(await _buildUserOption(userLocation));
        if (!current()) return false;
      }
      final created = await manager.createMulti(options);
      if (!current()) return false;
      final byId = {
        for (var i = 0; i < entries.length && i < created.length; i++)
          if (created[i] case final item?) item.id: entries[i].key,
      };
      if (byId.length != entries.length ||
          (userLocation != null &&
              (created.length <= entries.length ||
                  created[entries.length] == null))) {
        throw StateError('Anotaciones incompletas');
      }
      _tap = manager.tapEvents(
        onTap: (annotation) {
          if (!current()) return;
          if (byId[annotation.id] case final point?) {
            unawaited(_select(point));
          }
        },
      );
      if (_failed) setState(() => _failed = false);
      if (moveCamera) {
        if (_selected case final selected?
            when widget.groups.containsKey(selected)) {
          await _moveCameraTo(
            selected,
            zoom: selected == _start ? 14 : 15,
            generation: generation,
          );
        } else {
          await _fitAllPoints(generation: generation);
        }
      }
      return current();
    } catch (_) {
      if (current()) setState(() => _failed = true);
      return false;
    }
  }

  Future<void> _moveCameraTo(
    CommercialPoint point, {
    required double zoom,
    int? generation,
  }) async {
    final map = _map;
    if (map == null) return;
    final currentGeneration = generation ?? _generation;
    try {
      await map.setCamera(CameraOptions(center: _geometry(point), zoom: zoom));
    } catch (_) {
      if (mounted && currentGeneration == _generation) {
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _fitAllPoints({int? generation}) async {
    final map = _map;
    if (map == null) return;
    final currentGeneration = generation ?? _generation;
    bool current() =>
        mounted && currentGeneration == _generation && _selected == null;
    final points = widget.groups.keys.toList(growable: false);
    try {
      if (points.isEmpty) {
        await map.setCamera(
          CameraOptions(
            center: Point(
              coordinates: Position(
                MapCameraTarget.regional.longitude,
                MapCameraTarget.regional.latitude,
              ),
            ),
            zoom: MapCameraTarget.regional.zoom,
          ),
        );
        return;
      }
      if (points.length == 1) {
        await map.setCamera(
          CameraOptions(center: _geometry(points.single), zoom: 14),
        );
        return;
      }
      final camera = await map.cameraForCoordinatesPadding(
        points.map(_geometry).toList(growable: false),
        CameraOptions(),
        MbxEdgeInsets(top: 40, left: 40, bottom: 40, right: 40),
        14,
        null,
      );
      if (current()) await map.setCamera(camera);
    } catch (_) {
      if (mounted && currentGeneration == _generation) {
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _select(CommercialPoint point) async {
    final changed = _selected != point;
    setState(() => _selected = point);
    if (changed && _map != null) {
      await _syncAnnotations(moveCamera: false);
    }
    if (!mounted || _selected != point) return;
    await _moveCameraTo(point, zoom: 15);
  }

  Future<void> _showAllPoints() async {
    final hadSelection = _selected != null;
    setState(() => _selected = null);
    if (hadSelection && _map != null) {
      await _syncAnnotations(moveCamera: false);
    }
    if (!mounted || _selected != null) return;
    await _fitAllPoints();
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
    ++_generation;
    gpsRouteObserver.unsubscribe(this);
    _userExpiry?.cancel();
    _gps.removeListener(_onGpsChanged);
    _lifecycle.dispose();
    _gps.dispose();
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

  Widget _mapControlButton({
    required String tooltip,
    required Widget icon,
    required VoidCallback? onPressed,
  }) => Material(
    color: Colors.white,
    elevation: 2,
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      color: ViexPalette.blueDeep,
      onPressed: onPressed,
      icon: icon,
    ),
  );

  List<Widget> _gpsStatusWidgets(TextStyle? mutedStyle) {
    final location = _gps.location;
    final valid = _validUserLocation;
    return [
      if (_gps.status == GpsStatus.loading)
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: LinearProgressIndicator(
            semanticsLabel: 'Obteniendo tu ubicación en el mapa',
          ),
        ),
      if (_gps.message case final message?)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Semantics(liveRegion: true, child: Text(message)),
        ),
      if (_gps.failure == DeviceLocationFailure.deniedForever ||
          _gps.failure == DeviceLocationFailure.serviceDisabled)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _gps.openSettings,
            child: const Text('Abrir ajustes'),
          ),
        ),
      if (location != null && valid == null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Semantics(
            liveRegion: true,
            child: Text(
              'Tu ubicación temporal caducó o es poco precisa. Pulsa Mi ubicación para actualizarla.',
              style: mutedStyle,
            ),
          ),
        ),
      if (valid != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Semantics(
            liveRegion: true,
            child: Text(
              valid.accuracyStatus == DeviceLocationAccuracy.approximate
                  ? 'Tu ubicación aproximada en el mapa (precisión ±${commercialDistanceLabel(valid.horizontalAccuracy!)}).'
                  : 'Tu ubicación en el mapa (precisión ±${commercialDistanceLabel(valid.horizontalAccuracy!)}).',
              style: mutedStyle,
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final selection = widget.groups[_selected];
    final duplicateNames = duplicateCommercialNames(widget.catalog.places);
    final locatedPlaces = widget.groups.values.fold(
      0,
      (sum, items) => sum + items.length,
    );
    final mutedStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: ViexPalette.muted);

    final mapStack = Stack(
      key: const Key('commercial-map-surface'),
      fit: StackFit.expand,
      children: [
        widget.nativeMapBuilder?.call(_viewport, _created) ??
            MapWidget(viewport: _viewport, onMapCreated: _created),
        if (widget.catalog.available && widget.loading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              semanticsLabel: 'Consultando catálogo comercial',
            ),
          ),
        Positioned(
          top: 12,
          right: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.groups.isNotEmpty) ...[
                _mapControlButton(
                  tooltip: 'Ver todos los puntos',
                  icon: const Icon(Icons.fit_screen_outlined),
                  onPressed: () => unawaited(_showAllPoints()),
                ),
                const SizedBox(height: 8),
              ],
              _mapControlButton(
                tooltip: 'Mi ubicación',
                icon: _gps.isBusy
                    ? const ExcludeSemantics(
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : const Icon(Icons.my_location),
                onPressed: _gps.isBusy
                    ? null
                    : () => unawaited(_gps.obtainLocation()),
              ),
            ],
          ),
        ),
      ],
    );

    final statusHeader = <Widget>[
      if (widget.catalog.available && !widget.loading)
        CommercialCatalogFeedback(catalog: widget.catalog, showEmpty: false),
      if (_failed)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Semantics(
            liveRegion: true,
            child: const Text(
              'No se pudieron dibujar todos los puntos. La lista sigue disponible.',
            ),
          ),
        ),
      ..._gpsStatusWidgets(mutedStyle),
    ];

    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          Expanded(
            key: const ValueKey('commercial-map-slot'),
            flex: selection == null ? 3 : 1,
            child: mapStack,
          ),
          if (selection != null)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: constraints.maxHeight * 0.44,
              ),
              child: Material(
                color: Colors.white,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: ViexPalette.lightGrey),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 8, 2),
                        child: SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  selection.length == 1
                                      ? 'Establecimiento seleccionado'
                                      : 'Establecimientos en el mismo punto',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              TextButton(
                                onPressed: () => unawaited(_showAllPoints()),
                                child: const Text('Ver todos los puntos'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ...statusHeader,
                              for (final place in selection)
                                CommercialRow(
                                  place: place,
                                  fromMap: true,
                                  showLocationHint: duplicateNames.contains(
                                    commercialSearchKey(place.name),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Expanded(
              flex: 2,
              child: Material(
                color: Colors.white,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: ViexPalette.lightGrey),
                    ),
                  ),
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    children: [
                      ...statusHeader,
                      if (widget.groups.isEmpty)
                        Text(
                          widget.loading
                              ? 'Vista regional de referencia. Consultando ubicaciones comerciales…'
                              : widget.hasError
                              ? 'Vista regional de referencia.'
                              : 'Vista regional de referencia. No hay ubicaciones comerciales disponibles.',
                        )
                      else ...[
                        Text(
                          locatedPlaces == widget.groups.length
                              ? locatedPlaces == 1
                                    ? '1 establecimiento en el mapa'
                                    : '$locatedPlaces establecimientos en el mapa'
                              : '$locatedPlaces establecimientos en ${widget.groups.length} marcadores',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Pines azules: establecimientos VIEX. Otros puntos pertenecen al mapa base.',
                          style: mutedStyle,
                        ),
                        if (widget.focusRequested &&
                            widget.focused == null &&
                            !widget.loading)
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Text(
                              'El establecimiento solicitado no tiene un punto disponible.',
                            ),
                          ),
                        const SizedBox(height: 4),
                        for (final entry in widget.groups.entries)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: ExcludeSemantics(
                              child: Icon(commercialGroupIcon(entry.value)),
                            ),
                            title: Text(
                              entry.value
                                  .map((place) => place.name)
                                  .join(' · '),
                            ),
                            subtitle: _groupSubtitle(
                              entry.value,
                              duplicateNames,
                            ),
                            trailing: const ExcludeSemantics(
                              child: Icon(Icons.my_location_outlined),
                            ),
                            onTap: () => unawaited(_select(entry.key)),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget? _groupSubtitle(
    List<CommercialPlace> places,
    Set<String> duplicateNames,
  ) {
    if (places.length > 1) {
      return Text('${places.length} establecimientos en este punto');
    }
    final place = places.single;
    final parts = [
      ?place.category,
      if (duplicateNames.contains(commercialSearchKey(place.name)) &&
          place.publicLocationHint != null)
        place.publicLocationHint!,
    ];
    return parts.isEmpty ? null : Text(parts.join(' · '));
  }
}
