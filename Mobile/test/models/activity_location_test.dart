import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/activity_location.dart';

void main() {
  group('ActivityLocation.fromJson', () {
    test('convierte coordenadas int y double a double', () {
      final location = ActivityLocation.fromJson({
        'nombre_lugar': 'Punto técnico',
        'direccion': 'Dato local de prueba',
        'latitud': 25,
        'longitud': -103.5,
      });

      expect(location.latitud, 25.0);
      expect(location.latitud, isA<double>());
      expect(location.longitud, -103.5);
      expect(location.longitud, isA<double>());
      expect(location.hasValidCoordinates, isTrue);
    });

    test('marca como inválida una latitud fuera de rango', () {
      final location = ActivityLocation.fromJson({
        'nombre_lugar': 'Punto técnico',
        'direccion': 'Dato local de prueba',
        'latitud': 90.1,
        'longitud': -103,
      });

      expect(location.hasValidCoordinates, isFalse);
    });

    test('marca como inválida una longitud fuera de rango', () {
      final location = ActivityLocation.fromJson({
        'nombre_lugar': 'Punto técnico',
        'direccion': 'Dato local de prueba',
        'latitud': 25,
        'longitud': -180.1,
      });

      expect(location.hasValidCoordinates, isFalse);
    });

    test('acepta coordenadas ausentes mientras Mapbox resuelve el lugar', () {
      final location = ActivityLocation.fromJson({
        'nombre_lugar': 'Punto técnico',
        'direccion': 'Dato local de prueba',
      });

      expect(location.latitud, isNull);
      expect(location.longitud, isNull);
      expect(location.hasValidCoordinates, isFalse);
    });

    test('acepta coordenadas explícitamente nulas', () {
      final location = ActivityLocation.fromJson({
        'nombre_lugar': 'Punto técnico',
        'direccion': 'Dato local de prueba',
        'latitud': null,
        'longitud': null,
      });

      expect(location.hasValidCoordinates, isFalse);
    });

    test('rechaza un tipo inválido cuando una coordenada está presente', () {
      expect(
        () => ActivityLocation.fromJson({
          'nombre_lugar': 'Punto técnico',
          'direccion': 'Dato local de prueba',
          'latitud': '25.0',
        }),
        throwsFormatException,
      );
    });
  });
}
