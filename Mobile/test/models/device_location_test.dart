import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/device_location.dart';

void main() {
  DeviceLocation build({
    double latitude = 25,
    double longitude = -103,
    double? accuracy = 8,
  }) => DeviceLocation(
    latitude: latitude,
    longitude: longitude,
    horizontalAccuracy: accuracy,
    timestamp: DateTime.utc(2026, 10, 28),
    accuracyStatus: DeviceLocationAccuracy.precise,
  );

  test('conserva lectura y fecha de medición, sin inventar precisión', () {
    final value = build(accuracy: null);
    expect(value.latitude, 25);
    expect(value.horizontalAccuracy, isNull);
    expect(value.timestamp, DateTime.utc(2026, 10, 28));
  });
  for (final invalid in [double.nan, double.infinity, -91.0, 91.0]) {
    test('rechaza latitud inválida $invalid', () {
      expect(() => build(latitude: invalid), throwsFormatException);
    });
  }
  for (final invalid in [double.nan, double.infinity, -181.0, 181.0]) {
    test('rechaza longitud inválida $invalid', () {
      expect(() => build(longitude: invalid), throwsFormatException);
    });
  }
  for (final invalid in [double.nan, double.infinity, -1.0]) {
    test('rechaza precisión inválida $invalid', () {
      expect(() => build(accuracy: invalid), throwsFormatException);
    });
  }
  test('acepta extremos y cero medido', () {
    expect(
      build(latitude: -90, longitude: 180, accuracy: 0).horizontalAccuracy,
      0,
    );
  });
}
