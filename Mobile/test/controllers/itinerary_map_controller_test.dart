import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/itinerary_map_controller.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/views/map_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/itinerary_fixture.dart';
import '../fixtures/map_itinerary_fixture.dart';

void main() {
  MapTestRig rig({Map<String, dynamic>? json, bool approve = false}) {
    final value = MapTestRig(json: json, approveFixtures: approve);
    addTearDown(value.dispose);
    return value;
  }

  test('sin sesión o selección no expone contenido ni marcadores técnicos', () {
    final r = rig();
    expect(r.map.itinerary, isNull);
    expect(r.map.activities, isEmpty);
    expect(r.map.markers, isEmpty);
  });

  test('siete actividades, cero coordenadas: originales accesibles, cero marcadores', () async {
    final r = rig();
    await r.prepare();
    expect(r.map.activities, hasLength(7));
    expect(
      r.map.activities.every((a) => a.state == MapActivityState.original),
      isTrue,
    );
    expect(r.map.markers, isEmpty);
  });

  test('rango válido no implica procedencia aceptada', () async {
    final r = rig(json: mapItineraryFixture(coordinates: true));
    await r.prepare();
    expect(r.map.activities.first.activity.hasValidCoordinates, isTrue);
    expect(r.map.markers, isEmpty);
    expect(r.map.activities.first.locationLabel, contains('sin verificar'));
    expect(() => markerOptionsFor(r.map.activities.first), throwsArgumentError);
  });

  test(
    'fixtures aprobados producen anotaciones en orden longitud/latitud',
    () async {
      final r = rig(
        json: mapItineraryFixture(coordinates: true),
        approve: true,
      );
      await r.prepare();
      expect(r.map.markers, hasLength(7));
      final option = markerOptionsFor(r.map.markers.first);
      expect(option.geometry.coordinates.lng, -103.0);
      expect(option.geometry.coordinates.lat, 25.0);
      expect(option.textField, contains('Original'));
    },
  );

  test(
    'ni una aprobación convierte coordenadas inválidas en marcadores',
    () async {
      final json = mapItineraryFixture(coordinates: true);
      final raw = rawMapActivities(json);
      (raw[0]['ubicacion'] as Map)['latitud'] = 91;
      (raw[1]['ubicacion'] as Map).remove('longitud');
      (raw[2]['ubicacion'] as Map)['longitud'] = double.nan;
      final r = rig(json: json, approve: true);
      await r.prepare();
      expect(r.map.markers, hasLength(4));
    },
  );

  for (final explicit in [false, true]) {
    test(
      'asocia por ${explicit ? 'ID explícito' : 'respaldo posicional equivalente'}',
      () async {
        final r = rig(
          json: mapItineraryFixture(explicitIds: explicit, coordinates: true),
          approve: true,
        );
        await r.prepare();
        await r.budget.requestSimulation();
        expect(r.map.hasInconsistency, isFalse);
        expect(
          r.map.activities.where((a) => a.state == MapActivityState.kept),
          hasLength(6),
        );
        expect(r.map.activities.last.state, MapActivityState.removed);
        expect(r.map.activities.last.stateLabel, contains('no guardada'));
        expect(
          markerOptionsFor(r.map.markers.first).textColor,
          isNot(markerOptionsFor(r.map.markers.last).textColor),
        );
      },
    );
  }

  for (final defect in [
    'unknown-kept',
    'unknown-removed',
    'duplicate',
    'overlap',
    'missing',
    'reordered',
    'cost',
    'protected',
    'protected-removed',
    'suggested',
  ]) {
    test('inconsistencia $defect no asigna estados falsos', () async {
      final r = rig();
      await r.prepare();
      r.respond = () async {
        final json = mapSimulation(r.source);
        final kept = json['actividades_conservadas'] as List;
        final removed = json['actividades_retiradas'] as List;
        switch (defect) {
          case 'unknown-kept':
            (kept.first as Map)['actividad_id'] = 'unknown';
          case 'unknown-removed':
            (removed.first as Map)['actividad_id'] = 'unknown';
          case 'duplicate':
            kept.add(Map<String, dynamic>.from(kept.first as Map));
          case 'overlap':
            removed.add({
              ...Map<String, dynamic>.from(kept.last as Map),
              'motivo': 'Contradicción',
            });
          case 'missing':
            kept.removeLast();
          case 'reordered':
            final firstName = kept[1]['nombre'];
            kept[1]['nombre'] = kept[2]['nombre'];
            kept[2]['nombre'] = firstName;
          case 'cost':
            kept[1]['costo_estimado'] = 999;
          case 'protected':
            kept[1]['protegida'] = true;
          case 'protected-removed':
            removed.add({
              ...Map<String, dynamic>.from(kept.removeAt(0) as Map),
              'motivo': 'Inválido',
            });
          case 'suggested':
            (json['actividades_sugeridas'] as List).add({...kept.first as Map});
        }
        return json;
      };
      await r.budget.requestSimulation();
      expect(r.budget.simulation, isNotNull);
      expect(r.map.hasInconsistency, isTrue);
      expect(
        r.map.activities.every((a) => a.state == MapActivityState.inconsistent),
        isTrue,
      );
    });
  }

  test(
    'nombres repetidos no son claves; IDs explícitos sí distinguen actividades',
    () async {
      final json = mapItineraryFixture(explicitIds: true);
      final raw = rawMapActivities(json);
      raw.last['nombre'] = raw[1]['nombre'];
      raw.last['costo_estimado'] = raw[1]['costo_estimado'];
      final r = rig(json: json);
      await r.prepare();
      await r.budget.requestSimulation();
      expect(r.map.hasInconsistency, isFalse);
      expect(r.map.activities[1].state, MapActivityState.kept);
      expect(r.map.activities.last.state, MapActivityState.removed);
    },
  );

  test(
    'posicionales indistinguibles no permiten atribuir una retirada fiable',
    () async {
      final json = mapItineraryFixture();
      final raw = rawMapActivities(json);
      raw.last['nombre'] = raw[1]['nombre'];
      raw.last['costo_estimado'] = raw[1]['costo_estimado'];
      final r = rig(json: json);
      await r.prepare();
      await r.budget.requestSimulation();
      expect(r.map.hasInconsistency, isTrue);
    },
  );

  test('otra instantánea del mismo ID invalida el resultado previo', () async {
    final r = rig();
    await r.prepare();
    await r.budget.requestSimulation();
    final context = r.map.renderContext;
    r.source = UserItinerary.fromJson(mapItineraryFixture());
    await r.itineraries.load();
    r.itineraries.selectItinerary(r.source.id);
    expect(r.budget.simulation, isNull);
    expect(r.map.activities.first.state, MapActivityState.original);
    expect(r.map.renderContext, isNot(context));
  });

  test(
    'descartar y editar presupuesto revierten a originales, sin persistencia',
    () async {
      final r = rig();
      await r.prepare();
      await r.budget.requestSimulation();
      final rendered = r.map.renderContext;
      r.budget.discardSimulation();
      expect(r.map.activities.last.state, MapActivityState.original);
      expect(r.map.renderContext, isNot(rendered));
      await r.budget.requestSimulation();
      r.budget.updateBudget('400');
      expect(r.map.activities.last.state, MapActivityState.original);
      expect(r.budget.totalEstimatedCents, 5500);
    },
  );

  for (final change in [
    'logout',
    'user',
    'itinerary',
    'discard',
    'budget',
    'revision',
  ]) {
    test(
      'respuesta atrasada tras $change no restaura el mapa anterior',
      () async {
        final r = rig(
          json: mapItineraryFixture(coordinates: true),
          approve: true,
        );
        await r.prepare();
        final pending = Completer<Map<String, dynamic>>();
        final response = mapSimulation(r.source);
        r.respond = () => pending.future;
        final request = r.budget.requestSimulation();
        await Future<void>.delayed(Duration.zero);
        switch (change) {
          case 'logout':
            await r.auth.signOut();
          case 'user':
            r.authService.emit(const AuthUser(id: otherAuthId));
          case 'itinerary':
            r.source = UserItinerary.fromJson(
              mapItineraryFixture(id: secondItineraryId),
            );
            await r.itineraries.load();
            r.itineraries.selectItinerary(secondItineraryId);
          case 'discard':
            r.budget.discardSimulation();
          case 'budget':
            r.budget.updateBudget('100');
          case 'revision':
            r.budget.selectItinerary(r.source.id, contentRevision: Object());
        }
        pending.complete(response);
        await request;
        expect(r.budget.simulation, isNull);
        expect(
          r.map.activities.any((a) => a.state == MapActivityState.removed),
          isFalse,
        );
        if (change == 'logout' || change == 'user') {
          expect(r.map.activities, isEmpty);
          expect(r.map.markers, isEmpty);
        }
      },
    );
  }
}
