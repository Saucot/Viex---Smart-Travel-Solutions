import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/models/coupon_validation.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/coupon_qr_service.dart';
import 'package:viex/services/supabase_auth_config.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';

const _config = SupabaseAuthConfig(
  url: 'https://coupon-tests.invalid',
  publicKey: 'sb_publishable_test-only',
);
const _code = 'coupon-code-test-only';

void main() {
  late FakeAuthService auth;
  late List<http.Request> requests;

  setUp(() {
    auth = FakeAuthService()..user = testAuthUser;
    requests = [];
    addTearDown(auth.close);
  });

  CouponQrService serviceWith(
    Future<http.Response> Function(http.Request) handler, {
    Duration timeout = const Duration(seconds: 20),
  }) {
    final client = MockClient((request) {
      requests.add(request);
      return handler(request);
    });
    final service = CouponQrService(
      config: _config,
      authService: auth,
      client: client,
      timeout: timeout,
    );
    addTearDown(service.close);
    addTearDown(client.close);
    return service;
  }

  TypeMatcher<CouponQrException> failure(CouponQrFailure kind, {int? status}) =>
      isA<CouponQrException>()
          .having((e) => e.kind, 'tipo', kind)
          .having((e) => e.statusCode, 'HTTP', status);

  test('envía POST, clave pública, token vigente y solo codigo_qr', () async {
    var tokenCalls = 0;
    auth.token = () async {
      tokenCalls++;
      return 'fresh-session-test-only';
    };
    final service = serviceWith((request) async {
      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        'https://coupon-tests.invalid/functions/v1/validar-cupon-qr',
      );
      expect(request.headers['apikey'], _config.publicKey);
      expect(
        request.headers['Authorization'],
        'Bearer fresh-session-test-only',
      );
      expect(request.headers['Content-Type'], 'application/json');
      expect(jsonDecode(request.body), {'codigo_qr': _code});
      return response({'estado': 'valido', 'titulo': 'Cupón de prueba'});
    });
    final result = await service.validate(code: '  $_code  ');
    expect(result.isValid, isTrue);
    expect(result.title, 'Cupón de prueba');
    expect(tokenCalls, 1);
    expect(auth.events.hasListener, isFalse);
  });

  // Entradas literales del contrato de Cardiel, independientes del enum probado.
  const contractStates = {
    'valido': CouponValidationStatus.valid,
    'invalido': CouponValidationStatus.invalid,
    'expirado': CouponValidationStatus.expired,
    'inactivo': CouponValidationStatus.inactive,
    'ya_utilizado': CouponValidationStatus.alreadyUsed,
  };
  for (final entry in contractStates.entries) {
    test(
      'HTTP 200 conserva estado ${entry.key} sin exigir metadatos',
      () async {
        final service = serviceWith(
          (_) async => response({'estado': entry.key}),
        );
        final result = await service.validate(code: _code);
        expect(result.status, entry.value);
        expect(result.isValid, entry.key == 'valido');
      },
    );
  }

  test('sin sesión no obtiene token ni invoca HTTP', () async {
    auth.user = null;
    auth.token = () async => throw StateError('No debe solicitar token');
    final service = serviceWith((_) async => response({'estado': 'valido'}));
    await expectLater(
      service.validate(code: _code),
      throwsA(failure(CouponQrFailure.session)),
    );
    expect(requests, isEmpty);
  });

  for (final token in [null, '', ' ', 'Bearer otro', 'header\r\ninvalid']) {
    test('token no disponible o inválido impide HTTP: $token', () async {
      auth.token = () async => token;
      final service = serviceWith((_) async => response({'estado': 'valido'}));
      await expectLater(
        service.validate(code: _code),
        throwsA(failure(CouponQrFailure.session)),
      );
      expect(requests, isEmpty);
      expect(auth.events.hasListener, isFalse);
    });
  }

  for (final kind in [AuthFailure.session, AuthFailure.network]) {
    test(
      'error Auth ${kind.name} se convierte a un error técnico seguro',
      () async {
        auth.token = () async => throw AuthServiceException(kind);
        final service = serviceWith(
          (_) async => response({'estado': 'valido'}),
        );
        await expectLater(
          service.validate(code: _code),
          throwsA(
            failure(
              kind == AuthFailure.network
                  ? CouponQrFailure.network
                  : CouponQrFailure.session,
            ),
          ),
        );
        expect(requests, isEmpty);
      },
    );
  }

  for (final status in [400, 401, 403, 405, 429, 500, 502]) {
    test('HTTP $status no depende de un contrato de errores JSON', () async {
      for (final body in [
        'private-test-marker',
        '<html>Error</html>',
        '{"otra_forma":42}',
      ]) {
        final service = serviceWith((_) async => http.Response(body, status));
        await expectLater(
          service.validate(code: _code),
          throwsA(
            failure(CouponQrFailure.http, status: status).having(
              (e) => e.toString(),
              'sin cuerpo',
              isNot(contains('private-test-marker')),
            ),
          ),
        );
      }
    });
  }

  for (final body in [
    '{',
    '',
    '[]',
    'null',
    '{}',
    '{"estado":"desconocido"}',
    '{"estado":"desactivado"}',
    '{"estado":"valido","titulo":42}',
  ]) {
    test('rechaza respuesta 200 malformada: $body', () async {
      final service = serviceWith((_) async => http.Response(body, 200));
      await expectLater(
        service.validate(code: _code),
        throwsA(failure(CouponQrFailure.invalidResponse)),
      );
    });
  }

  test('rechaza bytes UTF-8 inválidos', () async {
    final service = serviceWith((_) async => http.Response.bytes([255], 200));
    await expectLater(
      service.validate(code: _code),
      throwsA(failure(CouponQrFailure.invalidResponse)),
    );
  });

  test('error de red no filtra el token ni el código del cupón', () async {
    final service = serviceWith(
      (_) async => throw http.ClientException('test-only-access-token $_code'),
    );
    await expectLater(
      service.validate(code: _code),
      throwsA(
        failure(CouponQrFailure.network)
            .having(
              (e) => e.toString(),
              'sin token',
              isNot(contains('test-only-access-token')),
            )
            .having((e) => e.toString(), 'sin código', isNot(contains(_code))),
      ),
    );
  });

  test(
    'timeout HTTP libera la suscripción y no acepta la respuesta tardía',
    () async {
      final pending = Completer<http.Response>();
      final service = serviceWith(
        (_) => pending.future,
        timeout: const Duration(milliseconds: 10),
      );
      await expectLater(
        service.validate(code: _code),
        throwsA(failure(CouponQrFailure.timeout)),
      );
      expect(auth.events.hasListener, isFalse);
      pending.complete(response({'estado': 'valido'}));
    },
  );

  test('timeout al obtener token no inicia HTTP', () async {
    final pending = Completer<String?>();
    auth.token = () => pending.future;
    final service = serviceWith(
      (_) async => response({'estado': 'valido'}),
      timeout: const Duration(milliseconds: 10),
    );
    await expectLater(
      service.validate(code: _code),
      throwsA(failure(CouponQrFailure.timeout)),
    );
    pending.complete('late-token-test-only');
    expect(requests, isEmpty);
  });

  for (final next in [null, const AuthUser(id: otherAuthId)]) {
    test(
      'pérdida o cambio de sesión durante Auth impide HTTP: ${next?.id}',
      () async {
        auth.token = () async {
          auth.emit(next);
          return 'old-session-test-only';
        };
        final service = serviceWith(
          (_) async => response({'estado': 'valido'}),
        );
        await expectLater(
          service.validate(code: _code),
          throwsA(failure(CouponQrFailure.session)),
        );
        expect(requests, isEmpty);
      },
    );
  }

  for (final change in ['logout', 'otro usuario', 'logout y mismo usuario']) {
    test('$change descarta una respuesta HTTP pendiente', () async {
      final pending = Completer<http.Response>();
      final started = Completer<void>();
      final service = serviceWith((_) {
        started.complete();
        return pending.future;
      });
      final result = service.validate(code: _code);
      final assertion = expectLater(
        result,
        throwsA(failure(CouponQrFailure.session)),
      );
      await started.future;
      if (change == 'otro usuario') {
        auth.emit(const AuthUser(id: otherAuthId));
      } else {
        auth.emit(null);
        if (change == 'logout y mismo usuario') auth.emit(testAuthUser);
      }
      pending.complete(response({'estado': 'valido'}));
      await assertion;
      expect(auth.events.hasListener, isFalse);
    });
  }

  test(
    'renovación del mismo usuario no invalida y cada consulta obtiene token',
    () async {
      var count = 0;
      auth.token = () async {
        auth.emit(testAuthUser);
        return 'token-test-${++count}';
      };
      final service = serviceWith(
        (_) async => response({'estado': 'invalido'}),
      );
      await service.validate(code: _code);
      await service.validate(code: _code);
      expect(requests.map((r) => r.headers['Authorization']), [
        'Bearer token-test-1',
        'Bearer token-test-2',
      ]);
    },
  );

  test(
    'error del stream de Auth invalida la operación sin filtrar detalles',
    () async {
      final service = serviceWith((_) async {
        auth.events.addError(StateError('private-test-marker'));
        return response({'estado': 'valido'});
      });
      await expectLater(
        service.validate(code: _code),
        throwsA(failure(CouponQrFailure.session)),
      );
    },
  );

  test(
    'logout durante la limpieza de Auth descarta el resultado calculado',
    () async {
      final cleanupAuth = _CleanupAuthService()..user = testAuthUser;
      addTearDown(cleanupAuth.close);
      final client = MockClient((_) async => response({'estado': 'valido'}));
      addTearDown(client.close);
      final service = CouponQrService(
        config: _config,
        authService: cleanupAuth,
        client: client,
      );
      addTearDown(service.close);
      await expectLater(
        service.validate(code: _code),
        throwsA(failure(CouponQrFailure.session)),
      );
    },
  );

  test(
    'código vacío se rechaza sin HTTP y sin incluir su valor en el error',
    () async {
      final service = serviceWith((_) async => response({'estado': 'valido'}));
      await expectLater(service.validate(code: ' \n '), throwsArgumentError);
      expect(requests, isEmpty);
    },
  );

  test('rechaza configuración privada o URL insegura antes de HTTP', () {
    for (final config in [
      const SupabaseAuthConfig(
        url: 'http://coupon-tests.invalid',
        publicKey: 'sb_publishable_test-only',
      ),
      const SupabaseAuthConfig(
        url: 'https://coupon-tests.invalid',
        publicKey: 'sb_secret_test-only',
      ),
      SupabaseAuthConfig(
        url: _config.url,
        publicKey: unsignedTestJwt(role: 'service_role'),
      ),
    ]) {
      final client = MockClient((_) async => response({'estado': 'valido'}));
      addTearDown(client.close);
      expect(
        () =>
            CouponQrService(config: config, authService: auth, client: client),
        throwsArgumentError,
      );
    }
  });

  test('timeout no positivo se rechaza', () {
    expect(
      () => CouponQrService(
        config: _config,
        authService: auth,
        timeout: Duration.zero,
      ),
      throwsArgumentError,
    );
  });

  test(
    'cerrar no cierra cliente ajeno y descarta una operación pendiente',
    () async {
      final pending = Completer<http.Response>();
      final started = Completer<void>();
      final client = _TrackingClient((_) {
        started.complete();
        return pending.future;
      });
      addTearDown(client.close);
      final service = CouponQrService(
        config: _config,
        authService: auth,
        client: client,
      );
      final assertion = expectLater(
        service.validate(code: _code),
        throwsA(failure(CouponQrFailure.unavailable)),
      );
      await started.future;
      service.close();
      expect(client.closed, isFalse);
      pending.complete(response({'estado': 'valido'}));
      await assertion;
      await expectLater(
        service.validate(code: _code),
        throwsA(failure(CouponQrFailure.unavailable)),
      );
    },
  );
}

http.Response response(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

class _TrackingClient extends MockClient {
  _TrackingClient(super.handler);
  bool closed = false;
  @override
  void close() {
    closed = true;
    super.close();
  }
}

/// Doble que reproduce un callback síncrono al liberar la suscripción.
class _CleanupAuthService extends FakeAuthService {
  late final _cleanupEvents = StreamController<AuthUser?>.broadcast(
    sync: true,
    onCancel: () => emit(null),
  );

  @override
  Stream<AuthUser?> get userChanges => _cleanupEvents.stream;

  @override
  Future<void> close() async {
    await _cleanupEvents.close();
    await super.close();
  }
}
