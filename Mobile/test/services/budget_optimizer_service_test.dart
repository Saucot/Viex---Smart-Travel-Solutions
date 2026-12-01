import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/models/budget_simulation.dart';
import 'package:viex/services/budget_optimizer_service.dart';
import 'package:viex/services/supabase_auth_config.dart';

import '../fixtures/auth_fixture.dart';

import '../fixtures/budget_simulation_fixture.dart';

// Marcador de prueba, deliberadamente no es un JWT ni una sesión real.
const _testToken = 'not-a-session-test-only';

void main() {
  test('gateway recibe apikey pública separada del JWT de usuario', () async {
    final mock = MockClient((r) async {
      expect(r.headers['apikey'], 'sb_publishable_test-only');
      expect(r.headers['Authorization'], 'Bearer $_testToken');
      return _jsonResponse(simulationFixture(), 200);
    });
    addTearDown(mock.close);
    final service = BudgetOptimizerService.forProject(
      SupabaseAuthConfig(
        url: BudgetOptimizerService.endpoint.origin,
        publicKey: 'sb_publishable_test-only',
      ),
      client: mock,
    )!;
    await service.simulate(
      itineraryId: testItineraryId,
      budgetCents: 10000,
      accessToken: _testToken,
    );
  });

  test(
    'no construye integración para proyecto diferente ni configuración ausente',
    () {
      for (final config in [
        const SupabaseAuthConfig(url: '', publicKey: ''),
        const SupabaseAuthConfig(
          url: 'https://another.supabase.co',
          publicKey: 'sb_publishable_test-only',
        ),
      ]) {
        expect(BudgetOptimizerService.forProject(config), isNull);
      }
    },
  );

  test('apikey privada o JWT de sesión no se aceptan como clave pública', () {
    for (final key in [
      'sb_secret_test-only',
      unsignedTestJwt(role: 'service_role'),
      unsignedTestJwt(),
    ]) {
      expect(
        () => BudgetOptimizerService(publicApiKey: key),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.toString(),
            'sin secretos',
            isNot(contains(key)),
          ),
        ),
      );
    }
  });

  test(
    'gateway admite anon pública legacy sin reemplazar Authorization',
    () async {
      final anon = unsignedTestJwt(role: 'anon');
      final mock = MockClient((r) async {
        expect(r.headers['apikey'], anon);
        expect(r.headers['Authorization'], 'Bearer $_testToken');
        return _jsonResponse(simulationFixture(), 200);
      });
      addTearDown(mock.close);
      final service = BudgetOptimizerService(publicApiKey: anon, client: mock);
      await service.simulate(
        itineraryId: testItineraryId,
        budgetCents: 10000,
        accessToken: _testToken,
      );
    },
  );
  BudgetOptimizerService serviceWith(
    Future<http.Response> Function(http.Request) handler, {
    Duration timeout = const Duration(seconds: 20),
  }) {
    final client = MockClient(handler);
    addTearDown(client.close);
    final service = BudgetOptimizerService(client: client, timeout: timeout);
    addTearDown(service.close);
    return service;
  }

  Future<BudgetSimulation> simulate(
    BudgetOptimizerService service, {
    String itineraryId = testItineraryId,
    int cents = 10000,
    String token = _testToken,
  }) => service.simulate(
    itineraryId: itineraryId,
    budgetCents: cents,
    accessToken: token,
  );

  TypeMatcher<BudgetOptimizerException> failure(
    BudgetOptimizerFailure kind, {
    int? status,
  }) => isA<BudgetOptimizerException>()
      .having((error) => error.kind, 'tipo', kind)
      .having((error) => error.statusCode, 'HTTP', status);

  test(
    'POST a la URL confirmada, Bearer recibido y JSON sin campos extra',
    () async {
      final service = serviceWith((request) async {
        expect(
          request.url.toString(),
          'https://wcbocccvuwlqfhldnbzm.supabase.co/functions/v1/optimizar-presupuesto',
        );
        expect(request.method, 'POST');
        expect(request.headers['Authorization'], 'Bearer $_testToken');
        expect(request.headers['Content-Type'], startsWith('application/json'));
        expect(jsonDecode(request.body), {
          'itinerario_id': testItineraryId,
          'presupuesto_maximo': 100.0,
          'permitir_sustituciones': true,
        });
        return _jsonResponse(simulationFixture(), 200);
      });
      final result = await simulate(service);
      expect(result.itineraryId, testItineraryId);
      expect(result.keptActivities.single.protected, isTrue);
      expect(result.removedActivities.single.reason, contains('retirada'));
      expect(result.message, startsWith('Simulación'));
    },
  );

  test(
    'deserializa alternativas comerciales enviando permitir_sustituciones: true',
    () async {
      final service = serviceWith((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['permitir_sustituciones'], isTrue);
        return _jsonResponse(
          simulationWithSubstitutionsFixture(suggestedCost: 0),
          200,
        );
      });
      final result = await simulate(service);
      expect(result.suggestedActivities, hasLength(1));
      expect(result.suggestedActivities.single.isFree, isTrue);
      expect(
        result.suggestedActivities.single.replacesActivityId,
        'dia-1-actividad-2',
      );
    },
  );

  final monetaryCases = <int, num>{
    0: 0,
    1: 0.01,
    99: 0.99,
    100: 1,
    12345: 123.45,
    10105: 101.05,
  };
  for (final entry in monetaryCases.entries) {
    final cents = entry.key;
    final expectedUnits = entry.value;
    test('convierte $cents centavos a unidades monetarias', () async {
      final service = serviceWith((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['presupuesto_maximo'], expectedUnits);
        expect(body['presupuesto_maximo'], isA<num>());
        return _jsonResponse(simulationFixture(budget: expectedUnits), 200);
      });
      expect(
        (await simulate(service, cents: cents)).maximumBudget,
        expectedUnits,
      );
    });
  }

  for (final status in [400, 401, 403, 404, 405, 422, 500, 503]) {
    test('conserva código y error JSON para HTTP $status', () async {
      final service = serviceWith(
        (_) async =>
            _jsonResponse({'error': 'Error de prueba $status'}, status),
      );
      await expectLater(
        simulate(service),
        throwsA(
          failure(BudgetOptimizerFailure.http, status: status)
              .having(
                (error) => error.backendMessage,
                'detalle',
                'Error de prueba $status',
              )
              .having((error) => error.message, 'mensaje', isNotEmpty),
        ),
      );
    });
  }

  test('un error HTTP con HTML no se confunde con fallo de red', () async {
    final service = serviceWith(
      (_) async => http.Response('<html>Gateway</html>', 500),
    );
    await expectLater(
      simulate(service),
      throwsA(
        failure(
          BudgetOptimizerFailure.http,
          status: 500,
        ).having((error) => error.backendMessage, 'detalle', isNull),
      ),
    );
  });

  test('tolera cuerpo de error JSON sin error de texto', () async {
    final service = serviceWith(
      (_) async => http.Response('{"error":42}', 400),
    );
    await expectLater(
      simulate(service),
      throwsA(
        failure(
          BudgetOptimizerFailure.http,
          status: 400,
        ).having((error) => error.backendMessage, 'detalle', isNull),
      ),
    );
  });

  for (final body in ['<html>No JSON</html>', '', '{', '[]', 'null', '{}']) {
    test('rechaza respuesta exitosa inválida: $body', () async {
      final service = serviceWith((_) async => http.Response(body, 200));
      await expectLater(
        simulate(service),
        throwsA(failure(BudgetOptimizerFailure.invalidResponse, status: 200)),
      );
    });
  }

  test('rechaza bytes UTF-8 inválidos', () async {
    final service = serviceWith((_) async => http.Response.bytes([255], 200));
    await expectLater(
      simulate(service),
      throwsA(failure(BudgetOptimizerFailure.invalidResponse, status: 200)),
    );
  });

  test('rechaza respuesta de otro itinerario', () async {
    final json = simulationFixture()
      ..['itinerario_id'] = '22222222-2222-4222-8222-222222222222';
    final service = serviceWith((_) async => _jsonResponse(json, 200));
    await expectLater(
      simulate(service),
      throwsA(failure(BudgetOptimizerFailure.invalidResponse, status: 200)),
    );
  });

  test('maneja errores de red sin exponer la excepción original', () async {
    final service = serviceWith(
      (_) async => throw http.ClientException(_testToken),
    );
    await expectLater(
      simulate(service),
      throwsA(
        failure(BudgetOptimizerFailure.network).having(
          (error) => error.toString(),
          'sin token',
          isNot(contains(_testToken)),
        ),
      ),
    );
  });

  test('aplica timeout a una petición que nunca responde', () async {
    final pending = Completer<http.Response>();
    final service = serviceWith(
      (_) => pending.future,
      timeout: const Duration(milliseconds: 10),
    );
    await expectLater(
      simulate(service),
      throwsA(failure(BudgetOptimizerFailure.timeout)),
    );
    pending.complete(_jsonResponse(simulationFixture(), 200));
  });

  test('no invoca HTTP con UUID, importe o token inválidos', () async {
    var calls = 0;
    final service = serviceWith((_) async {
      calls++;
      return _jsonResponse(simulationFixture(), 200);
    });
    for (final id in [
      '',
      'no-uuid',
      '11111111-1111-9111-8111-111111111111',
      '$testItineraryId\n',
    ]) {
      await expectLater(
        simulate(service, itineraryId: id),
        throwsArgumentError,
      );
    }
    await expectLater(simulate(service, cents: -1), throwsArgumentError);
    for (final token in ['', ' ', 'Bearer otro', 'cabecera\r\ninyectada']) {
      await expectLater(simulate(service, token: token), throwsArgumentError);
    }
    expect(calls, 0);
  });

  test('no reutiliza el token recibido en otra petición', () async {
    final received = <String?>[];
    final service = serviceWith((request) async {
      received.add(request.headers['Authorization']);
      return _jsonResponse(simulationFixture(), 200);
    });
    await simulate(service);
    await simulate(service, token: 'another-test-marker');
    expect(received, ['Bearer $_testToken', 'Bearer another-test-marker']);
  });

  test('toString no incluye el detalle de error del servidor', () async {
    final service = serviceWith(
      (_) async => _jsonResponse({'error': _testToken}, 500),
    );
    await expectLater(
      simulate(service),
      throwsA(
        failure(BudgetOptimizerFailure.http, status: 500).having(
          (error) => error.toString(),
          'sin detalle sensible',
          isNot(contains(_testToken)),
        ),
      ),
    );
  });

  test('cerrar el servicio no cierra un cliente que pertenece al llamador', () {
    final client = _TrackingClient();
    addTearDown(client.close);
    final service = BudgetOptimizerService(client: client);
    service.close();
    expect(client.closed, isFalse);
  });

  test('rechaza timeout no positivo', () {
    final client = _TrackingClient();
    addTearDown(client.close);
    expect(
      () => BudgetOptimizerService(client: client, timeout: Duration.zero),
      throwsArgumentError,
    );
  });
}

http.Response _jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

class _TrackingClient extends MockClient {
  _TrackingClient() : super((_) async => http.Response('{}', 200));
  bool closed = false;

  @override
  void close() {
    closed = true;
    super.close();
  }
}
