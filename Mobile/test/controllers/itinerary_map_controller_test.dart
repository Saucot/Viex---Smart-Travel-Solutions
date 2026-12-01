import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/itinerary_map_controller.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/commercial_catalog_service.dart';
import 'package:viex/services/commercial_experience_service.dart';
import 'package:viex/views/map_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/budget_simulation_fixture.dart';
import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/commercial_experience_fixture.dart';
import '../fixtures/itinerary_fixture.dart';
import '../fixtures/map_itinerary_fixture.dart';

void main() {
  MapTestRig rig({
    Map<String, dynamic>? json,
    bool approve = false,
    CommercialCatalogService? catalogService,
    CommercialExperienceService? experienceService,
  }) {
    final value = MapTestRig(
      json: json,
      approveFixtures: approve,
      catalogService: catalogService,
      experienceService: experienceService,
    );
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
    'suggested-unknown-removed',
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
          case 'suggested-unknown-removed':
            removed.add({
              'actividad_id': 'retirada-fantasma',
              'nombre': 'No existe en el original',
              'costo_estimado': 30,
              'protegida': false,
              'motivo': 'Inconsistente',
            });
            (json['actividades_sugeridas'] as List).add(
              suggestedActivityFixture(replacesActivityId: 'retirada-fantasma'),
            );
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

  for (final registered in [true, false]) {
    test(
      'C68 aprueba coordenadas comerciales (${registered ? 'domicilio registrado' : 'legacy'}) en orden lng/lat',
      () async {
        final place = c68CommercialPlace(registered: registered);
        final r = rig(
          json: c68ItineraryRowFixture(),
          catalogService: FakeCommercialCatalog([place]),
          experienceService: FakeCommercialExperienceService([
            c68CommercialExperience(),
          ]),
        );
        await r.prepare();
        await Future<void>.delayed(Duration.zero);

        expect(r.map.originalActivities, hasLength(1));
        expect(r.map.originalActivities.single.hasMarker, isTrue);
        expect(r.map.activities, hasLength(1));
        expect(r.map.markers, hasLength(1));
        final marker = r.map.markers.single;
        expect(marker.commercialPlace?.id, c68CommerceId);
        expect(marker.locationLabel, 'Ubicación comercial verificada');
        final option = markerOptionsFor(marker);
        expect(option.geometry.coordinates.lng, c68Longitude);
        expect(option.geometry.coordinates.lat, c68Latitude);
      },
    );
  }

  test('múltiples establecimientos comerciales producen todos sus marcadores', () async {
    const secondCommerce = 'd3e00000-0000-4000-8000-000000000007';
    const secondExperience = '18a84863-cdbd-47af-9846-a70442f28403';
    final json = c68ItineraryRowFixture();
    rawMapActivities(json).add({
      'actividad_id': 'dia-1-actividad-2',
      'nombre': 'Recorrido botánico',
      'categoria': 'Naturaleza',
      'costo_estimado': 85,
      'comercio_id': secondCommerce,
      'experiencia_id': secondExperience,
      'ubicacion': {
        'nombre_lugar': 'Jardín Nazas',
        'direccion': 'Av. Hidalgo 200',
        'municipio': 'Torreón',
        'latitud': 25.5451,
        'longitud': -103.4212,
      },
    });
    final r = rig(
      json: json,
      catalogService: FakeCommercialCatalog([
        c68CommercialPlace(),
        c68CommercialPlace(
          id: secondCommerce,
          name: 'Jardín Nazas',
          category: 'Naturaleza',
          latitude: 25.5451,
          longitude: -103.4212,
        ),
      ]),
    );
    await r.prepare();
    await Future<void>.delayed(Duration.zero);

    expect(r.map.markers, hasLength(2));
    final firstOption = markerOptionsFor(r.map.markers[0]);
    final secondOption = markerOptionsFor(r.map.markers[1]);
    expect(firstOption.geometry.coordinates.lng, c68Longitude);
    expect(firstOption.geometry.coordinates.lat, c68Latitude);
    expect(secondOption.geometry.coordinates.lng, -103.4212);
    expect(secondOption.geometry.coordinates.lat, 25.5451);
  });

  test(
    'varias experiencias en el mismo establecimiento se aprueban y agrupan en 1 punto',
    () async {
      const secondExperience = '18a84863-cdbd-47af-9846-a70442f28499';
      final json = c68ItineraryRowFixture();
      rawMapActivities(json).add({
        'actividad_id': 'dia-1-actividad-2',
        'nombre': 'Taller de cerámica',
        'categoria': 'Cultura',
        'costo_estimado': 120,
        'comercio_id': c68CommerceId,
        'experiencia_id': secondExperience,
        'ubicacion': {
          'nombre_lugar': 'Taller Luz del Desierto',
          'direccion':
              'Referencia: Boulevard Forjadores, S/N, Brittingham, 35030, Gómez Palacio, Durango, México',
          'municipio': 'Gómez Palacio',
          'latitud': c68Latitude,
          'longitud': c68Longitude,
        },
      });
      final r = rig(
        json: json,
        catalogService: FakeCommercialCatalog([c68CommercialPlace()]),
      );
      await r.prepare();
      await Future<void>.delayed(Duration.zero);

      expect(r.map.markers, hasLength(2));
      final groups = groupItineraryMarkers(r.map.markers);
      expect(groups, hasLength(1));
      expect(groups.values.single, hasLength(2));
      final groupedOption = groupedMarkerOptionsFor(groups.values.single);
      expect(groupedOption.geometry.coordinates.lng, c68Longitude);
      expect(groupedOption.geometry.coordinates.lat, c68Latitude);
      expect(
        groupedOption.textField,
        'Taller Luz del Desierto · 2 actividades',
      );
    },
  );

  for (final invalidCase in <String, void Function(Map<String, dynamic>)>{
    'latitud null': (a) => (a['ubicacion'] as Map)['latitud'] = null,
    'longitud null': (a) => (a['ubicacion'] as Map).remove('longitud'),
    'latitud NaN': (a) => (a['ubicacion'] as Map)['latitud'] = double.nan,
    'longitud Infinity': (a) =>
        (a['ubicacion'] as Map)['longitud'] = double.infinity,
    'latitud > 90': (a) => (a['ubicacion'] as Map)['latitud'] = 90.5,
    'longitud < -180': (a) => (a['ubicacion'] as Map)['longitud'] = -180.5,
    'origen cero (0, 0)': (a) {
      (a['ubicacion'] as Map)['latitud'] = 0;
      (a['ubicacion'] as Map)['longitud'] = 0;
    },
    'desviada > 100 m del catálogo': (a) {
      (a['ubicacion'] as Map)['latitud'] = c68Latitude + 0.02;
    },
  }.entries) {
    test(
      'rechaza coordenada inválida (${invalidCase.key}) aun con IDs comerciales válidos',
      () async {
        final json = c68ItineraryRowFixture();
        invalidCase.value(rawMapActivities(json).single);
        final place = invalidCase.key == 'origen cero (0, 0)'
            ? c68CommercialPlace(latitude: 0, longitude: 0)
            : c68CommercialPlace();
        final r = rig(
          json: json,
          catalogService: FakeCommercialCatalog([place]),
        );
        await r.prepare();
        await Future<void>.delayed(Duration.zero);

        expect(r.map.markers, isEmpty);
        expect(r.map.originalActivities.single.hasMarker, isFalse);
      },
    );
  }

  for (final idCase in [
    'uuid-malformado',
    'solo-experiencia',
    'solo-comercio',
    'comercio-fuera-de-catalogo',
    'experiencia-de-otro-comercio',
    'catalogo-ambiguo',
    'catalogo-sin-ubicacion',
    'catalogo-con-error',
  ]) {
    test(
      'rechaza aprobación ante identificador o catálogo inválido ($idCase)',
      () async {
        final json = c68ItineraryRowFixture();
        final activity = rawMapActivities(json).single;
        final catalog = FakeCommercialCatalog([c68CommercialPlace()]);
        final experiences = FakeCommercialExperienceService([
          c68CommercialExperience(),
        ]);

        switch (idCase) {
          case 'uuid-malformado':
            activity['comercio_id'] = 'no-uuid';
          case 'solo-experiencia':
            activity.remove('comercio_id');
          case 'solo-comercio':
            activity.remove('experiencia_id');
          case 'comercio-fuera-de-catalogo':
            catalog.places = [c68CommercialPlace(id: commercialId(99))];
          case 'experiencia-de-otro-comercio':
            catalog.places = [
              c68CommercialPlace(),
              c68CommercialPlace(id: commercialId(99)),
            ];
            experiences.experiences = [
              c68CommercialExperience(comercioId: commercialId(99)),
            ];
          case 'catalogo-ambiguo':
            catalog.places = [c68CommercialPlace(ambiguous: true)];
          case 'catalogo-sin-ubicacion':
            catalog.places = [
              c68CommercialPlace(
                registered: false,
                latitude: null,
                longitude: null,
              ),
            ];
          case 'catalogo-con-error':
            catalog.handler = () async => throw Exception('Error de red');
        }

        final r = rig(
          json: json,
          catalogService: catalog,
          experienceService: experiences,
        );
        await r.prepare();
        await Future<void>.delayed(Duration.zero);

        expect(r.map.markers, isEmpty);
        expect(r.map.originalActivities.single.hasMarker, isFalse);
      },
    );
  }

  test(
    'itinerario histórico sin IDs comerciales conserva 0 marcadores y cámara MAP-01 aunque el catálogo esté cargado',
    () async {
      final historical = mapItineraryFixture(count: 2, coordinates: true)
        ..['destino'] = 'Torreón, Coahuila';
      final r = rig(
        json: historical,
        catalogService: FakeCommercialCatalog([c68CommercialPlace()]),
      );
      await r.prepare();
      await Future<void>.delayed(Duration.zero);

      expect(r.map.markers, isEmpty);
      expect(r.map.cameraTarget, same(MapCameraTarget.torreon));
    },
  );

  test('cierre y cambio de sesión limpian marcadores comerciales de C68', () async {
    final catalog = FakeCommercialCatalog([c68CommercialPlace()]);
    final r = rig(
      json: c68ItineraryRowFixture(),
      catalogService: catalog,
    );
    await r.prepare();
    await Future<void>.delayed(Duration.zero);
    expect(r.map.markers, hasLength(1));

    await r.auth.signOut();
    expect(r.map.markers, isEmpty);
    expect(r.map.activities, isEmpty);

    r.authService.emit(const AuthUser(id: otherAuthId));
    await Future<void>.delayed(Duration.zero);
    expect(r.map.markers, isEmpty);
  });

  group('Fase 08.2 — alternativas comerciales en mapa de itinerario', () {
    test(
      'alternativa comercial gratuita con domicilio verificado se agrega al mapa sin alterar originalActivities',
      () async {
        final json = mapItineraryFixture(count: 2, explicitIds: true);
        final r = rig(
          json: json,
          catalogService: FakeCommercialCatalog([c68CommercialPlace()]),
          experienceService: FakeCommercialExperienceService([
            c68CommercialExperience(),
          ]),
        );
        r.respond = () async => mapSimulationWithSubstitutions(r.source);
        await r.prepare();
        await Future<void>.delayed(Duration.zero);
        expect(r.map.markers, isEmpty);

        await r.budget.requestSimulation();
        expect(r.map.hasInconsistency, isFalse);
        expect(r.map.originalActivities, hasLength(2));
        expect(r.map.activities, hasLength(3));
        expect(r.map.activities[0].state, MapActivityState.kept);
        expect(r.map.activities[1].state, MapActivityState.removed);
        expect(r.map.activities[1].replacedByName, 'Galería creativa');
        expect(r.map.activities[1].stateLabel, contains('sustituida'));

        final suggested = r.map.activities[2];
        expect(suggested.state, MapActivityState.suggested);
        expect(suggested.replacesActivityName, 'Actividad sintética 2');
        expect(suggested.hasMarker, isTrue);
        expect(suggested.commercialPlace?.id, c68CommerceId);
        expect(suggested.locationLabel, 'Ubicación comercial verificada');
        expect(r.map.markers, hasLength(1));
        expect(r.map.markers.single.activity.name, 'Galería creativa');

        r.budget.discardSimulation();
        expect(r.map.activities, hasLength(2));
        expect(r.map.markers, isEmpty);

        await r.budget.requestSimulation();
        expect(r.map.markers, hasLength(1));
        await r.auth.signOut();
        expect(r.map.activities, isEmpty);
        expect(r.map.markers, isEmpty);
      },
    );

    for (final caseName in [
      'desviada',
      'origen-cero',
      'fuera-de-catalogo',
      'catalogo-ambiguo',
      'experiencia-de-otro-comercio',
    ]) {
      test(
        'alternativa sugerida con coordenada o catálogo inválido ($caseName) no genera marcador',
        () async {
          final catalog = FakeCommercialCatalog([c68CommercialPlace()]);
          final experiences = FakeCommercialExperienceService([
            c68CommercialExperience(),
          ]);
          double? lat = c68Latitude;
          double? lon = c68Longitude;
          switch (caseName) {
            case 'desviada':
              lat = c68Latitude + 0.02;
            case 'origen-cero':
              lat = 0;
              lon = 0;
              catalog.places = [c68CommercialPlace(latitude: 0, longitude: 0)];
            case 'fuera-de-catalogo':
              catalog.places = [c68CommercialPlace(id: commercialId(99))];
            case 'catalogo-ambiguo':
              catalog.places = [c68CommercialPlace(ambiguous: true)];
            case 'experiencia-de-otro-comercio':
              catalog.places = [
                c68CommercialPlace(),
                c68CommercialPlace(id: commercialId(99)),
              ];
              experiences.experiences = [
                c68CommercialExperience(comercioId: commercialId(99)),
              ];
          }
          final r = rig(
            json: mapItineraryFixture(count: 2, explicitIds: true),
            catalogService: catalog,
            experienceService: experiences,
          );
          r.respond = () async => mapSimulationWithSubstitutions(
            r.source,
            latitude: lat,
            longitude: lon,
          );
          await r.prepare();
          await Future<void>.delayed(Duration.zero);
          await r.budget.requestSimulation();

          expect(r.map.hasInconsistency, isFalse);
          expect(r.map.activities.last.state, MapActivityState.suggested);
          expect(r.map.activities.last.hasMarker, isFalse);
          expect(r.map.markers, isEmpty);
        },
      );
    }

    test(
      'itinerario histórico con coordenadas no aprobadas conserva 0 marcadores originales y aprueba solo la sugerencia comercial',
      () async {
        final historical = mapItineraryFixture(
          count: 2,
          coordinates: true,
          explicitIds: true,
        )..['destino'] = 'Torreón, Coahuila';
        final r = rig(
          json: historical,
          catalogService: FakeCommercialCatalog([c68CommercialPlace()]),
        );
        r.respond = () async => mapSimulationWithSubstitutions(r.source);
        await r.prepare();
        await Future<void>.delayed(Duration.zero);
        expect(r.map.markers, isEmpty);

        await r.budget.requestSimulation();
        expect(r.map.activities, hasLength(3));
        expect(r.map.activities[0].hasMarker, isFalse);
        expect(r.map.activities[1].hasMarker, isFalse);
        expect(r.map.activities[2].hasMarker, isTrue);
        expect(r.map.markers, hasLength(1));
        expect(r.map.markers.single.state, MapActivityState.suggested);
      },
    );

    test(
      'regresión C68: sustituye "dia-1-actividad-1" por experiencia comercial con ID textual',
      () async {
        const secondCommerce = 'd3e00000-0000-4000-8000-000000000007';
        const secondExperience = '18a84863-cdbd-47af-9846-a70442f28403';
        final json = c68ItineraryRowFixture();
        rawMapActivities(json).single['costo_estimado'] = 120;

        final r = rig(
          json: json,
          catalogService: FakeCommercialCatalog([
            c68CommercialPlace(),
            c68CommercialPlace(
              id: secondCommerce,
              name: 'Jardín Nazas',
              category: 'Naturaleza',
              latitude: 25.5451,
              longitude: -103.4212,
            ),
          ]),
          experienceService: FakeCommercialExperienceService([
            c68CommercialExperience(),
            c68CommercialExperience(
              id: secondExperience,
              comercioId: secondCommerce,
              title: 'Paseo botánico económico',
            ),
          ]),
        );
        r.respond = () async => {
          'itinerario_id': r.source.id,
          'simulacion': true,
          'presupuesto_maximo': 50,
          'costo_original': 120,
          'costo_ajustado': 20,
          'ahorro': 100,
          'dentro_del_presupuesto': true,
          'transporte_incluido': false,
          'actividades_conservadas': <Object?>[],
          'actividades_retiradas': [
            <String, dynamic>{
              'actividad_id': 'dia-1-actividad-1',
              'nombre': 'Galería creativa',
              'costo_estimado': 120,
              'protegida': false,
              'motivo': 'Sustituida por alternativa económica',
            },
          ],
          'actividades_sugeridas': [
            suggestedActivityFixture(
              activityId: 'sustitucion-dia-1-actividad-1',
              replacesActivityId: 'dia-1-actividad-1',
              experienceId: secondExperience,
              commerceId: secondCommerce,
              name: 'Paseo botánico económico',
              category: 'Naturaleza',
              estimatedCost: 20,
              latitude: 25.5451,
              longitude: -103.4212,
              municipality: 'Torreón',
              address: 'Av. Hidalgo 200',
              placeName: 'Jardín Nazas',
            ),
          ],
          'advertencias': <String>[],
          'mensaje': 'Simulación sintética no guardada',
        };

        await r.prepare();
        await Future<void>.delayed(Duration.zero);
        await r.budget.requestSimulation();

        expect(r.map.hasInconsistency, isFalse);
        expect(r.map.activities, hasLength(2));
        expect(r.map.activities[0].activity.id, 'dia-1-actividad-1');
        expect(r.map.activities[0].state, MapActivityState.removed);
        expect(
          r.map.activities[0].replacedByName,
          'Paseo botánico económico',
        );
        expect(r.map.activities[1].activity.id, 'sustitucion-dia-1-actividad-1');
        expect(r.map.activities[1].state, MapActivityState.suggested);
        expect(r.map.activities[1].replacesActivityName, 'Galería creativa');
        expect(r.map.activities[1].hasMarker, isTrue);
        expect(r.map.activities[1].commercialPlace?.id, secondCommerce);
        expect(r.map.markers, hasLength(2));
      },
    );
  });
}
