import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/models/itinerary_draft.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/itinerary_service.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

void main() {
  final draft = ItineraryDraft(
    name: 'Escapada de prueba',
    destination: 'Torreón, Coahuila',
    start: DateTime(2026, 11, 30),
    end: DateTime(2026, 11, 30),
    budgetCents: 17550,
    interests: ['Cultura'],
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
    service = FakeItineraryService()
      ..insertDraft = (profile, value) async {
        inserts++;
        expect(profile.id, testProfileId);
        expect(value, same(draft));
        return ownItineraryId;
      }
      ..findDraft = (_, id) async {
        expect(id, ownItineraryId);
        return row;
      }
      ..invokeGeneration = (_, id) async {
        generatedIds.add(id);
        row = trip('generado');
      };
    controller = ItineraryController(
      authController: auth,
      budgetController: budget,
      itineraryService: service,
    );
  });

  tearDown(() async {
    controller.dispose();
    budget.dispose();
    auth.dispose();
    await authService.close();
  });

  test('éxito confirmado actualiza lista, selección y presupuesto con el mismo UUID', () async {
    final stages = <ItineraryCreationStatus>[];
    controller.addListener(() => stages.add(controller.creation));
    await controller.submitDraft(draft);
    expect(inserts, 1);
    expect(generatedIds, [ownItineraryId]);
    expect(
      stages,
      containsAllInOrder([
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
  });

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
      service.invokeGeneration = (_, id) async => generatedIds.add(id);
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
    'un fallo controlado vuelve a consultar y el reintento conserva el UUID',
    () async {
      service.invokeGeneration = (_, id) async {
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
      expect(inserts, 1);
    },
  );

  test(
    'si la fila cambió a generado, repetir abre el resultado sin invocar',
    () async {
      service.invokeGeneration = (_, id) async {
        generatedIds.add(id);
        throw const ItineraryServiceException(ItineraryFailure.provider);
      };
      await controller.submitDraft(draft);
      row = trip('generado');
      await controller.retryGeneration();
      expect(controller.creation, ItineraryCreationStatus.ready);
      expect(generatedIds, [ownItineraryId]);
    },
  );

  for (final persisted in ['generado', 'generando', 'planeado']) {
    test('timeout se reconcilia con estado remoto $persisted', () async {
      service.invokeGeneration = (_, id) async {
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
      service.invokeGeneration = (_, id) async {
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
      await controller.retryGeneration();
      expect(controller.creation, ItineraryCreationStatus.ready);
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
      await auth.signOut();
      pending.complete(ownItineraryId);
      await operation;
      expect(controller.creation, ItineraryCreationStatus.initial);
      expect(controller.itineraries, isEmpty);
      expect(generatedIds, isEmpty);
    },
  );

  test(
    'la respuesta de A no selecciona ni actualiza un viaje en la sesión B',
    () async {
      final entered = Completer<void>();
      final pending = Completer<void>();
      service.invokeGeneration = (_, _) {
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
      service.invokeGeneration = (_, _) {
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
}
