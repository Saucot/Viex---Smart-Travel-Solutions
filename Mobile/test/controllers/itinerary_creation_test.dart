import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/itinerary_draft.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/services/itinerary_service.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/device_location_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30, 12, 0, 15);
  final draft = ItineraryDraft(
    name: 'Escapada de prueba',
    start: DateTime(2026, 11, 30),
    end: DateTime(2026, 11, 30),
    budgetCents: 17550,
    interests: ['Cultura'],
    radiusKm: 5,
  );

  UserItinerary trip(String state, {String id = ownItineraryId}) =>
      UserItinerary.fromJson(
        itineraryFixture(
            id: id,
            name: draft.name,
            generated: state == 'generado',
          )
          ..['estado'] = state
          ..['destino'] = draft.destination
          ..['presupuesto'] = draft.budget
          ..['fecha_inicio'] = '2026-11-30'
          ..['fecha_fin'] = '2026-11-30',
      );

  late FakeAuthService authService;
  late AuthController auth;
  late BudgetController budget;
  late FakeItineraryService service;
  late FakeDeviceLocationService locationService;
  late ItineraryController controller;
  late UserItinerary? row;
  late List<String> generatedIds;
  late int inserts;

  setUp(() async {
    authService = FakeAuthService();
    auth = AuthController(authService);
    await auth.signIn(email: 'test@example.invalid', password: 'test-only');
    budget = BudgetController();
    row = trip('planeado');
    generatedIds = [];
    inserts = 0;
    locationService = FakeDeviceLocationService()
      ..result = DeviceLocation(
        latitude: 25.54,
        longitude: -103.42,
        horizontalAccuracy: 18,
        timestamp: now.subtract(const Duration(seconds: 5)),
        accuracyStatus: DeviceLocationAccuracy.precise,
      );
    service = FakeItineraryService()
      ..insertDraft = (profile, value) async {
        inserts++;
        expect(profile.id, testProfileId);
        expect(value.destination, ItineraryDraft.fixedDestination);
        return ownItineraryId;
      }
      ..findDraft = (_, id) async {
        expect(id, ownItineraryId);
        return row;
      }
      ..invokeGeneration = (_, id, _) async {
        generatedIds.add(id);
        row = trip('generado');
      };
    controller = ItineraryController(
      authController: auth,
      budgetController: budget,
      itineraryService: service,
      locationService: locationService,
      clock: () => now,
    );
  });

  tearDown(() async {
    controller.dispose();
    budget.dispose();
    auth.dispose();
    await authService.close();
  });

  test(
    'éxito confirmado obtiene GPS fresco, limpia lectura y envía origen y radio_km con el mismo UUID',
    () async {
      final stages = <ItineraryCreationStatus>[];
      controller.addListener(() => stages.add(controller.creation));
      await controller.submitDraft(draft);
      expect(inserts, 1);
      expect(locationService.reads, 1);
      expect(generatedIds, [ownItineraryId]);
      expect(service.origins.single.latitude, 25.54);
      expect(service.origins.single.longitude, -103.42);
      expect(service.origins.single.radiusKm, 5);
      // No se conservan coordenadas personales en GpsController después de usarlas.
      expect(controller.gpsController?.location, isNull);
      expect(
        stages,
        containsAllInOrder([
          ItineraryCreationStatus.locating,
          ItineraryCreationStatus.saving,
          ItineraryCreationStatus.draftSaved,
          ItineraryCreationStatus.requesting,
          ItineraryCreationStatus.checking,
          ItineraryCreationStatus.ready,
        ]),
      );
      expect(controller.itineraries.single.id, ownItineraryId);
      expect(controller.selected?.id, ownItineraryId);
      expect(budget.selectedItineraryId, ownItineraryId);
    },
  );

  test('dos envíos locales durante INSERT no duplican el borrador', () async {
    final pending = Completer<String>();
    service.insertDraft = (_, _) {
      inserts++;
      return pending.future;
    };
    final original = controller.submitDraft(draft);
    await controller.submitDraft(draft);
    expect(controller.creation, ItineraryCreationStatus.saving);
    expect(inserts, 1);
    pending.complete(ownItineraryId);
    await original;
    expect(generatedIds, [ownItineraryId]);
  });

  test(
    'una respuesta exitosa sin persistencia mantiene el UUID y bloquea repetir',
    () async {
      service.invokeGeneration = (_, id, _) async => generatedIds.add(id);
      await controller.submitDraft(draft);
      expect(controller.creation, ItineraryCreationStatus.unknown);
      expect(controller.selected, isNull);
      await controller.retryGeneration();
      await controller.consultCreation();
      expect(generatedIds, [ownItineraryId]);
      expect(inserts, 1);
    },
  );

  test(
    'un fallo controlado vuelve a consultar y el reintento conserva el UUID con GPS actualizado',
    () async {
      service.invokeGeneration = (_, id, _) async {
        generatedIds.add(id);
        if (generatedIds.length == 1) {
          throw const ItineraryServiceException(ItineraryFailure.provider);
        }
        row = trip('generado');
      };
      await controller.submitDraft(draft);
      expect(controller.creation, ItineraryCreationStatus.retryable);
      await Future.wait([
        controller.retryGeneration(),
        controller.retryGeneration(),
      ]);
      expect(controller.creation, ItineraryCreationStatus.ready);
      expect(generatedIds, [ownItineraryId, ownItineraryId]);
      expect(locationService.reads, 2);
      expect(inserts, 1);
    },
  );

  test(
    'si la fila cambió a generado, repetir abre el resultado sin invocar GPS ni Gemini',
    () async {
      service.invokeGeneration = (_, id, _) async {
        generatedIds.add(id);
        throw const ItineraryServiceException(ItineraryFailure.provider);
      };
      await controller.submitDraft(draft);
      expect(locationService.reads, 1);
      row = trip('generado');
      await controller.retryGeneration();
      expect(controller.creation, ItineraryCreationStatus.ready);
      expect(generatedIds, [ownItineraryId]);
      expect(locationService.reads, 1);
    },
  );

  for (final persisted in ['generado', 'generando', 'planeado']) {
    test('timeout se reconcilia con estado remoto $persisted', () async {
      service.invokeGeneration = (_, id, _) async {
        generatedIds.add(id);
        row = trip(persisted);
        throw const ItineraryServiceException(ItineraryFailure.outcomeUnknown);
      };
      await controller.submitDraft(draft);
      expect(controller.creation, switch (persisted) {
        'generado' => ItineraryCreationStatus.ready,
        'generando' => ItineraryCreationStatus.pending,
        _ => ItineraryCreationStatus.unknown,
      });
      await controller.retryGeneration();
      expect(generatedIds, [ownItineraryId]);
      if (persisted == 'generando') {
        row = trip('planeado');
        await controller.consultCreation();
        expect(controller.creation, ItineraryCreationStatus.retryable);
      }
    });
  }

  test(
    'HTTP 409 se reconcilia por lectura y bloquea una fila en generación',
    () async {
      service.invokeGeneration = (_, id, _) async {
        generatedIds.add(id);
        row = trip('generando');
        throw const ItineraryServiceException(ItineraryFailure.conflict);
      };
      await controller.submitDraft(draft);
      expect(controller.creation, ItineraryCreationStatus.pending);
      await controller.retryGeneration();
      expect(generatedIds, [ownItineraryId]);
    },
  );

  test(
    'la lista recupera un borrador anterior sin ejecutar otro INSERT',
    () async {
      service.fetch = () async => [trip('planeado')];
      await controller.load();
      await controller.openDraft(controller.itineraries.single);
      expect(controller.creation, ItineraryCreationStatus.retryable);
      await controller.retryGeneration(radiusKm: 10);
      expect(controller.creation, ItineraryCreationStatus.ready);
      expect(service.origins.single.radiusKm, 10);
      expect(inserts, 0);
    },
  );

  test(
    'coincidencias ambiguas tras un INSERT incierto exigen elección explícita',
    () async {
      service
        ..insertDraft = (_, _) async {
          inserts++;
          throw const ItineraryServiceException(
            ItineraryFailure.outcomeUnknown,
          );
        }
        ..fetch = () async => [
          trip('planeado'),
          trip('planeado', id: secondItineraryId),
        ];
      await controller.submitDraft(draft);
      expect(controller.creation, ItineraryCreationStatus.unknown);
      expect(controller.recoveryCandidates?.length, 2);
      expect(controller.draftId, isNull);
      await controller.submitDraft(draft);
      expect(inserts, 1);
      expect(generatedIds, isEmpty);
      await controller.useCandidate(ownItineraryId);
      expect(controller.draftId, ownItineraryId);
      expect(controller.creation, ItineraryCreationStatus.retryable);
    },
  );

  test(
    'logout durante INSERT invalida la respuesta y evita invocar Gemini',
    () async {
      final pending = Completer<String>();
      service.insertDraft = (_, _) => pending.future;
      final operation = controller.submitDraft(draft);
      await Future<void>.delayed(Duration.zero);
      await auth.signOut();
      pending.complete(ownItineraryId);
      await operation;
      expect(controller.creation, ItineraryCreationStatus.initial);
      expect(controller.itineraries, isEmpty);
      expect(generatedIds, isEmpty);
    },
  );

  test(
    'logout durante obtención de GPS cancela lectura y no inserta ni genera',
    () async {
      final pending = Completer<DeviceLocation>();
      locationService.pending = pending;
      final operation = controller.submitDraft(draft);
      expect(controller.creation, ItineraryCreationStatus.locating);
      await auth.signOut();
      pending.complete(locationService.result);
      await operation;
      expect(locationService.cancellations, greaterThanOrEqualTo(1));
      expect(controller.creation, ItineraryCreationStatus.initial);
      expect(inserts, 0);
      expect(generatedIds, isEmpty);
    },
  );

  test(
    'la respuesta de A no selecciona ni actualiza un viaje en la sesión B',
    () async {
      final entered = Completer<void>();
      final pending = Completer<void>();
      service.invokeGeneration = (_, _, _) {
        entered.complete();
        return pending.future;
      };
      final operation = controller.submitDraft(draft);
      await entered.future;
      authService.emit(const AuthUser(id: otherAuthId));
      await Future<void>.delayed(Duration.zero);
      expect(auth.confirmedProfile?.authId, otherAuthId);
      row = trip('generado');
      pending.complete();
      await operation;
      expect(controller.creation, ItineraryCreationStatus.initial);
      expect(controller.itineraries, isEmpty);
      expect(budget.selectedItineraryId, isNull);
    },
  );

  test('un perfil ausente no puede iniciar alta ni generación', () async {
    await auth.signOut();
    authService.fetchProfile = (_) async => null;
    await auth.signIn(email: 'test@example.invalid', password: 'test-only');
    await controller.submitDraft(draft);
    expect(controller.canCreate, isFalse);
    expect(inserts, 0);
    expect(generatedIds, isEmpty);
  });

  test(
    'una generación tardía actualiza A sin reemplazar la selección posterior B',
    () async {
      final first = trip('generado', id: secondItineraryId);
      final last = UserItinerary.fromJson(
        itineraryFixture(id: '77777777-7777-4777-8777-777777777777'),
      );
      service.fetch = () async => [first, last];
      await controller.load();
      controller.selectItinerary(first.id);
      final entered = Completer<void>();
      final waiting = Completer<void>();
      service.invokeGeneration = (_, _, _) {
        entered.complete();
        return waiting.future;
      };
      final operation = controller.submitDraft(draft);
      await entered.future;
      controller.selectItinerary(last.id);
      row = trip('generado');
      waiting.complete();
      await operation;
      expect(controller.creation, ItineraryCreationStatus.ready);
      expect(controller.generated?.id, ownItineraryId);
      expect(controller.selected, same(last));
      expect(budget.selectedItineraryId, last.id);
      expect(controller.itineraries.map((i) => i.id), contains(ownItineraryId));
    },
  );

  test('un listado anterior no revierte la generación ya confirmada', () async {
    final planned = trip('planeado');
    final another = trip('generado', id: secondItineraryId);
    service.fetch = () async => [planned, another];
    await controller.load();
    await controller.openDraft(planned);
    final requested = Completer<void>();
    final oldRows = Completer<List<UserItinerary>>();
    var reads = 0;
    service.fetch = () {
      if (++reads == 1) {
        requested.complete();
        return oldRows.future;
      }
      return Future.value([planned, another]);
    };
    final refresh = controller.load();
    await requested.future;
    final generation = controller.retryGeneration();
    controller.selectItinerary(another.id);
    await generation;
    final confirmed = controller.generated;
    expect(confirmed?.state, 'generado');
    expect(controller.selected, same(another));
    oldRows.complete([planned]);
    await refresh;
    expect(
      controller.itineraries.where((trip) => trip.id == ownItineraryId).single,
      same(confirmed),
    );
    expect(controller.selected, same(another));
    expect(budget.selectedItineraryId, another.id);
    expect(controller.status, ItineraryStatus.loaded);
    expect(generatedIds, [ownItineraryId]);
    expect(inserts, 0);
  });

  for (final (failureKind, expectedIssue, canOpenSettings) in [
    (DeviceLocationFailure.denied, ItineraryOriginIssue.denied, false),
    (
      DeviceLocationFailure.deniedForever,
      ItineraryOriginIssue.deniedForever,
      true,
    ),
    (
      DeviceLocationFailure.serviceDisabled,
      ItineraryOriginIssue.serviceDisabled,
      true,
    ),
    (DeviceLocationFailure.timeout, ItineraryOriginIssue.timeout, false),
    (
      DeviceLocationFailure.invalidReading,
      ItineraryOriginIssue.invalidReading,
      false,
    ),
  ]) {
    test(
      'fallo GPS $failureKind bloquea INSERT y generación sin usar fallback',
      () async {
        locationService.error = DeviceLocationException(failureKind);
        await controller.submitDraft(draft);
        expect(controller.creation, ItineraryCreationStatus.failed);
        expect(controller.locationIssue, expectedIssue);
        expect(controller.canOpenLocationSettings, canOpenSettings);
        expect(controller.canEditRequest, isTrue);
        expect(inserts, 0);
        expect(generatedIds, isEmpty);
        if (canOpenSettings) {
          expect(await controller.openLocationSettings(), isTrue);
        }
      },
    );
  }

  test(
    'ubicación obsoleta, futura o con precisión insuficiente bloquea INSERT y generación',
    () async {
      for (final (reading, expectedIssue) in [
        (
          DeviceLocation(
            latitude: 25.54,
            longitude: -103.42,
            horizontalAccuracy: 20,
            timestamp: now.subtract(itineraryOriginMaxAge),
            accuracyStatus: DeviceLocationAccuracy.precise,
          ),
          ItineraryOriginIssue.staleReading,
        ),
        (
          DeviceLocation(
            latitude: 25.54,
            longitude: -103.42,
            horizontalAccuracy: 20,
            timestamp: now.add(const Duration(seconds: 2)),
            accuracyStatus: DeviceLocationAccuracy.precise,
          ),
          ItineraryOriginIssue.invalidReading,
        ),
        (
          DeviceLocation(
            latitude: 25.54,
            longitude: -103.42,
            horizontalAccuracy: itineraryOriginMaxHorizontalAccuracyMeters + 50,
            timestamp: now.subtract(const Duration(seconds: 3)),
            accuracyStatus: DeviceLocationAccuracy.approximate,
          ),
          ItineraryOriginIssue.insufficientAccuracy,
        ),
        (
          DeviceLocation(
            latitude: 25.54,
            longitude: -103.42,
            horizontalAccuracy: null,
            timestamp: now.subtract(const Duration(seconds: 3)),
            accuracyStatus: DeviceLocationAccuracy.approximate,
          ),
          ItineraryOriginIssue.insufficientAccuracy,
        ),
      ]) {
        controller.startAnotherDraft();
        locationService.result = reading;
        await controller.submitDraft(draft);
        expect(controller.creation, ItineraryCreationStatus.failed);
        expect(controller.locationIssue, expectedIssue);
        expect(controller.gpsController?.location, isNull);
        expect(inserts, 0);
        expect(generatedIds, isEmpty);
      }
    },
  );

  test(
    'catálogo vacío permite ampliar el radio explícitamente sobre el mismo borrador',
    () async {
      service.invokeGeneration = (_, id, origin) async {
        generatedIds.add(id);
        if (origin.radiusKm < 20) {
          throw const ItineraryServiceException(ItineraryFailure.emptyCatalog);
        }
        row = trip('generado');
      };

      await controller.submitDraft(draft);
      expect(controller.creation, ItineraryCreationStatus.retryable);
      expect(controller.generationFailure, ItineraryFailure.emptyCatalog);
      expect(controller.explorationRadiusKm, 5);
      expect(controller.canExpandRadius, isTrue);
      expect(controller.expandableRadiiKm, [10, 20]);
      expect(inserts, 1);

      await controller.retryGeneration(radiusKm: 10);
      expect(controller.creation, ItineraryCreationStatus.retryable);
      expect(controller.explorationRadiusKm, 10);
      expect(controller.expandableRadiiKm, [20]);
      expect(inserts, 1);

      await controller.retryGeneration(radiusKm: 20);
      expect(controller.creation, ItineraryCreationStatus.ready);
      expect(controller.explorationRadiusKm, 20);
      expect(inserts, 1);
      expect(service.origins.map((o) => o.radiusKm), [5, 10, 20]);
      expect(locationService.reads, 3);
    },
  );

  test('catálogo vacío en el radio máximo (20 km) no ofrece ampliación', () async {
    final maxDraft = ItineraryDraft(
      name: 'Escapada amplia',
      start: DateTime(2026, 11, 30),
      end: DateTime(2026, 11, 30),
      budgetCents: 17550,
      interests: ['Cultura'],
      radiusKm: 20,
    );
    service.invokeGeneration = (_, id, _) async {
      generatedIds.add(id);
      throw const ItineraryServiceException(ItineraryFailure.emptyCatalog);
    };
    await controller.submitDraft(maxDraft);
    expect(controller.creation, ItineraryCreationStatus.retryable);
    expect(controller.generationFailure, ItineraryFailure.emptyCatalog);
    expect(controller.canExpandRadius, isFalse);
    expect(controller.expandableRadiiKm, isEmpty);
  });

  test('presupuesto insuficiente marca el borrador como fallido sin reintento engañoso', () async {
    service.invokeGeneration = (_, id, _) async {
      generatedIds.add(id);
      throw const ItineraryServiceException(
        ItineraryFailure.insufficientBudget,
      );
    };
    await controller.submitDraft(draft);
    expect(controller.creation, ItineraryCreationStatus.failed);
    expect(controller.generationFailure, ItineraryFailure.insufficientBudget);
    expect(controller.canStartAnother, isTrue);
    expect(inserts, 1);
  });

  test(
    'fecha de inicio anterior al día local bloquea GPS, INSERT y Gemini',
    () async {
      final pastDraft = ItineraryDraft(
        name: 'Viaje vencido',
        start: DateTime(2026, 11, 29),
        end: DateTime(2026, 11, 30),
        budgetCents: 17550,
        interests: const ['Cultura'],
      );
      await controller.submitDraft(pastDraft);
      expect(controller.creation, ItineraryCreationStatus.failed);
      expect(
        controller.creationMessage,
        const ItineraryServiceException(ItineraryFailure.invalidDates).message,
      );
      expect(controller.canEditRequest, isTrue);
      expect(locationService.reads, 0);
      expect(inserts, 0);
      expect(generatedIds, isEmpty);
    },
  );
}
