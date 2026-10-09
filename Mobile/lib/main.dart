import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'views/map_view.dart';

const _mapboxAccessToken = String.fromEnvironment('ACCESS_TOKEN');

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  if (_mapboxAccessToken.trim().isEmpty) {
    throw StateError(
      'Falta el token público de Mapbox. Inicia la aplicación con '
      '--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO>.',
    );
  }

  MapboxOptions.setAccessToken(_mapboxAccessToken);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VIEX',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: Colors.deepPurple),
      ),
      home: const MapView(),
    );
  }
}
