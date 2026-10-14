import 'package:flutter_test/flutter_test.dart';
import 'package:viex/models/activity.dart';

void main() {
  test('parsea el ejemplo provisional de actividad', () {
    final activity = Activity.fromJson({
      'nombre': 'Museo Arocena',
      'categoria': 'cultura',
      'costo_estimado': 30,
      'descripcion': 'Recorrido por...',
      'ubicacion': {
        'nombre_lugar': 'Museo Arocena',
        'direccion': 'Torreón, Coahuila',
        'latitud': 25.0,
        'longitud': -103.0,
      },
    });

    expect(activity.nombre, 'Museo Arocena');
    expect(activity.categoria, 'cultura');
    expect(activity.costoEstimado, 30.0);
    expect(activity.descripcion, 'Recorrido por...');
    expect(activity.ubicacion.nombreLugar, 'Museo Arocena');
    expect(activity.ubicacion.direccion, 'Torreón, Coahuila');
    expect(activity.ubicacion.latitud, 25.0);
    expect(activity.ubicacion.longitud, -103.0);
    expect(activity.ubicacion.hasValidCoordinates, isTrue);
  });

  test('rechaza una ubicación que no sea un objeto JSON', () {
    expect(
      () => Activity.fromJson({
        'nombre': 'Punto técnico',
        'categoria': 'prueba',
        'costo_estimado': 0,
        'descripcion': 'Dato local de prueba',
        'ubicacion': null,
      }),
      throwsFormatException,
    );
  });

  test('parsea una actividad del backend antes de geocodificar', () {
    final activity = Activity.fromJson({
      'nombre': 'Museo Arocena',
      'categoria': 'cultura',
      'costo_estimado': 30,
      'descripcion': 'Recorrido por...',
      'ubicacion': {
        'nombre_lugar': 'Museo Arocena',
        'direccion': 'Torreón, Coahuila',
      },
    });

    expect(activity.ubicacion.latitud, isNull);
    expect(activity.ubicacion.longitud, isNull);
    expect(activity.ubicacion.hasValidCoordinates, isFalse);
  });
}
