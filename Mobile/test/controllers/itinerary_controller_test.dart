import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/itinerary_draft.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/budget_optimizer_service.dart';
import 'package:viex/services/itinerary_service.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/budget_simulation_fixture.dart';
import '../fixtures/device_location_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

void main() {
  late FakeAuthService authService;
  late AuthController auth;
  late BudgetController budget;
  late FakeItineraryService service;
  late ItineraryController controller;

  Future<void> signIn() => auth.signIn(
    email: 'test@example.invalid',
    password: 'test-only-password',
  );
  Future<void> settle() => Future<void>.delayed(Duration.zero);
  UserItinerary own({
    String id = ownItineraryId,
    bool generated = true,
    String owner = testProfileId,
  }) => UserItinerary.fromJson(
    itineraryFixture(id: id, generated: generated, owner: owner),
  );

  setUp(() {
    authService = FakeAuthService()
      ..fetchProfile = (id) async => UserProfile.fromJson(
        profileFixture(authId: id)
          ..['id'] = id == testAuthId ? testProfileId : otherProfileId,
      );
    auth = AuthController(authService);
    budget = BudgetController();
    service = FakeItineraryService()..fetch = () async => [own()];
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

  test('sin sesión no consulta ni selecciona', () async {
    await controller.load();
    expect(controller.status, ItineraryStatus.signedOut);
    expect(controller.selectItinerary(ownItineraryId), isFalse);
    expect(service.calls, 0);
    expect(budget.selectedItineraryId, isNull);
  });

  test('perfil inexistente no habilita consulta', () async {
    authService.fetchProfile = (_) async => null;
    await signIn();
    await controller.load();
    expect(controller.status, ItineraryStatus.profileMissing);
    expect(service.calls, 0);
  });

  test('consulta explícita: lista vacía y reintento', () async {
    await signIn();
    expect(service.calls, 0);
    expect(controller.status, ItineraryStatus.initial);
    service.fetch = () async => [];
    await controller.load();
    expect(controller.status, ItineraryStatus.empty);
    service.fetch = () async => [own()];
    await controller.load();
    expect(controller.status, ItineraryStatus.loaded);
    expect(controller.itineraries.single.id, ownItineraryId);
  });

  test('permite consultar una fila propia incompatible y reserva el simulador para contenido compatible', () async {
    service.fetch = () async => [
      own(),
      own(id: secondItineraryId, generated: false),
    ];
    await signIn();
    await controller.load();
    expect(controller.selectItinerary(secondItineraryId), isTrue);
    expect(controller.selected?.id, secondItineraryId);
    expect(controller.canSimulate, isFalse);
    expect(budget.selectedItineraryId, isNull);
    expect(controller.selectItinerary('unknown'), isFalse);
    expect(controller.selectItinerary(ownItineraryId), isTrue);
    expect(budget.selectedItineraryId, ownItineraryId);
    expect(controller.selected?.id, ownItineraryId);
    expect(controller.selectItinerary(null), isTrue);
    expect(budget.selectedItineraryId, isNull);
  });

  test('varios itinerarios compatibles se pueden alternar', () async {
    service.fetch = () async => [own(), own(id: secondItineraryId)];
    await signIn();
    await controller.load();
    controller.selectItinerary(ownItineraryId);
    controller.selectItinerary(secondItineraryId);
    expect(budget.selectedItineraryId, secondItineraryId);
  });

  test('refrescar conserva el UUID, descarta propuestas de otra revisión y respeta el presupuesto local', () async {
    budget.updateBudget('75.50');
    await signIn();
    await controller.load();
    controller.selectItinerary(ownItineraryId);
    final fresh = own();
    service.fetch = () async => [fresh];
    await controller.load();
    expect(controller.selected, same(fresh));
    expect(budget.selectedItineraryId, ownItineraryId);
    expect(budget.budgetCents, 7550);
    expect(budget.totalEstimatedCents, 5500);
  });

  test('logout limpia lista y selección inmediatamente', () async {
    await signIn();
    await controller.load();
    controller.selectItinerary(ownItineraryId);
    final logout = auth.signOut();
    expect(controller.itineraries, isEmpty);
    expect(controller.selected, isNull);
    expect(budget.selectedItineraryId, isNull);
    await logout;
  });

  test(
    'cambio de usuario invalida datos aun antes de completar el nuevo perfil',
    () async {
      await signIn();
      await controller.load();
      controller.selectItinerary(ownItineraryId);
      authService.emit(const AuthUser(id: otherAuthId));
      expect(controller.itineraries, isEmpty);
      expect(budget.selectedItineraryId, isNull);
      await settle();
      expect(controller.status, ItineraryStatus.initial);
      service.fetch = () async => [own(owner: otherProfileId)];
      await controller.load();
      expect(controller.itineraries.single.ownerProfileId, otherProfileId);
    },
  );

  test('fila de otro perfil y duplicados se rechazan sin mostrarse', () async {
    await signIn();
    for (final result in [
      [own(owner: otherProfileId)],
      [own(), own()],
    ]) {
      service.fetch = () async => result;
      await controller.load();
      expect(controller.status, ItineraryStatus.error);
      expect(controller.itineraries, isEmpty);
    }
  });

  test('errores de consulta no exponen detalles sensibles', () async {
    service.fetch = () async => throw StateError('test-only-secret');
    await signIn();
    await controller.load();
    expect(controller.status, ItineraryStatus.error);
    expect(controller.message, isNot(contains('test-only-secret')));
    expect(budget.selectedItineraryId, isNull);
  });

  test('consulta en curso no admite duplicados', () async {
    final pending = Completer<List<UserItinerary>>();
    service.fetch = () => pending.future;
    await signIn();
    final first = controller.load();
    await settle();
    await controller.load();
    expect(service.calls, 1);
    expect(controller.status, ItineraryStatus.loading);
    pending.complete([own()]);
    await first;
  });

  test('respuesta atrasada después de logout se descarta', () async {
    final pending = Completer<List<UserItinerary>>();
    service.fetch = () => pending.future;
    await signIn();
    final first = controller.load();
    await settle();
    await auth.signOut();
    pending.complete([own()]);
    await first;
    expect(controller.status, ItineraryStatus.signedOut);
    expect(controller.itineraries, isEmpty);
  });

  test('respuesta de A no sustituye la lista de B', () async {
    final pending = Completer<List<UserItinerary>>();
    service.fetch = () => pending.future;
    await signIn();
    final first = controller.load();
    await settle();
    authService.emit(const AuthUser(id: otherAuthId));
    await settle();
    service.fetch = () async => [
      own(id: secondItineraryId, owner: otherProfileId),
    ];
    await controller.load();
    pending.complete([own()]);
    await first;
    expect(controller.itineraries.single.id, secondItineraryId);
  });

  test(
    'error atrasado no oculta la lista de una nueva sesión del mismo usuario',
    () async {
      final pending = Completer<List<UserItinerary>>();
      service.fetch = () => pending.future;
      await signIn();
      final first = controller.load();
      await settle();
      await auth.signOut();
      await signIn();
      service.fetch = () async => [own(id: secondItineraryId)];
      await controller.load();
      pending.completeError(
        const ItineraryServiceException(ItineraryFailure.network),
      );
      await first;
      expect(controller.status, ItineraryStatus.loaded);
      expect(controller.itineraries.single.id, secondItineraryId);
      expect(controller.message, isNull);
    },
  );

  test(
    'sesión caducada limpia selección y evita consultar con token ausente',
    () async {
      await signIn();
      await controller.load();
      controller.selectItinerary(ownItineraryId);
      authService.token = () async =>
          throw const AuthServiceException(AuthFailure.session);
      await controller.load();
      expect(controller.itineraries, isEmpty);
      expect(budget.selectedItineraryId, isNull);
      expect(service.calls, 1);
    },
  );

  test(
    'dispose descarta respuestas tardías y retira la escucha de Auth',
    () async {
      final separate = ItineraryController(
        authController: auth,
        budgetController: budget,
        itineraryService: service,
      );
      final pending = Completer<List<UserItinerary>>();
      service.fetch = () => pending.future;
      await signIn();
      final first = separate.load();
      await settle();
      separate.dispose();
      pending.complete([own()]);
      await first;
      expect(separate.itineraries, isEmpty);
    },
  );

  test(
    'logout borra resultado de simulación inyectado, no altera datos locales',
    () async {
      final mock = MockClient(
        (_) async => http.Response(
          jsonEncode(simulationFixture()..['itinerario_id'] = ownItineraryId),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final optimizer = BudgetOptimizerService(client: mock);
      final separateBudget = BudgetController(
        optimizerService: optimizer,
        accessTokenProvider: () async => 'test-only-token',
      );
      final separate = ItineraryController(
        authController: auth,
        budgetController: separateBudget,
        itineraryService: service,
      );
      addTearDown(() {
        separate.dispose();
        separateBudget.dispose();
        optimizer.close();
        mock.close();
      });
      await signIn();
      await separate.load();
      separate.selectItinerary(ownItineraryId);
      separateBudget.updateBudget('100');
      await separateBudget
          .requestSimulation(); // Solo HTTP simulado, no Edge Function real.
      expect(separateBudget.simulation, isNotNull);
      final logout = auth.signOut();
      expect(separateBudget.simulation, isNull);
      expect(separateBudget.selectedItineraryId, isNull);
      expect(separateBudget.budgetCents, 10000);
      expect(separateBudget.activities.length, 3);
      await logout;
    },
  );

  test(
    'la recarga conserva la selección que el usuario hace mientras espera',
    () async {
      final first = own();
      final second = own(id: secondItineraryId);
      service.fetch = () async => [first, second];
      await signIn();
      await controller.load();
      controller.selectItinerary(first.id);
      final pending = Completer<List<UserItinerary>>();
      service.fetch = () => pending.future;
      final refresh = controller.load();
      expect(controller.status, ItineraryStatus.loading);
      expect(controller.selected, same(first));
      expect(controller.selectItinerary(second.id), isTrue);
      pending.complete([own(), own(id: secondItineraryId)]);
      await refresh;
      expect(controller.selected?.id, second.id);
      expect(budget.selectedItineraryId, second.id);
      service.fetch = () async => [first];
      await controller.load();
      expect(controller.selected, isNull);
      expect(budget.selectedItineraryId, isNull);
    },
  );

  test(
    'una recarga fallida conserva los datos de la cuenta y permite reintentar',
    () async {
      final first = own();
      service.fetch = () async => [first];
      await signIn();
      await controller.load(selectSingle: true);
      service.fetch = () async =>
          throw const ItineraryServiceException(ItineraryFailure.network);
      await controller.load();
      expect(controller.status, ItineraryStatus.loaded);
      expect(controller.selected, same(first));
      expect(controller.canSimulate, isTrue);
      expect(controller.message, isNotNull);
      expect(controller.canLoad, isTrue);
    },
  );

  test(
    'eliminar un itinerario no activo conserva el activo y su simulación',
    () async {
      final first = own();
      final second = own(id: secondItineraryId);
      final mock = MockClient(
        (_) async => http.Response(
          jsonEncode(simulationFixture()..['itinerario_id'] = ownItineraryId),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final optimizer = BudgetOptimizerService(client: mock);
      final separateBudget = BudgetController(
        optimizerService: optimizer,
        accessTokenProvider: () async => 'test-only-token',
      );
      final separate = ItineraryController(
        authController: auth,
        budgetController: separateBudget,
        itineraryService: service,
      );
      addTearDown(() {
        separate.dispose();
        separateBudget.dispose();
        optimizer.close();
        mock.close();
      });

      service.fetch = () async => [first, second];
      await signIn();
      await separate.load();
      separate.selectItinerary(first.id);
      separateBudget.updateBudget('100');
      await separateBudget.requestSimulation();
      expect(separateBudget.simulation, isNotNull);

      final result = await separate.deleteItineraries([second.id]);
      expect(result.allDeleted, isTrue);
      expect(service.deleteCalls, 1);
      expect(separate.itineraries.map((r) => r.id), [first.id]);
      expect(separate.selected?.id, first.id);
      expect(separateBudget.selectedItineraryId, first.id);
      expect(separateBudget.simulation, isNotNull);
    },
  );

  test(
    'eliminar el itinerario activo selecciona el siguiente, descarta simulación y pasa a vacío al borrar todos',
    () async {
      final first = own();
      final second = own(id: secondItineraryId);
      final mock = MockClient(
        (_) async => http.Response(
          jsonEncode(simulationFixture()..['itinerario_id'] = ownItineraryId),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      final optimizer = BudgetOptimizerService(client: mock);
      final separateBudget = BudgetController(
        optimizerService: optimizer,
        accessTokenProvider: () async => 'test-only-token',
      );
      final separate = ItineraryController(
        authController: auth,
        budgetController: separateBudget,
        itineraryService: service,
      );
      addTearDown(() {
        separate.dispose();
        separateBudget.dispose();
        optimizer.close();
        mock.close();
      });

      service.fetch = () async => [first, second];
      await signIn();
      await separate.load();
      separate.selectItinerary(first.id);
      separateBudget.updateBudget('100');
      await separateBudget.requestSimulation();
      expect(separateBudget.simulation, isNotNull);

      final deleteFirst = await separate.deleteItineraries([first.id]);
      expect(deleteFirst.allDeleted, isTrue);
      expect(separate.itineraries.map((r) => r.id), [second.id]);
      expect(separate.selected?.id, second.id);
      expect(separateBudget.selectedItineraryId, second.id);
      expect(separateBudget.simulation, isNull);

      final deleteLast = await separate.deleteItineraries([second.id]);
      expect(deleteLast.allDeleted, isTrue);
      expect(separate.itineraries, isEmpty);
      expect(separate.status, ItineraryStatus.empty);
      expect(separate.selected, isNull);
      expect(separateBudget.selectedItineraryId, isNull);
    },
  );

  test(
    'eliminar un itinerario recién generado o borrador limpia el estado de creación',
    () async {
      final now = DateTime.utc(2026, 11, 30, 12, 0, 15);
      final gps = FakeDeviceLocationService()
        ..result = DeviceLocation(
          latitude: 25.54,
          longitude: -103.42,
          horizontalAccuracy: 18,
          timestamp: now.subtract(const Duration(seconds: 5)),
          accuracyStatus: DeviceLocationAccuracy.precise,
        );
      var row = UserItinerary.fromJson(
        itineraryFixture(generated: false)..['estado'] = 'planeado',
      );
      service.insertDraft = (_, _) async => ownItineraryId;
      service.findDraft = (_, _) async => row;
      service.invokeGeneration = (_, _, _) async {
        row = own(generated: true);
      };
      final separate = ItineraryController(
        authController: auth,
        budgetController: budget,
        itineraryService: service,
        locationService: gps,
        clock: () => now,
      );
      addTearDown(separate.dispose);

      await signIn();
      await separate.submitDraft(
        ItineraryDraft(
          name: 'Viaje generado',
          start: DateTime(2026, 11, 30),
          end: DateTime(2026, 11, 30),
          budgetCents: 10000,
          interests: const ['Cultura'],
        ),
      );
      expect(separate.creation, ItineraryCreationStatus.ready);
      expect(separate.generated?.id, ownItineraryId);

      final result = await separate.deleteItineraries([ownItineraryId]);
      expect(result.allDeleted, isTrue);
      expect(separate.generated, isNull);
      expect(separate.draftId, isNull);
      expect(separate.creation, ItineraryCreationStatus.initial);
    },
  );

  test('doble invocación concurrente de deleteItineraries evita duplicados', () async {
    final pending = Completer<List<String>>();
    service.fetch = () async => [own(), own(id: secondItineraryId)];
    service.removeItineraries = (_, _) => pending.future;
    await signIn();
    await controller.load();

    final firstCall = controller.deleteItineraries([ownItineraryId]);
    expect(controller.isDeleting, isTrue);
    final secondCall = await controller.deleteItineraries([secondItineraryId]);
    expect(secondCall.blocked, isTrue);
    expect(service.deleteCalls, 1);

    pending.complete([ownItineraryId]);
    final firstResult = await firstCall;
    expect(firstResult.allDeleted, isTrue);
    expect(controller.isDeleting, isFalse);
    expect(controller.itineraries.map((r) => r.id), [secondItineraryId]);
  });

  test(
    'error del Backend y eliminación parcial conservan el estado real y exponen error seguro',
    () async {
      final first = own();
      final second = own(id: secondItineraryId);
      service.fetch = () async => [first, second];
      await signIn();
      await controller.load();
      controller.selectItinerary(first.id);

      for (final kind in [
        ItineraryFailure.forbidden,
        ItineraryFailure.network,
      ]) {
        service.removeItineraries = (_, _) async =>
            throw ItineraryServiceException(kind);
        final failed = await controller.deleteItineraries([first.id, second.id]);
        expect(failed.allDeleted, isFalse);
        expect(failed.deletedIds, isEmpty);
        expect(controller.isDeleting, isFalse);
        expect(controller.deleteError, isNotNull);
        expect(controller.itineraries.length, 2);
        expect(controller.selected?.id, first.id);
      }

      service.removeItineraries = (_, _) async => [second.id];
      final partial = await controller.deleteItineraries([first.id, second.id]);
      expect(partial.allDeleted, isFalse);
      expect(partial.deletedIds, [second.id]);
      expect(controller.deleteError, contains('1 de 2'));
      expect(controller.itineraries.map((r) => r.id), [first.id]);
      expect(controller.selected?.id, first.id);
    },
  );

  test(
    'cambio de usuario y cierre de sesión protegen la sesión B durante y fuera de eliminación',
    () async {
      final pending = Completer<List<String>>();
      service.fetch = () async => [own()];
      service.removeItineraries = (_, _) => pending.future;
      await signIn();
      await controller.load();

      // Rechaza ID que no pertenece al perfil actual sin llamar al servicio.
      final foreignAttempt = await controller.deleteItineraries([
        secondItineraryId,
      ]);
      expect(foreignAttempt.blocked, isTrue);
      expect(service.deleteCalls, 0);

      // Cambio de usuario con eliminación en vuelo descarta la respuesta tardía.
      final inFlight = controller.deleteItineraries([ownItineraryId]);
      await settle();
      authService.emit(const AuthUser(id: otherAuthId));
      await settle();
      service.fetch = () async => [
        own(id: secondItineraryId, owner: otherProfileId),
      ];
      await controller.load();
      pending.complete([ownItineraryId]);
      final result = await inFlight;
      expect(result.blocked, isTrue);
      expect(controller.isDeleting, isFalse);
      expect(controller.deleteError, isNull);
      expect(controller.itineraries.single.id, secondItineraryId);
      expect(controller.itineraries.single.ownerProfileId, otherProfileId);

      // Cierre de sesión limpia cualquier estado de borrado.
      await auth.signOut();
      expect(controller.itineraries, isEmpty);
      expect(controller.canDelete, isFalse);
    },
  );
}
