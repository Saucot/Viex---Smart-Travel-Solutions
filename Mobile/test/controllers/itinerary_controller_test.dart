import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/budget_optimizer_service.dart';
import 'package:viex/services/itinerary_service.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/budget_simulation_fixture.dart';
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

  test(
    'elige únicamente un itinerario propio, devuelto y compatible',
    () async {
      service.fetch = () async => [
        own(),
        own(id: secondItineraryId, generated: false),
      ];
      await signIn();
      await controller.load();
      expect(controller.selectItinerary(secondItineraryId), isFalse);
      expect(controller.selectItinerary('unknown'), isFalse);
      expect(controller.selectItinerary(ownItineraryId), isTrue);
      expect(budget.selectedItineraryId, ownItineraryId);
      expect(controller.selected?.id, ownItineraryId);
      expect(controller.selectItinerary(null), isTrue);
      expect(budget.selectedItineraryId, isNull);
    },
  );

  test('varios itinerarios compatibles se pueden alternar', () async {
    service.fetch = () async => [own(), own(id: secondItineraryId)];
    await signIn();
    await controller.load();
    controller.selectItinerary(ownItineraryId);
    controller.selectItinerary(secondItineraryId);
    expect(budget.selectedItineraryId, secondItineraryId);
  });

  test(
    'refrescar lista limpia selección previa sin tocar presupuesto local',
    () async {
      budget.updateBudget('75.50');
      await signIn();
      await controller.load();
      controller.selectItinerary(ownItineraryId);
      await controller.load();
      expect(controller.selected, isNull);
      expect(budget.selectedItineraryId, isNull);
      expect(budget.budgetCents, 7550);
      expect(budget.totalEstimatedCents, 5500);
    },
  );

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
}
