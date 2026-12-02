import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/services/device_location_service.dart';

Position positionFixture({
  double latitude = 25,
  double longitude = -103,
  double accuracy = 8,
  bool hasAccuracy = true,
  bool isMocked = false,
  DateTime? timestamp,
}) => Position(
  latitude: latitude,
  longitude: longitude,
  accuracy: accuracy,
  hasAccuracy: hasAccuracy,
  isMocked: isMocked,
  timestamp: timestamp ?? DateTime.utc(2026, 10, 28, 12),
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

DeviceLocation locationFixture({
  DeviceLocationAccuracy accuracy = DeviceLocationAccuracy.precise,
  double? horizontalAccuracy = 8,
  bool isMocked = false,
}) => DeviceLocation(
  latitude: 25,
  longitude: -103,
  horizontalAccuracy: horizontalAccuracy,
  timestamp: DateTime.utc(2026, 10, 28, 12),
  accuracyStatus: accuracy,
  isMocked: isMocked,
);

class FakeLocationProvider extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  LocationAccuracyStatus accuracy = LocationAccuracyStatus.precise;
  Completer<LocationPermission>? pendingPermission;
  Object? streamError;
  Position? position = positionFixture();
  int serviceChecks = 0,
      permissionRequests = 0,
      streamCalls = 0,
      cancellations = 0;
  int appSettingsCalls = 0, locationSettingsCalls = 0;
  LocationSettings? lastSettings;
  late StreamController<Position> stream;

  @override
  Future<bool> isLocationServiceEnabled() async {
    serviceChecks++;
    return enabled;
  }

  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return pendingPermission == null
        ? requestedPermission
        : pendingPermission!.future;
  }

  @override
  Future<LocationAccuracyStatus> getLocationAccuracy() async => accuracy;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    lastSettings = locationSettings;
    streamCalls++;
    stream = StreamController<Position>(
      onListen: () {
        scheduleMicrotask(() {
          if (streamError != null) {
            stream.addError(streamError!);
          } else if (position != null) {
            stream.add(position!);
          }
        });
      },
      onCancel: () {
        cancellations++;
      },
    );
    return stream.stream;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsCalls++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsCalls++;
    return true;
  }
}

class FakeDeviceLocationService implements DeviceLocationService {
  DeviceLocation result = locationFixture();
  Object? error;
  Completer<DeviceLocation>? pending;
  int reads = 0, cancellations = 0, appSettings = 0, locationSettings = 0;
  Duration? requestedTimeout;
  @override
  Future<DeviceLocation> readCurrent({required Duration timeout}) async {
    reads++;
    requestedTimeout = timeout;
    if (pending != null) return pending!.future;
    if (error != null) throw error!;
    return result;
  }

  @override
  void cancel() {
    cancellations++;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettings++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettings++;
    return true;
  }
}
