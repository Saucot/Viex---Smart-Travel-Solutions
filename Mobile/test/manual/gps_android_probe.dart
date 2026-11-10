import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/views/gps_view.dart';
import 'package:viex/views/widgets/viex_ui.dart';

/// Entrada manual de pruebas en Android, sin configurar
/// Mapbox/Auth ni contactar Backend. No es el punto de entrada de producción.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const high = bool.fromEnvironment('GPS_APPROX_HIGH');
  const forceManager = bool.fromEnvironment('GPS_APPROX_FORCE_MANAGER');
  final service = GeolocatorDeviceLocationService(
    approximateAccuracy: high ? LocationAccuracy.high : LocationAccuracy.medium,
    forceLocationManagerForApproximate: forceManager,
    onDiagnostics: (report) {
      final diagnostics = {
        'approximateRequestedAccuracy': high ? 'high' : 'medium',
        'approximateForceLocationManager': forceManager,
        'access': report.accessAccuracy?.name,
        'firstSampleMs': report.timeToFirstSample?.inMilliseconds,
        'received': report.receivedSamples,
        'discarded': report.discardedSampleAges.length,
        'discardedAgesMs': [
          for (final age in report.discardedSampleAges) age.inMilliseconds,
        ],
        'outcome': report.failure?.name ?? 'success',
      };
      debugPrintSynchronously('VIEX_GPS_DIAG ${jsonEncode(diagnostics)}');
    },
  );
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorObservers: [gpsRouteObserver],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: ViexPalette.blue),
      ),
      home: GpsView(service: service),
    ),
  );
}
