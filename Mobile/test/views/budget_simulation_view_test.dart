import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/services/budget_optimizer_service.dart';
import 'package:viex/views/budget_view.dart';

import '../fixtures/budget_simulation_fixture.dart';

void main() {
  BudgetController create(
    Future<http.Response> Function(http.Request) handler,
  ) {
    final client = MockClient(handler);
    addTearDown(client.close);
    final service = BudgetOptimizerService(client: client);
    addTearDown(service.close);
    final controller = BudgetController(
      optimizerService: service,
      accessTokenProvider: () async => 'widget-test-not-a-session',
    );
    addTearDown(controller.dispose);
    controller.selectItinerary(testItineraryId);
    return controller;
  }

  http.Response response(Map<String, dynamic> body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<void> mount(WidgetTester tester, BudgetController controller) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: BudgetView(controller: controller)),
    );
  }

  Future<void> submit(WidgetTester tester, {String budget = '100'}) async {
    final input = find.byType(TextFormField);
    await tester.ensureVisible(input);
    await tester.enterText(input, budget);
    final button = find.byKey(const Key('request-simulation'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }

  String value(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  testWidgets('modo local sin credenciales no inventa resultados remotos', (
    tester,
  ) async {
    final controller = BudgetController();
    addTearDown(controller.dispose);
    await mount(tester, controller);
    await submit(tester);
    expect(find.byKey(const Key('simulation-result')), findsNothing);
    expect(
      find.textContaining('La simulación remota requiere'),
      findsOneWidget,
    );
    expect(value(tester, 'budget-total'), r'$55.00 MXN');
    expect(controller.activities.length, 3);
  });

  testWidgets(
    'muestra carga, desactiva duplicados y presenta costos separados',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final controller = create((request) {
        calls++;
        expect(request.method, 'POST');
        expect(request.url.path, '/functions/v1/optimizar-presupuesto');
        return pending.future;
      });
      await mount(tester, controller);
      await submit(tester);
      expect(find.text('Calculando simulación...'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('request-simulation')))
            .onPressed,
        isNull,
      );
      await controller.requestSimulation();
      expect(calls, 1);
      pending.complete(response(simulationFixture()));
      await tester.pumpAndSettle();
      expect(value(tester, 'simulation-original'), r'$130.00');
      expect(value(tester, 'simulation-adjusted'), r'$80.00');
      expect(value(tester, 'simulation-savings'), r'$50.00');
      expect(value(tester, 'simulation-budget'), r'$100.00');
      expect(value(tester, 'budget-total'), r'$55.00 MXN');
      expect(find.text('Resultado dentro del presupuesto'), findsOneWidget);
      expect(find.text('Transporte no incluido.'), findsOneWidget);
      expect(find.text('Actividad protegida de ejemplo'), findsOneWidget);
      expect(find.text('Protegida'), findsOneWidget);
      expect(find.text('Actividad opcional de ejemplo'), findsOneWidget);
      expect(
        find.textContaining('Motivo: Actividad opcional retirada'),
        findsOneWidget,
      );
      expect(find.text('Sin actividades sugeridas.'), findsOneWidget);
      expect(
        find.textContaining('Solo simulación: no modifica ni guarda'),
        findsOneWidget,
      );
      expect(find.text('Cambios guardados'), findsNothing);
      expect(find.text('Itinerario actualizado'), findsNothing);
      await tester.ensureVisible(find.text('Descartar simulación'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('presenta presupuesto cero y advertencias', (tester) async {
    final controller = create(
      (_) async => response(simulationFixture(budget: 0)),
    );
    await mount(tester, controller);
    await submit(tester, budget: '0');
    await tester.pumpAndSettle();
    expect(value(tester, 'simulation-budget'), r'$0.00');
    expect(find.text('Resultado por encima del presupuesto'), findsOneWidget);
    expect(find.text('Advertencias del Backend'), findsOneWidget);
    expect(find.textContaining('no alcanza para conservar'), findsOneWidget);
  });

  testWidgets('presenta explícitamente las tres listas vacías', (tester) async {
    final json = simulationFixture()
      ..['actividades_conservadas'] = []
      ..['actividades_retiradas'] = []
      ..['costo_original'] = 0
      ..['costo_ajustado'] = 0
      ..['ahorro'] = 0;
    final controller = create((_) async => response(json));
    await mount(tester, controller);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(find.text('Sin actividades conservadas.'), findsOneWidget);
    expect(find.text('Sin actividades retiradas.'), findsOneWidget);
    expect(find.text('Sin actividades sugeridas.'), findsOneWidget);
  });

  testWidgets(
    'puede presentar actividades sugeridas si el contrato las contiene',
    (tester) async {
      final json = simulationFixture()
        ..['actividades_sugeridas'] = [
          suggestedActivityFixture(
            activityId: 'sugerencia-prueba',
            name: 'Sugerencia de prueba',
            estimatedCost: 0,
          ),
        ];
      final controller = create((_) async => response(json));
      await mount(tester, controller);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(find.text('Sugerencia de prueba'), findsOneWidget);
      expect(
        find.byKey(const Key('suggested-replaces-sugerencia-prueba')),
        findsOneWidget,
      );
      expect(find.textContaining('Gratuita'), findsOneWidget);
      expect(find.text('Sin actividades sugeridas.'), findsNothing);
    },
  );

  testWidgets('muestra error HTTP y conserva el prototipo local', (
    tester,
  ) async {
    final controller = create(
      (_) async => http.Response('{"error":"fallo"}', 500),
    );
    await mount(tester, controller);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('simulation-error')), findsOneWidget);
    expect(
      find.text('El servidor no pudo calcular la simulación.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('simulation-result')), findsNothing);
    expect(value(tester, 'budget-total'), r'$55.00 MXN');
  });

  testWidgets('permite reintentar un error de red sin inventar resultados', (
    tester,
  ) async {
    var calls = 0;
    final controller = create((_) async {
      if (++calls == 1) throw http.ClientException('fallo de prueba');
      return response(simulationFixture());
    });
    await mount(tester, controller);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo conectar con el servicio de presupuesto.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('simulation-result')), findsNothing);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('simulation-error')), findsNothing);
    expect(find.byKey(const Key('simulation-result')), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('descartar durante carga impide que reaparezca la respuesta', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final controller = create((_) => pending.future);
    await mount(tester, controller);
    await submit(tester);
    final discard = find.text('Descartar simulación');
    await tester.ensureVisible(discard);
    await tester.tap(discard);
    pending.complete(response(simulationFixture()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('simulation-result')), findsNothing);
    expect(find.byKey(const Key('simulation-discarded')), findsOneWidget);
    expect(controller.simulation, isNull);
  });

  testWidgets('descarta resultados al editar el importe sin aplicarlo aún', (
    tester,
  ) async {
    final controller = create((_) async => response(simulationFixture()));
    await mount(tester, controller);
    await submit(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('simulation-result')), findsOneWidget);
    await tester.ensureVisible(find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), '200');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('simulation-result')), findsNothing);
    expect(find.byKey(const Key('simulation-discarded')), findsOneWidget);
    expect(controller.budgetCents, 10000);
  });

  testWidgets('descartar simulación no guarda ni modifica actividades', (
    tester,
  ) async {
    var calls = 0;
    final controller = create((_) async {
      calls++;
      return response(simulationFixture());
    });
    await mount(tester, controller);
    await submit(tester);
    await tester.pumpAndSettle();
    final discard = find.text('Descartar simulación');
    await tester.ensureVisible(discard);
    await tester.tap(discard);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('simulation-result')), findsNothing);
    expect(find.byKey(const Key('simulation-discarded')), findsOneWidget);
    expect(calls, 1);
    expect(controller.activities.length, 3);
    expect(controller.budgetCents, 10000);
  });

  testWidgets(
    'diferencia conservadas, retiradas y sugeridas con sustitución y soporta texto al 150%',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = create(
        (_) async => response(
          simulationWithSubstitutionsFixture(budget: 90, suggestedCost: 20),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: BudgetView(controller: controller),
          ),
        ),
      );
      await submit(tester, budget: '90');
      await tester.pumpAndSettle();

      expect(value(tester, 'simulation-original'), r'$130.00');
      expect(value(tester, 'simulation-adjusted'), r'$100.00');
      expect(value(tester, 'simulation-savings'), r'$30.00');
      expect(find.byKey(const Key('simulation-composition')), findsOneWidget);
      expect(
        find.text('Resultado por encima del presupuesto'),
        findsOneWidget,
      );
      expect(
        find.textContaining('El presupuesto no alcanza aun aplicando alternativas.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('removed-replaced-by-dia-1-actividad-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('suggested-replaces-sugerencia-1')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sustituye a: Actividad opcional de ejemplo'),
        findsOneWidget,
      );
      expect(find.text('Día 1 · Cultura'), findsOneWidget);
      expect(
        find.textContaining('Taller Luz del Desierto'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
