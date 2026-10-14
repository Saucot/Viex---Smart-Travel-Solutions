import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import '../models/activity.dart';

const _localActivityData = <Map<String, dynamic>>[
  {
    'nombre': 'Punto técnico A',
    'categoria': 'prueba',
    'costo_estimado': 0,
    'descripcion': 'Coordenada local usada solo para verificar marcadores.',
    'ubicacion': {
      'nombre_lugar': 'Punto técnico A',
      'direccion': 'Dato local de prueba',
      'latitud': 25,
      'longitud': -103.0,
    },
  },
  {
    'nombre': 'Punto técnico B',
    'categoria': 'prueba',
    'costo_estimado': 0.0,
    'descripcion': 'Segunda coordenada local para verificar marcadores.',
    'ubicacion': {
      'nombre_lugar': 'Punto técnico B',
      'direccion': 'Dato local de prueba',
      'latitud': 25.1,
      'longitud': -103.1,
    },
  },
];

final _validTestActivities = _localActivityData
    .map(Activity.fromJson)
    .where((activity) => activity.ubicacion.hasValidCoordinates)
    .toList(growable: false);

class MapView extends StatefulWidget {
  const MapView({super.key});

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  Future<void> _onMapCreated(MapboxMap mapboxMap) async {
    final pointAnnotationManager = await mapboxMap.annotations
        .createPointAnnotationManager();
    await pointAnnotationManager.setTextAllowOverlap(true);

    final markerOptions = _validTestActivities
        .map((activity) {
          final location = activity.ubicacion;
          return PointAnnotationOptions(
            geometry: Point(
              coordinates: Position(location.longitud!, location.latitud!),
            ),
            textField: activity.nombre,
            textColor: Colors.deepPurple.toARGB32(),
            textHaloColor: Colors.white.toARGB32(),
            textHaloWidth: 1.5,
            textSize: 14,
          );
        })
        .toList(growable: false);

    await pointAnnotationManager.createMulti(markerOptions);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SizedBox.expand(
        child: MapWidget(
          viewport: CameraViewportState(
            center: Point(coordinates: Position(-103.05, 25.05)),
            zoom: 11,
          ),
          onMapCreated: _onMapCreated,
        ),
      ),
    );
  }
}
