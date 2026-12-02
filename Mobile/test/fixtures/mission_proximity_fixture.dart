import 'package:viex/models/device_location.dart';
import 'package:viex/models/mission_location_requirement.dart';
import 'package:viex/models/tourist_mission.dart';

final proximityTestNow = DateTime.utc(2026, 10, 29, 12);

/// Puntos y políticas sintéticos; no representan el Museo Arocena ni otro sitio.
TouristMission syntheticMission({
  String id = 'synthetic-mission',
  bool isDemo = true,
  bool includeLocation = true,
  double latitude = 0,
  double longitude = 0,
  double radius = 20,
  double maxAccuracy = 10,
  Duration maxAge = const Duration(seconds: 30),
  bool requirePrecise = true,
}) => TouristMission(
  id: id,
  title: 'Misión sintética de prueba',
  description: 'Sin correspondencia con una visita real.',
  isDemo: isDemo,
  riddle: MissionRiddle(
    question: 'Respuesta de prueba',
    expectedAnswer: 'mapa',
  ),
  locationRequirement: includeLocation
      ? MissionLocationRequirement(
          latitude: latitude,
          longitude: longitude,
          radiusMeters: radius,
          maxHorizontalAccuracyMeters: maxAccuracy,
          maxAge: maxAge,
          requirePreciseLocation: requirePrecise,
          isSynthetic: isDemo,
        )
      : null,
);

DeviceLocation syntheticReading({
  double latitude = 0,
  double longitude = 0,
  double? accuracy = 5,
  DateTime? timestamp,
  DeviceLocationAccuracy access = DeviceLocationAccuracy.precise,
}) => DeviceLocation(
  latitude: latitude,
  longitude: longitude,
  horizontalAccuracy: accuracy,
  timestamp: timestamp ?? proximityTestNow,
  accuracyStatus: access,
);
