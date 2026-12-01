import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/services/budget_optimizer_service.dart';

import '../fixtures/budget_simulation_fixture.dart';

// Solo se entrega al cliente HTTP simulado, nunca a Supabase.
Future<String?> testSession() async => 'controller-test-not-a-session';

http.Response response({num budget = 100}) => http.Response(
  jsonEncode(simulationFixture(budget: budget)),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  BudgetController create({
    required Future<http.Response> Function(http.Request) handler,
    Future<String?> Function()? session = testSession,
    bool autoDispose = true,
  }) {
    final client = MockClient(handler);
    final service = BudgetOptimizerService(client: client);
    addTearDown(client.close);
    addTearDown(service.close);
    final controller = BudgetController(
      optimizerService: service,
      accessTokenProvider: session,
    );
    if (autoDispose) addTearDown(controller.dispose);
    return controller;
  }

  void prepare(BudgetController controller, {String budget = '100'}) {
    controller.updateBudget(budget);
    controller.selectItinerary(testItineraryId);
  }

  test('inicia sin simulación, contexto ni cliente por defecto', () async {
    final controller = BudgetController();
    addTearDown(controller.dispose);
    expect(controller.simulationStatus, BudgetSimulationStatus.initial);
    expect(controller.simulation, isNull);
    expect(controller.selectedItineraryId, isNull);
    expect(controller.simulationError, isNull);
    controller.updateBudget('100');
    await controller.requestSimulation();
    expect(controller.simulationStatus, BudgetSimulationStatus.error);
    expect(controller.simulationError, contains('sesión válida'));
    expect(controller.totalEstimatedCents, 5500);
  });

  test(
    'notifica carga y éxito sin alterar cálculos ni actividades locales',
    () async {
      final pending = Completer<http.Response>();
      final controller = create(handler: (_) => pending.future);
      prepare(controller);
      final states = <BudgetSimulationStatus>[];
      controller.addListener(() => states.add(controller.simulationStatus));
      final request = controller.requestSimulation();
      expect(controller.isSimulating, isTrue);
      expect(controller.simulation, isNull);
      pending.complete(response());
      await request;
      expect(states, [
        BudgetSimulationStatus.loading,
        BudgetSimulationStatus.success,
      ]);
      expect(controller.simulation!.originalCost, 130);
      expect(controller.simulation!.keptActivities.single.protected, isTrue);
      expect(controller.totalEstimatedCents, 5500);
      expect(controller.differenceCents, 4500);
      expect(controller.activities, hasLength(3));
    },
  );

  test(
    'acepta presupuesto cero y representa advertencias del Backend',
    () async {
      final controller = create(
        handler: (request) async {
          expect(jsonDecode(request.body)['presupuesto_maximo'], 0);
          return response(budget: 0);
        },
      );
      prepare(controller, budget: '0');
      await controller.requestSimulation();
      expect(controller.simulationStatus, BudgetSimulationStatus.warning);
      expect(controller.simulation!.warnings, isNotEmpty);
      expect(controller.simulation!.withinBudget, isFalse);
    },
  );

  for (final status in [400, 401, 500]) {
    test(
      'representa error HTTP $status sin divulgar detalle del servidor',
      () async {
        final controller = create(
          handler: (_) async =>
              http.Response('{"error":"detalle-interno-de-prueba"}', status),
        );
        prepare(controller);
        await controller.requestSimulation();
        expect(controller.simulationStatus, BudgetSimulationStatus.error);
        expect(controller.simulation, isNull);
        expect(controller.simulationError, isNot(contains('detalle-interno')));
      },
    );
  }

  test('representa error de red y permite reintentar', () async {
    var calls = 0;
    final controller = create(
      handler: (_) async {
        if (++calls == 1) throw http.ClientException('fallo simulado');
        return response();
      },
    );
    prepare(controller);
    await controller.requestSimulation();
    expect(controller.simulationStatus, BudgetSimulationStatus.error);
    expect(controller.simulationError, contains('conectar'));
    await controller.requestSimulation();
    expect(controller.simulationStatus, BudgetSimulationStatus.success);
    expect(controller.simulationError, isNull);
  });

  test('sin presupuesto, itinerario o sesión nunca invoca HTTP', () async {
    var calls = 0;
    final controller = create(
      handler: (_) async {
        calls++;
        return response();
      },
    );
    await controller.requestSimulation();
    expect(controller.simulationError, contains('presupuesto válido'));
    controller.updateBudget('100');
    await controller.requestSimulation();
    expect(controller.simulationError, contains('itinerario propio'));
    final noSession = create(
      handler: (_) async {
        calls++;
        return response();
      },
      session: () async => null,
    );
    prepare(noSession);
    await noSession.requestSimulation();
    expect(noSession.simulationError, contains('sesión válida'));
    final noProvider = create(
      handler: (_) async {
        calls++;
        return response();
      },
      session: null,
    );
    prepare(noProvider);
    await noProvider.requestSimulation();
    expect(calls, 0);
  });

  test('un contexto mal formado se rechaza localmente sin HTTP', () async {
    var calls = 0;
    final controller = create(
      handler: (_) async {
        calls++;
        return response();
      },
    );
    controller.updateBudget('100');
    controller.selectItinerary('no-es-un-uuid');
    await controller.requestSimulation();
    expect(controller.simulationStatus, BudgetSimulationStatus.error);
    expect(calls, 0);
  });

  test(
    'invalida solo cuando cambia el presupuesto aplicado o el itinerario',
    () async {
      final controller = create(handler: (_) async => response());
      prepare(controller);
      await controller.requestSimulation();
      controller.updateBudget('100.00');
      controller.selectItinerary(testItineraryId);
      expect(controller.simulationStatus, BudgetSimulationStatus.success);
      expect(controller.updateBudget('inválido'), isFalse);
      expect(controller.simulation, isNotNull);
      controller.updateBudget('50');
      expect(controller.simulationStatus, BudgetSimulationStatus.discarded);
      expect(controller.simulation, isNull);
      await controller.requestSimulation();
      controller.selectItinerary('22222222-2222-4222-8222-222222222222');
      expect(controller.simulation, isNull);
      expect(controller.simulationStatus, BudgetSimulationStatus.discarded);
    },
  );

  test(
    'una respuesta atrasada no reemplaza la petición más reciente',
    () async {
      final old = Completer<http.Response>();
      final next = Completer<http.Response>();
      var calls = 0;
      final controller = create(
        handler: (_) => ++calls == 1 ? old.future : next.future,
      );
      prepare(controller);
      final first = controller.requestSimulation();
      await Future<void>.delayed(Duration.zero);
      controller.updateBudget('50');
      final second = controller.requestSimulation();
      await Future<void>.delayed(Duration.zero);
      next.complete(response(budget: 50));
      await second;
      old.complete(response(budget: 100));
      await first;
      expect(calls, 2);
      expect(controller.simulation!.maximumBudget, 50);
      expect(controller.simulationStatus, BudgetSimulationStatus.warning);
    },
  );

  test('un error atrasado no oculta una simulación más reciente', () async {
    final old = Completer<http.Response>();
    var calls = 0;
    final controller = create(
      handler: (_) async => ++calls == 1 ? old.future : response(),
    );
    prepare(controller);
    final first = controller.requestSimulation();
    await Future<void>.delayed(Duration.zero);
    controller.discardSimulation();
    await controller.requestSimulation();
    old.completeError(http.ClientException('fallo antiguo'));
    await first;
    expect(controller.simulationStatus, BudgetSimulationStatus.success);
    expect(controller.simulationError, isNull);
  });

  test('evita duplicados incluso mientras obtiene la sesión', () async {
    final session = Completer<String?>();
    var calls = 0;
    var sessionCalls = 0;
    final controller = create(
      handler: (_) async {
        calls++;
        return response();
      },
      session: () {
        sessionCalls++;
        return session.future;
      },
    );
    prepare(controller);
    final first = controller.requestSimulation();
    await controller.requestSimulation();
    expect(sessionCalls, 1);
    session.complete('controller-test-not-a-session');
    await first;
    expect(calls, 1);
  });

  test('descartar o cerrar sesión ignora el resultado pendiente', () async {
    final pending = Completer<http.Response>();
    final controller = create(handler: (_) => pending.future);
    prepare(controller);
    final request = controller.requestSimulation();
    await Future<void>.delayed(Duration.zero);
    controller.selectItinerary(null);
    pending.complete(response());
    await request;
    expect(controller.simulation, isNull);
    expect(controller.simulationStatus, BudgetSimulationStatus.discarded);
    controller.discardSimulation();
    expect(controller.budgetCents, 10000);
  });

  test(
    'cambiar itinerario mientras obtiene la sesión no solicita el anterior',
    () async {
      final session = Completer<String?>();
      var calls = 0;
      final controller = create(
        handler: (_) async {
          calls++;
          return response();
        },
        session: () => session.future,
      );
      prepare(controller);
      final request = controller.requestSimulation();
      controller.selectItinerary(null);
      session.complete('controller-test-not-a-session');
      await request;
      expect(calls, 0);
      expect(controller.simulationStatus, BudgetSimulationStatus.discarded);
    },
  );

  test(
    'un fallo del proveedor de sesión no expone detalles ni invoca HTTP',
    () async {
      var calls = 0;
      final controller = create(
        handler: (_) async {
          calls++;
          return response();
        },
        session: () async => throw StateError('detalle-sensible-solo-prueba'),
      );
      prepare(controller);
      await controller.requestSimulation();
      expect(calls, 0);
      expect(controller.simulationStatus, BudgetSimulationStatus.error);
      expect(controller.simulationError, isNot(contains('detalle-sensible')));
    },
  );

  test('no notifica después de dispose con HTTP pendiente', () async {
    final pending = Completer<http.Response>();
    final controller = create(
      handler: (_) => pending.future,
      autoDispose: false,
    );
    prepare(controller);
    var notifications = 0;
    controller.addListener(() => notifications++);
    final request = controller.requestSimulation();
    await Future<void>.delayed(Duration.zero);
    controller.dispose();
    pending.complete(response());
    await request;
    expect(notifications, 1);
    expect(controller.updateBudget('30'), isFalse);
    await controller.requestSimulation();
  });

  test('no solicita HTTP si se destruye mientras obtiene el token', () async {
    final session = Completer<String?>();
    var calls = 0;
    final controller = create(
      handler: (_) async {
        calls++;
        return response();
      },
      session: () => session.future,
      autoDispose: false,
    );
    prepare(controller);
    final request = controller.requestSimulation();
    controller.dispose();
    session.complete('controller-test-not-a-session');
    await request;
    expect(calls, 0);
  });

  test('gestiona alternativas comerciales y marca warning si el costo ajustado discrepa', () async {
    final controller = create(
      handler: (request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['permitir_sustituciones'], isTrue);
        return http.Response(
          jsonEncode(
            simulationWithSubstitutionsFixture(budget: 200, suggestedCost: 20)
              ..['costo_ajustado'] = 150,
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      },
    );
    prepare(controller, budget: '200');
    await controller.requestSimulation();
    expect(controller.simulationStatus, BudgetSimulationStatus.warning);
    expect(controller.simulation!.suggestedActivities, hasLength(1));
    expect(controller.simulation!.hasAdjustedCostDiscrepancy, isTrue);
    expect(controller.totalEstimatedCents, 5500);
  });
}
