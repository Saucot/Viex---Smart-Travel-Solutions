import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/coupon_qr_controller.dart';
import 'package:viex/models/coupon_validation.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/coupon_qr_service.dart';
import 'package:viex/services/supabase_auth_config.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';

const _code = 'coupon-controller-test-only';
const _otherProfileId = '44444444-4444-4444-8444-444444444444';

void main() {
  late FakeAuthService authService;
  late AuthController auth;
  late CouponQrService service;
  late CouponQrController controller;
  late MockClient client;
  late List<http.Request> requests;
  late Future<http.Response> Function(http.Request) respond;

  Future<void> signIn() => auth.signIn(
    email: 'test@example.invalid',
    password: 'test-only-password',
  );
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() {
    authService = FakeAuthService()
      ..fetchProfile = (id) async => UserProfile.fromJson(
        profileFixture(authId: id)
          ..['id'] = id == testAuthId ? testProfileId : _otherProfileId,
      );
    auth = AuthController(authService);
    requests = [];
    respond = (_) async => response({'estado': 'valido', 'titulo': 'Prueba'});
    client = MockClient((request) {
      requests.add(request);
      return respond(request);
    });
    service = CouponQrService(
      config: const SupabaseAuthConfig(
        url: 'https://coupon-controller-tests.invalid',
        publicKey: 'sb_publishable_test-only',
      ),
      authService: authService,
      client: client,
    );
    controller = CouponQrController(
      authController: auth,
      couponService: service,
    );
  });

  tearDown(() async {
    controller.dispose();
    service.close();
    client.close();
    auth.dispose();
    await authService.close();
  });

  test('sin sesión no consulta ni permite reintentar', () async {
    expect(controller.status, CouponQrStatus.signedOut);
    expect(controller.canValidate, isFalse);
    expect(controller.canRetry, isFalse);
    expect(controller.result, isNull);
    await controller.validate(code: _code);
    await controller.retry();
    expect(requests, isEmpty);
  });

  test('login solo prepara la consulta y exige perfil propio', () async {
    await signIn();
    expect(controller.status, CouponQrStatus.initial);
    expect(controller.canValidate, isTrue);
    expect(requests, isEmpty);
    authService.fetchProfile = (_) async => null;
    await auth.signOut();
    await signIn();
    expect(controller.status, CouponQrStatus.profileMissing);
    expect(controller.canValidate, isFalse);
    await controller.validate(code: _code);
    expect(requests, isEmpty);
  });

  test('constructor con Auth listo no ejecuta consultas automáticas', () async {
    await signIn();
    final separate = CouponQrController(
      authController: auth,
      couponService: service,
    );
    addTearDown(separate.dispose);
    expect(separate.status, CouponQrStatus.initial);
    expect(separate.canValidate, isTrue);
    expect(requests, isEmpty);
  });

  const contractStates = {
    'valido': CouponValidationStatus.valid,
    'invalido': CouponValidationStatus.invalid,
    'expirado': CouponValidationStatus.expired,
    'inactivo': CouponValidationStatus.inactive,
    'ya_utilizado': CouponValidationStatus.alreadyUsed,
  };
  for (final entry in contractStates.entries) {
    test('${entry.key} es resultado de negocio sin error técnico', () async {
      await signIn();
      final states = <CouponQrStatus>[];
      controller.addListener(() => states.add(controller.status));
      respond = (_) async => response({'estado': entry.key});
      await controller.validate(code: _code);
      expect(states, [CouponQrStatus.loading, CouponQrStatus.loaded]);
      expect(controller.result?.status, entry.value);
      expect(controller.result?.isValid, entry.key == 'valido');
      expect(controller.error, isNull);
      expect(controller.message, isNull);
      expect(controller.isLoading, isFalse);
      expect(controller.canValidate, isTrue);
      expect(controller.canRetry, isFalse);
    });
  }

  test('nueva consulta borra el resultado anterior durante la carga', () async {
    await signIn();
    await controller.validate(code: _code);
    final pending = Completer<http.Response>();
    respond = (_) => pending.future;
    final next = controller.validate(code: 'another-test-code');
    expect(controller.isLoading, isTrue);
    expect(controller.result, isNull);
    expect(controller.message, isNull);
    expect(controller.canValidate, isFalse);
    await settle();
    pending.complete(response({'estado': 'invalido'}));
    await next;
    expect(controller.result?.status, CouponValidationStatus.invalid);
  });

  for (final status in [400, 401, 403, 500]) {
    test(
      'HTTP $status se presenta seguro sin resultado ni reintento automático',
      () async {
        await signIn();
        respond = (_) async =>
            http.Response('private-test-marker $_code', status);
        await controller.validate(code: _code);
        expect(controller.status, CouponQrStatus.error);
        expect(controller.error?.kind, CouponQrFailure.http);
        expect(controller.error?.statusCode, status);
        expect(controller.result, isNull);
        expect(controller.message, isNot(contains('private-test-marker')));
        expect(controller.message, isNot(contains(_code)));
        expect(controller.canRetry, status != 401 && status != 403);
        expect(requests, hasLength(1));
        expect(authService.logoutCalls, 0);
      },
    );
  }

  for (final failure in [CouponQrFailure.network, CouponQrFailure.timeout]) {
    test('${failure.name} permite reintentar sin perder Auth', () async {
      await signIn();
      respond = (_) async => throw (failure == CouponQrFailure.network
          ? http.ClientException('private-test-marker')
          : TimeoutException('private-test-marker'));
      await controller.validate(code: _code);
      expect(controller.status, CouponQrStatus.error);
      expect(controller.error?.kind, failure);
      expect(controller.message, isNot(contains('private-test-marker')));
      expect(controller.canRetry, isTrue);
      expect(auth.status, AuthStatus.authenticated);
    });
  }

  for (final body in ['not-json', '{"estado":"desactivado"}']) {
    test('respuesta inválida $body es un error técnico', () async {
      await signIn();
      respond = (_) async => http.Response(body, 200);
      await controller.validate(code: _code);
      expect(controller.error?.kind, CouponQrFailure.invalidResponse);
      expect(controller.result, isNull);
      expect(controller.canRetry, isTrue);
    });
  }

  test(
    'reintento explícito reutiliza solo el código fallido de la sesión actual',
    () async {
      await signIn();
      respond = (_) async => http.Response('{}', 500);
      await controller.validate(code: '  $_code  ');
      respond = (_) async => response({'estado': 'valido'});
      final retry = controller.retry();
      expect(controller.isLoading, isTrue);
      expect(controller.error, isNull);
      expect(controller.canRetry, isFalse);
      await retry;
      expect(requests.map((r) => jsonDecode(r.body)), [
        {'codigo_qr': _code},
        {'codigo_qr': _code},
      ]);
      expect(controller.result?.isValid, isTrue);
      expect(controller.message, isNull);
      await controller.retry();
      expect(requests, hasLength(2));
    },
  );

  test('reset limpia error y código de reintento', () async {
    await signIn();
    respond = (_) async => http.Response('{}', 500);
    await controller.validate(code: _code);
    controller.reset();
    expect(controller.status, CouponQrStatus.initial);
    expect(controller.error, isNull);
    expect(controller.canRetry, isFalse);
    await controller.retry();
    expect(requests, hasLength(1));
  });

  test(
    'token ausente y servicio cerrado no habilitan un reintento residual',
    () async {
      await signIn();
      authService.token = () async => null;
      await controller.validate(code: _code);
      expect(controller.error?.kind, CouponQrFailure.session);
      expect(controller.canRetry, isFalse);
      service.close();
      await controller.validate(code: _code);
      expect(controller.error?.kind, CouponQrFailure.unavailable);
      expect(controller.canRetry, isFalse);
      expect(requests, isEmpty);
    },
  );

  test(
    'código vacío y errores inesperados no exponen argumentos ni excepciones',
    () async {
      await signIn();
      await controller.validate(code: '  ');
      expect(controller.status, CouponQrStatus.error);
      expect(controller.canRetry, isFalse);
      expect(requests, isEmpty);
      respond = (_) async => throw StateError('private-test-marker $_code');
      await controller.validate(code: _code);
      expect(controller.error?.kind, CouponQrFailure.unexpected);
      expect(controller.message, isNot(contains('private-test-marker')));
      expect(controller.message, isNot(contains(_code)));
    },
  );

  test('consulta en curso bloquea duplicados y reintentos', () async {
    await signIn();
    final pending = Completer<http.Response>();
    respond = (_) => pending.future;
    final first = controller.validate(code: _code);
    await settle();
    await controller.validate(code: 'duplicate-test-only');
    await controller.retry();
    expect(requests, hasLength(1));
    pending.complete(response({'estado': 'valido'}));
    await first;
    expect(controller.result?.isValid, isTrue);
  });

  for (final hasError in [false, true]) {
    test(
      'logout borra inmediatamente ${hasError ? 'error' : 'resultado'}',
      () async {
        await signIn();
        if (hasError) respond = (_) async => http.Response('{}', 500);
        await controller.validate(code: _code);
        final logout = auth.signOut();
        expect(controller.status, CouponQrStatus.signedOut);
        expect(controller.result, isNull);
        expect(controller.error, isNull);
        expect(controller.canRetry, isFalse);
        expect(controller.canValidate, isFalse);
        await logout;
        await signIn();
        await controller.retry();
        expect(controller.status, CouponQrStatus.initial);
        expect(requests, hasLength(1));
      },
    );
  }

  test('logout durante carga descarta el resultado atrasado', () async {
    await signIn();
    final pending = Completer<http.Response>();
    respond = (_) => pending.future;
    final first = controller.validate(code: _code);
    await settle();
    await auth.signOut();
    pending.complete(response({'estado': 'valido'}));
    await first;
    expect(controller.status, CouponQrStatus.signedOut);
    expect(controller.result, isNull);
    expect(controller.error, isNull);
  });

  test('respuesta de A no reemplaza el resultado de B', () async {
    await signIn();
    final pending = Completer<http.Response>();
    respond = (_) => pending.future;
    final first = controller.validate(code: _code);
    await settle();
    authService.emit(const AuthUser(id: otherAuthId));
    expect(controller.result, isNull);
    expect(controller.isLoading, isFalse);
    expect(controller.canValidate, isFalse);
    await settle();
    respond = (_) async => response({'estado': 'inactivo'});
    await controller.validate(code: 'user-b-test-only');
    pending.complete(response({'estado': 'valido'}));
    await first;
    expect(controller.status, CouponQrStatus.loaded);
    expect(controller.result?.status, CouponValidationStatus.inactive);
    expect(controller.error, isNull);
  });

  test(
    'error de sesión anterior del mismo usuario no oculta un resultado nuevo',
    () async {
      await signIn();
      final pending = Completer<http.Response>();
      respond = (_) => pending.future;
      final first = controller.validate(code: _code);
      await settle();
      await auth.signOut();
      await signIn();
      respond = (_) async => response({'estado': 'expirado'});
      await controller.validate(code: 'new-session-test-only');
      pending.completeError(http.ClientException('old-session-test-only'));
      await first;
      expect(controller.result?.status, CouponValidationStatus.expired);
      expect(controller.error, isNull);
    },
  );

  test(
    'reset durante consulta descarta respuesta y permite otra consulta',
    () async {
      await signIn();
      final pending = Completer<http.Response>();
      respond = (_) => pending.future;
      final first = controller.validate(code: _code);
      await settle();
      controller.reset();
      expect(controller.status, CouponQrStatus.initial);
      respond = (_) async => response({'estado': 'ya_utilizado'});
      await controller.validate(code: 'next-test-only');
      pending.complete(response({'estado': 'valido'}));
      await first;
      expect(controller.result?.status, CouponValidationStatus.alreadyUsed);
    },
  );

  test(
    'renovación y error de red con identidad vigente conservan el resultado',
    () async {
      await signIn();
      await controller.validate(code: _code);
      authService.emit(testAuthUser);
      authService.token = () async =>
          throw const AuthServiceException(AuthFailure.network);
      await expectLater(
        auth.validAccessToken(),
        throwsA(isA<AuthServiceException>()),
      );
      expect(controller.status, CouponQrStatus.loaded);
      expect(controller.result?.isValid, isTrue);
    },
  );

  for (final action in ['reset', 'logout', 'dispose']) {
    test('$action desde listener de loading impide iniciar HTTP', () async {
      await signIn();
      var handled = false;
      void listener() {
        if (!controller.isLoading || handled) return;
        handled = true;
        switch (action) {
          case 'reset':
            controller.reset();
          case 'logout':
            unawaited(auth.signOut());
          case 'dispose':
            controller.dispose();
        }
      }

      controller.addListener(listener);
      await controller.validate(code: _code);
      expect(handled, isTrue);
      expect(requests, isEmpty);
      expect(controller.isLoading, isFalse);
      if (action == 'reset') {
        controller.removeListener(listener);
        await controller.validate(code: _code);
        expect(controller.result?.isValid, isTrue);
      }
    });
  }

  test('reentrada tras reset inicia únicamente la consulta vigente', () async {
    await signIn();
    var restarted = false;
    Future<void>? next;
    controller.addListener(() {
      if (controller.isLoading && !restarted) {
        restarted = true;
        controller.reset();
        next = controller.validate(code: 'current-test-only');
      }
    });
    await controller.validate(code: 'abandoned-test-only');
    await next;
    expect(requests, hasLength(1));
    expect(jsonDecode(requests.single.body), {
      'codigo_qr': 'current-test-only',
    });
    expect(controller.result?.isValid, isTrue);
  });

  test(
    'dispose descarta respuesta, retira listener y no cierra dependencias',
    () async {
      await signIn();
      final pending = Completer<http.Response>();
      respond = (_) => pending.future;
      var notifications = 0;
      controller.addListener(() => notifications++);
      final first = controller.validate(code: _code);
      await settle();
      controller.dispose();
      final count = notifications;
      pending.complete(response({'estado': 'valido'}));
      await first;
      expect(notifications, count);
      expect(controller.result, isNull);
      expect(controller.canValidate, isFalse);
      respond = (_) async => response({'estado': 'valido'});
      expect((await service.validate(code: _code)).isValid, isTrue);
      await auth.signOut();
      expect(notifications, count);
    },
  );
}

http.Response response(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
