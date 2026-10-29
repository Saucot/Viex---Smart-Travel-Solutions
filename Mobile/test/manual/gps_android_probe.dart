import 'package:flutter/material.dart';
import 'package:viex/views/gps_view.dart';
import 'package:viex/views/widgets/viex_ui.dart';

/// Entrada manual exclusiva de pruebas: GPS real del emulador, sin configurar
/// Mapbox/Auth ni contactar Backend. No es el punto de entrada de producción.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorObservers: [gpsRouteObserver],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: ViexPalette.blue),
      ),
      home: const GpsView(),
    ),
  );
}
