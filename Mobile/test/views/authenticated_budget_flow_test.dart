import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/budget_optimizer_service.dart';
import 'package:viex/services/supabase_auth_service.dart';
import 'package:viex/views/budget_view.dart';
import 'package:viex/views/sign_in_view.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/budget_simulation_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

class _Flow {
  _Flow(
    this.authService,
    this.auth,
    this.budget,
    this.itineraries,
    this.requests,
    this.router,
  );
  final FakeAuthService authService;
  final AuthController auth;
  final BudgetController budget;
  final ItineraryController itineraries;
  final List<http.Request> requests;
  final GoRouter router;
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response _simulation(http.Request request) {
  final body = jsonDecode(request.body) as Map;
  return _json(
    simulationFixture(budget: body['presupuesto_maximo'] as num)
      ..['itinerario_id'] = body['itinerario_id'],
  );
}

void main() {
  Future<_Flow> mount(
    WidgetTester tester, {
    AuthUser? user = testAuthUser,
    bool profile = true,
    bool optimizer = true,
    Map<String, dynamic>? itinerary,
    Future<http.Response> Function(http.Request)? handler,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final authService = FakeAuthService()
      ..user = user
      ..fetchProfile = (id) async => !profile
          ? null
          : UserProfile.fromJson(
              profileFixture(authId: id)
                ..['id'] = id == testAuthId ? testProfileId : otherProfileId,
            );
    addTearDown(authService.close);
    final itineraries = FakeItineraryService()
      ..fetch = () async => [
        UserItinerary.fromJson(itinerary ?? itineraryFixture()),
        UserItinerary.fromJson(
          itineraryFixture(
            id: secondItineraryId,
            name: 'Segundo viaje de prueba',
          ),
        ),
      ];
    final requests = <http.Request>[];
    final mock = MockClient((r) async {
      requests.add(r);
      return handler == null ? _simulation(r) : handler(r);
    });
    addTearDown(mock.close);
    final service = optimizer
        ? BudgetOptimizerService(
            client: mock,
            publicApiKey: 'sb_publishable_test-only',
            timeout: timeout,
          )
        : null;
    await tester.pumpWidget(
      MyApp(
        authService: authService,
        itineraryService: itineraries,
        optimizerService: service,
      ),
    );
    final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
    router.go('/iniciar-sesion');
    await tester.pumpAndSettle();
    final auth = tester.widget<SignInView>(find.byType(SignInView)).controller;
    router.go('/presupuesto');
    await tester.pumpAndSettle();
    final view = tester.widget<BudgetView>(find.byType(BudgetView));
    return _Flow(
      authService,
      auth,
      view.controller,
      view.itineraryController!,
      requests,
      router,
    );
  }

  Future<void> prepare(
    WidgetTester tester,
    _Flow flow, {
    String amount = '100',
    bool select = true,
  }) async {
    await tester.ensureVisible(find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), amount);
    await tester.pumpAndSettle();
    final load = find.byKey(const Key('load-itineraries'));
    await tester.ensureVisible(load);
    await tester.tap(load);
    await tester.pumpAndSettle();
    if (select) {
      final choose = find.byKey(const Key('select-itinerary-$ownItineraryId'));
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
    }
  }

  Future<void> submit(WidgetTester tester, {bool settle = true}) async {
    final button = find.byKey(const Key('request-simulation'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  bool enabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.byKey(const Key('request-simulation')))
          .onPressed !=
      null;

  testWidgets('sin sesión o sin perfil no habilita simulación', (tester) async {
    final flow = await mount(tester, user: null);
    expect(enabled(tester), isFalse);
    expect(flow.requests, isEmpty);
    expect(find.text('Demostración local'), findsOneWidget);
  });

  testWidgets('sesión sin perfil no entrega token ni habilita acción', (
    tester,
  ) async {
    final flow = await mount(tester, profile: false);
    expect(flow.auth.status, AuthStatus.profileMissing);
    expect(enabled(tester), isFalse);
    expect(await flow.auth.validAccessToken(), isNull);
    expect(flow.requests, isEmpty);
  });

  testWidgets('sin selección o sin servicio no ejecuta HTTP', (tester) async {
    final flow = await mount(tester, optimizer: false);
    await prepare(tester, flow);
    expect(flow.itineraries.canSimulate, isTrue);
    expect(enabled(tester), isFalse);
    expect(
      find.textContaining('La simulación remota no está disponible'),
      findsOneWidget,
    );
    expect(flow.requests, isEmpty);
  });

  testWidgets('presupuesto válido sin selección permanece deshabilitado', (
    tester,
  ) async {
    final flow = await mount(tester);
    await prepare(tester, flow, select: false);
    expect(enabled(tester), isFalse);
    expect(flow.requests, isEmpty);
  });

  testWidgets(
    'contexto propio habilita POST con token vigente, apikey e importe convertido',
    (tester) async {
      final flow = await mount(tester);
      await prepare(tester, flow, amount: '90.25');
      flow.authService.token = () async => 'test-only-latest-token';
      expect(enabled(tester), isTrue);
      await submit(tester);
      final request = flow.requests.single;
      expect(request.method, 'POST');
      expect(request.url, BudgetOptimizerService.endpoint);
      expect(request.headers['Authorization'], 'Bearer test-only-latest-token');
      expect(request.headers['apikey'], 'sb_publishable_test-only');
      expect(jsonDecode(request.body), {
        'itinerario_id': ownItineraryId,
        'presupuesto_maximo': 90.25,
        'permitir_sustituciones': true,
      });
      expect(find.byKey(const Key('simulation-result')), findsOneWidget);
      expect(flow.budget.simulationStatus, BudgetSimulationStatus.success);
      expect(flow.budget.totalEstimatedCents, 5500);
      expect(
        tester.widget<Text>(find.byKey(const Key('simulation-original'))).data,
        r'$130.00',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('budget-total'))).data,
        r'$55.00 MXN',
      );
      expect(find.text('Protegida'), findsOneWidget);
      expect(find.text('Sin actividades sugeridas.'), findsOneWidget);
      expect(
        find.textContaining('Solo simulación: no modifica ni guarda'),
        findsOneWidget,
      );
      expect(
        flow.requests.every(
          (r) =>
              r.method == 'POST' &&
              r.url.path.endsWith('/optimizar-presupuesto'),
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'simular 100 MXN sobre 150 conserva el viaje original y su revisión',
    (tester) async {
      final reply = simulationFixture(budget: 100)
        ..['itinerario_id'] = ownItineraryId
        ..['costo_original'] = 150
        ..['costo_ajustado'] = 90
        ..['ahorro'] = 60;
      final kept = (reply['actividades_conservadas'] as List).single as Map;
      final removed = (reply['actividades_retiradas'] as List).single as Map;
      kept['costo_estimado'] = 90;
      removed['costo_estimado'] = 60;
      final flow = await mount(
        tester,
        itinerary: itineraryFixture()
          ..['presupuesto'] = 1000
          ..['itinerario_generado'] = {
            'costo_total_estimado': 150,
            'dias': [
              {
                'dia': 1,
                'actividades': [kept, removed],
              },
            ],
          },
        handler: (_) async => _json(reply),
      );
      await prepare(tester, flow, amount: '500');
      final original = flow.itineraries.selected!;
      flow.router.go('/presupuesto?viaje=$ownItineraryId');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '100');
      await tester.pumpAndSettle();
      await submit(tester);
      expect(jsonDecode(flow.requests.single.body), {
        'itinerario_id': ownItineraryId,
        'presupuesto_maximo': 100,
        'permitir_sustituciones': true,
      });
      expect(flow.requests.single.url, BudgetOptimizerService.endpoint);
      final result = flow.budget.simulation!;
      expect(result.originalCost, 150);
      expect(result.adjustedCost, 90);
      expect(result.savings, 60);
      expect(
        result.removedActivities.single.activityId,
        removed['actividad_id'],
      );
      expect(
        flow.budget.simulationContentRevision,
        same(original.contentRevision),
      );
      expect(find.text('Demostración local'), findsNothing);
      flow.router.go('/itinerarios');
      await tester.pumpAndSettle();
      final selected = flow.itineraries.selected!;
      expect(selected.id, ownItineraryId);
      expect(selected.contentRevision, same(original.contentRevision));
      expect(selected.budget, 1000);
      expect(selected.estimatedCost, 150);
      expect(selected.originalActivities, same(original.originalActivities));
      expect(selected.originalActivities.map((activity) => activity.cost), [
        90,
        60,
      ]);
    },
  );

  testWidgets(
    'presupuesto cero conserva advertencias, protegidas y transporte excluido',
    (tester) async {
      final flow = await mount(tester);
      await prepare(tester, flow, amount: '0');
      await submit(tester);
      expect(flow.budget.simulationStatus, BudgetSimulationStatus.warning);
      expect(find.text('Resultado por encima del presupuesto'), findsOneWidget);
      expect(find.text('Transporte no incluido.'), findsOneWidget);
      expect(find.textContaining('no alcanza para conservar'), findsOneWidget);
      expect(flow.budget.simulation!.maximumBudget, 0);
    },
  );

  testWidgets(
    'importe inválido deshabilita y editar descarta resultado anterior',
    (tester) async {
      final flow = await mount(tester);
      await prepare(tester, flow);
      await submit(tester);
      await tester.ensureVisible(find.byType(TextFormField));
      await tester.enterText(find.byType(TextFormField), '-1');
      await tester.pumpAndSettle();
      expect(enabled(tester), isFalse);
      expect(flow.budget.simulation, isNull);
      expect(find.byKey(const Key('simulation-result')), findsNothing);
      expect(flow.requests.length, 1);
      await tester.enterText(find.byType(TextFormField), '50');
      await tester.pumpAndSettle();
      expect(enabled(tester), isTrue);
    },
  );

  for (final status in [400, 403, 404, 405, 422, 500]) {
    testWidgets('HTTP $status muestra error seguro sin cerrar sesión', (
      tester,
    ) async {
      final flow = await mount(
        tester,
        handler: (_) async =>
            _json({'error': 'test-only-sensitive-server-detail'}, status),
      );
      await prepare(tester, flow);
      await submit(tester);
      expect(flow.budget.simulationStatus, BudgetSimulationStatus.error);
      expect(find.byKey(const Key('simulation-error')), findsOneWidget);
      expect(find.textContaining('test-only-sensitive'), findsNothing);
      expect(flow.auth.status, AuthStatus.authenticated);
      expect(flow.authService.logoutCalls, 0);
      expect(flow.authService.refreshCalls, 0);
      expect(flow.requests.length, 1);
    });
  }

  testWidgets('401 renueva una vez y reintenta con JWT nuevo', (tester) async {
    var calls = 0;
    final flow = await mount(
      tester,
      handler: (r) async =>
          ++calls == 1 ? _json({'error': 'rejected'}, 401) : _simulation(r),
    );
    flow.authService.refresh = () async => 'test-only-renewed-token';
    await prepare(tester, flow);
    await submit(tester);
    expect(flow.authService.refreshCalls, 1);
    expect(flow.requests.length, 2);
    expect(
      flow.requests.last.headers['Authorization'],
      'Bearer test-only-renewed-token',
    );
    expect(flow.budget.simulationStatus, BudgetSimulationStatus.success);
  });

  testWidgets(
    '401 repetido no produce bucle ni borra sesión aún válida en Auth',
    (tester) async {
      final flow = await mount(tester, handler: (_) async => _json({}, 401));
      await prepare(tester, flow);
      await submit(tester);
      expect(flow.requests.length, 2);
      expect(flow.authService.refreshCalls, 1);
      expect(flow.auth.status, AuthStatus.authenticated);
      expect(flow.authService.logoutCalls, 0);
      expect(flow.budget.simulationStatus, BudgetSimulationStatus.error);
    },
  );

  testWidgets(
    '401 con refresh inválido limpia contexto y deshabilita simulación',
    (tester) async {
      final flow = await mount(tester, handler: (_) async => _json({}, 401));
      flow.authService.refresh = () async =>
          throw const AuthServiceException(AuthFailure.session);
      await prepare(tester, flow);
      await submit(tester);
      expect(flow.auth.status, AuthStatus.error);
      expect(flow.budget.selectedItineraryId, isNull);
      expect(flow.budget.simulation, isNull);
      expect(enabled(tester), isFalse);
      expect(flow.requests.length, 1);
    },
  );

  testWidgets(
    'fallo temporal de red durante refresh no borra sesión ni selección',
    (tester) async {
      final flow = await mount(tester, handler: (_) async => _json({}, 401));
      flow.authService.refresh = () async =>
          throw const AuthServiceException(AuthFailure.network);
      await prepare(tester, flow);
      await submit(tester);
      expect(flow.auth.status, AuthStatus.authenticated);
      expect(flow.auth.profile?.id, testProfileId);
      expect(flow.budget.selectedItineraryId, ownItineraryId);
      expect(flow.authService.logoutCalls, 0);
      expect(flow.budget.simulationError, contains('conexión'));
      expect(flow.requests.length, 1);
    },
  );

  testWidgets('fallo de red al obtener token no inicia POST ni pierde sesión', (
    tester,
  ) async {
    final flow = await mount(tester);
    await prepare(tester, flow);
    flow.authService.token = () async =>
        throw const AuthServiceException(AuthFailure.network);
    await submit(tester);
    expect(flow.requests, isEmpty);
    expect(flow.auth.status, AuthStatus.authenticated);
    expect(flow.budget.selectedItineraryId, ownItineraryId);
    expect(flow.budget.simulationError, contains('conexión'));
  });

  testWidgets('red y respuesta no JSON tienen error sin mostrar detalles', (
    tester,
  ) async {
    var calls = 0;
    final flow = await mount(
      tester,
      handler: (_) async {
        if (++calls == 1) throw http.ClientException('test-only-secret');
        return http.Response('<html>test-only-secret</html>', 200);
      },
    );
    await prepare(tester, flow);
    await submit(tester);
    await submit(tester);
    expect(flow.requests.length, 2);
    expect(flow.budget.simulationStatus, BudgetSimulationStatus.error);
    expect(find.textContaining('test-only-secret'), findsNothing);
    expect(flow.auth.status, AuthStatus.authenticated);
  });

  testWidgets('timeout preserva sesión y permite reintentar', (tester) async {
    final pending = Completer<http.Response>();
    final flow = await mount(
      tester,
      timeout: const Duration(milliseconds: 30),
      handler: (_) => pending.future,
    );
    await prepare(tester, flow);
    await submit(tester, settle: false);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpAndSettle();
    expect(flow.budget.simulationError, contains('tiempo de espera'));
    expect(flow.auth.status, AuthStatus.authenticated);
    expect(enabled(tester), isTrue);
    pending.complete(_json({}));
  });

  testWidgets('loading evita duplicados sin bloquear edición y descarte', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final flow = await mount(tester, handler: (_) => pending.future);
    await prepare(tester, flow);
    await submit(tester, settle: false);
    expect(enabled(tester), isFalse);
    expect(find.text('Calculando simulación...'), findsOneWidget);
    await flow.budget.requestSimulation();
    expect(flow.requests.length, 1);
    await tester.ensureVisible(find.text('Descartar simulación'));
    await tester.tap(find.text('Descartar simulación'));
    await tester.pumpAndSettle();
    pending.complete(_simulation(flow.requests.single));
    await tester.pumpAndSettle();
    expect(flow.budget.simulation, isNull);
    expect(flow.budget.simulationStatus, BudgetSimulationStatus.discarded);
    expect(enabled(tester), isTrue);
  });

  for (final change in ['logout', 'account', 'itinerary', 'budget']) {
    testWidgets('$change durante POST invalida resultado atrasado', (
      tester,
    ) async {
      final pending = Completer<http.Response>();
      final flow = await mount(tester, handler: (_) => pending.future);
      await prepare(tester, flow);
      await submit(tester, settle: false);
      switch (change) {
        case 'logout':
          await flow.auth.signOut();
        case 'account':
          flow.authService.emit(const AuthUser(id: otherAuthId));
        case 'itinerary':
          flow.itineraries.selectItinerary(secondItineraryId);
        case 'budget':
          await tester.ensureVisible(find.byType(TextFormField));
          await tester.enterText(find.byType(TextFormField), '50');
      }
      await tester.pumpAndSettle();
      pending.complete(_simulation(flow.requests.single));
      await tester.pumpAndSettle();
      expect(flow.budget.simulation, isNull);
      expect(find.byKey(const Key('simulation-result')), findsNothing);
      if (change == 'logout' || change == 'account') {
        expect(flow.budget.selectedItineraryId, isNull);
        expect(enabled(tester), isFalse);
      }
      expect(flow.budget.activities.length, 3);
    });
  }

  testWidgets(
    'respuesta antigua no reemplaza simulación nueva tras cambiar presupuesto',
    (tester) async {
      final old = Completer<http.Response>();
      var calls = 0;
      final flow = await mount(
        tester,
        handler: (r) async => ++calls == 1 ? old.future : _simulation(r),
      );
      await prepare(tester, flow);
      await submit(tester, settle: false);
      await tester.ensureVisible(find.byType(TextFormField));
      await tester.enterText(find.byType(TextFormField), '50');
      await tester.pumpAndSettle();
      await submit(tester);
      old.complete(_simulation(flow.requests.first));
      await tester.pumpAndSettle();
      expect(flow.budget.simulation!.maximumBudget, 50);
      expect(flow.budget.simulationStatus, BudgetSimulationStatus.warning);
    },
  );

  testWidgets('401 atrasado de una sesión cerrada no renueva otra sesión', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final flow = await mount(tester, handler: (_) => pending.future);
    await prepare(tester, flow);
    await submit(tester, settle: false);
    await flow.auth.signOut();
    await tester.pumpAndSettle();
    pending.complete(_json({}, 401));
    await tester.pumpAndSettle();
    expect(flow.authService.refreshCalls, 0);
    expect(flow.requests.length, 1);
    expect(flow.budget.simulation, isNull);
  });

  testWidgets('logout durante refresh impide reintentar con token atrasado', (
    tester,
  ) async {
    final pending = Completer<String?>();
    final flow = await mount(tester, handler: (_) async => _json({}, 401));
    flow.authService.refresh = () => pending.future;
    await prepare(tester, flow);
    await submit(tester, settle: false);
    expect(flow.authService.refreshCalls, 1);
    await flow.auth.signOut();
    await tester.pumpAndSettle();
    pending.complete('test-only-late-refreshed-token');
    await tester.pumpAndSettle();
    expect(flow.requests.length, 1);
    expect(flow.budget.selectedItineraryId, isNull);
    expect(flow.budget.simulation, isNull);
  });

  testWidgets('cambio de itinerario conserva solo el resultado nuevo', (
    tester,
  ) async {
    final old = Completer<http.Response>();
    var calls = 0;
    final flow = await mount(
      tester,
      handler: (r) async => ++calls == 1 ? old.future : _simulation(r),
    );
    await prepare(tester, flow);
    await submit(tester, settle: false);
    flow.itineraries.selectItinerary(secondItineraryId);
    await tester.pumpAndSettle();
    await submit(tester);
    old.complete(_simulation(flow.requests.first));
    await tester.pumpAndSettle();
    expect(flow.budget.simulation!.itineraryId, secondItineraryId);
    expect(
      flow.requests.last.headers['Authorization'],
      'Bearer test-only-access-token',
    );
  });

  testWidgets('no usa ID insertado manualmente fuera de la selección propia', (
    tester,
  ) async {
    final flow = await mount(tester);
    await prepare(tester, flow, select: false);
    flow.budget.updateBudget('100');
    flow.budget.selectItinerary(ownItineraryId);
    await flow.budget.requestSimulation();
    await tester.pumpAndSettle();
    expect(flow.requests, isEmpty);
    expect(flow.budget.simulation, isNull);
  });

  testWidgets(
    'navegación mantiene presupuesto y overscroll Android sin persistir resultados',
    (tester) async {
      final flow = await mount(tester);
      await prepare(tester, flow, amount: '80.25');
      await submit(tester);
      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
      expect(find.byType(GlowingOverscrollIndicator), findsNothing);
      flow.router.go('/inicio');
      await tester.pumpAndSettle();
      flow.router.go('/presupuesto');
      await tester.pumpAndSettle();
      expect(flow.budget.budgetCents, 8025);
      expect(
        flow.budget.simulation,
        isNotNull,
      ); // Memoria de la sesión, sin escritura.
      expect(find.text('Demostración local'), findsOneWidget);
      expect(find.textContaining('Cambios guardados'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'flujo autenticado con alternativas comerciales conserva intacto el itinerario original',
    (tester) async {
      final reply = simulationWithSubstitutionsFixture(
        budget: 100,
        suggestedCost: 0,
        itineraryId: ownItineraryId,
      )
        ..['costo_original'] = 150
        ..['costo_ajustado'] = 90
        ..['ahorro'] = 60;
      final kept = (reply['actividades_conservadas'] as List).single as Map;
      final removed = (reply['actividades_retiradas'] as List).single as Map;
      kept['costo_estimado'] = 90;
      removed['costo_estimado'] = 60;

      final flow = await mount(
        tester,
        itinerary: itineraryFixture()
          ..['presupuesto'] = 1000
          ..['itinerario_generado'] = {
            'costo_total_estimado': 150,
            'dias': [
              {
                'dia': 1,
                'actividades': [kept, removed],
              },
            ],
          },
        handler: (_) async => _json(reply),
      );
      await prepare(tester, flow, amount: '500');
      final original = flow.itineraries.selected!;
      flow.router.go('/presupuesto?viaje=$ownItineraryId');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '100');
      await tester.pumpAndSettle();
      await submit(tester);

      expect(jsonDecode(flow.requests.single.body), {
        'itinerario_id': ownItineraryId,
        'presupuesto_maximo': 100,
        'permitir_sustituciones': true,
      });
      expect(
        tester.widget<Text>(find.byKey(const Key('simulation-original'))).data,
        r'$150.00',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('simulation-adjusted'))).data,
        r'$90.00',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('simulation-savings'))).data,
        r'$60.00',
      );
      expect(find.byKey(const Key('simulation-composition')), findsOneWidget);
      expect(find.text('Galería creativa'), findsOneWidget);
      expect(
        find.byKey(const Key('suggested-replaces-sugerencia-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('removed-replaced-by-dia-1-actividad-2')),
        findsOneWidget,
      );

      flow.router.go('/itinerarios');
      await tester.pumpAndSettle();
      final selected = flow.itineraries.selected!;
      expect(selected.id, ownItineraryId);
      expect(selected.contentRevision, same(original.contentRevision));
      expect(selected.budget, 1000);
      expect(selected.estimatedCost, 150);
      expect(selected.originalActivities, same(original.originalActivities));
      expect(selected.originalActivities.map((a) => a.name), [
        'Actividad protegida de ejemplo',
        'Actividad opcional de ejemplo',
      ]);
      expect(selected.originalActivities.map((a) => a.cost), [90, 60]);
    },
  );
}
