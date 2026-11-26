import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;
import 'package:viex/models/user_profile.dart' show AuthUser;
import 'package:viex/services/supabase_auth_config.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';

class _PkceStorage extends GotrueAsyncStorage {
  final _items = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _items[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _items[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _items.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SupabaseClient clientWith(
    Future<http.Response> Function(http.Request) handler,
  ) {
    final httpClient = MockClient((request) async {
      final response = await handler(request);
      return http.Response.bytes(
        response.bodyBytes,
        response.statusCode,
        headers: response.headers,
        request: request,
      );
    });
    final client = SupabaseClient(
      'https://auth-tests.invalid',
      'sb_publishable_test-only',
      httpClient: httpClient,
      authOptions: AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: _PkceStorage(),
      ),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
    );
    addTearDown(() async {
      await client.dispose();
      httpClient.close();
    });
    return client;
  }

  TypeMatcher<AuthServiceException> failure(AuthFailure kind) =>
      isA<AuthServiceException>().having((e) => e.kind, 'tipo', kind);

  Future<void> login(AuthService service) => service.signIn(
    email: ' test@example.invalid ',
    password: ' test-only-password ',
  );

  Future<AuthUser?> register(AuthService service) => service.signUp(
    email: ' test@example.invalid ',
    password: ' test-only-password ',
    name: ' Ana María ',
    lastNames: " D’Ávila-López de la Cruz ",
  );

  test(
    'alta envía solo los metadatos esperados y espera confirmación',
    () async {
      final requests = <String>[];
      final client = clientWith((request) async {
        requests.add(request.url.path);
        expect(request.method, 'POST');
        expect(request.url.queryParameters, isNot(contains('redirect_to')));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['code_challenge'], isNotEmpty);
        expect(body['code_challenge_method'], 's256');
        expect(body['email'], 'test@example.invalid');
        expect(body['password'], ' test-only-password ');
        expect(body['data'], {
          'nombre': 'Ana María',
          'apellidos': 'D’Ávila-López de la Cruz',
        });
        expect(body, isNot(contains('confirmation')));
        return jsonResponse(
          authResponseFixture()['user']! as Map<String, dynamic>,
        );
      });
      final service = SupabaseAuthService(client);
      expect(await register(service), isNull);
      expect(service.currentUser, isNull);
      expect(await service.validAccessToken(), isNull);
      expect(requests, ['/auth/v1/signup']);
    },
  );

  test('alta con sesión válida habilita lectura del perfil propio', () async {
    final requests = <String>[];
    final service = SupabaseAuthService(
      clientWith((request) async {
        requests.add('${request.method} ${request.url.path}');
        if (request.url.path.endsWith('/signup')) {
          return jsonResponse(authResponseFixture());
        }
        return jsonResponse([
          profileFixture()..['apellidos'] = 'Moreno García',
        ]);
      }),
    );
    await register(service);
    expect(service.currentUser?.id, testAuthId);
    expect(
      (await service.getOwnProfile(testAuthId))?.lastNames,
      'Moreno García',
    );
    expect(requests, ['POST /auth/v1/signup', 'GET /rest/v1/usuarios']);
  });

  for (final code in ['user_already_exists', 'email_exists']) {
    test('respuesta $code usa el mismo estado neutro sin sesión', () async {
      final service = SupabaseAuthService(
        clientWith(
          (_) async => jsonResponse({'code': code, 'msg': 'test-only'}, 422),
        ),
      );
      expect(await register(service), isNull);
      expect(service.currentUser, isNull);
    });
  }

  test('alta rechaza una respuesta sin usuario ni sesión', () async {
    final service = SupabaseAuthService(
      clientWith((_) async => jsonResponse(<String, dynamic>{})),
    );
    await expectLater(register(service), throwsA(failure(AuthFailure.session)));
  });

  for (final (code, status, kind) in [
    ('email_address_invalid', 422, AuthFailure.invalidEmail),
    ('weak_password', 422, AuthFailure.weakPassword),
    ('validation_failed', 422, AuthFailure.validation),
    ('over_email_send_rate_limit', 429, AuthFailure.rateLimited),
    ('unexpected_failure', 500, AuthFailure.unavailable),
    ('unknown_code', 418, AuthFailure.other),
  ]) {
    test('error de alta $code solo muestra el mensaje local', () async {
      final service = SupabaseAuthService(
        clientWith(
          (_) async => jsonResponse({'code': code, 'msg': 'test-only'}, status),
        ),
      );
      await expectLater(
        register(service),
        throwsA(
          failure(kind).having(
            (e) => e.toString(),
            'sin datos del servidor',
            isNot(contains('test-only')),
          ),
        ),
      );
    });
  }

  test('error de red durante el alta se distingue de confirmación', () async {
    final service = SupabaseAuthService(
      clientWith((_) async => throw http.ClientException('test-only')),
    );
    await expectLater(register(service), throwsA(failure(AuthFailure.network)));
  });

  test('inicio de sesión informa que el correo está sin confirmar', () async {
    final service = SupabaseAuthService(
      clientWith(
        (_) async => jsonResponse({
          'code': 'email_not_confirmed',
          'msg': 'test-only',
        }, 400),
      ),
    );
    await expectLater(
      login(service),
      throwsA(failure(AuthFailure.emailUnconfirmed)),
    );
  });

  test('logout espera e invalida una sesión de alta que llega tarde', () async {
    final pending = Completer<http.Response>();
    final client = clientWith(
      (request) async => request.url.path.endsWith('/signup')
          ? pending.future
          : jsonResponse(<String, dynamic>{}),
    );
    final service = SupabaseAuthService(client);
    final rejected = expectLater(
      register(service),
      throwsA(failure(AuthFailure.session)),
    );
    final logout = service.signOut();
    pending.complete(jsonResponse(authResponseFixture()));
    await rejected;
    await logout;
    expect(client.auth.currentSession, isNull);
  });

  test(
    'SDK login, identidad y consulta GET exclusiva del perfil propio',
    () async {
      var profiles = 0;
      final client = clientWith((request) async {
        if (request.url.path.endsWith('/token')) {
          expect(request.method, 'POST');
          expect(request.url.queryParameters['grant_type'], 'password');
          final body = jsonDecode(request.body) as Map;
          expect(body['email'], 'test@example.invalid');
          expect(
            body['password'],
            ' test-only-password ',
          ); // No trim de contraseña.
          return jsonResponse(authResponseFixture());
        }
        profiles++;
        expect(request.method, 'GET');
        expect(request.url.path, '/rest/v1/usuarios');
        expect(
          request.url.queryParameters['select'],
          'id,auth_id,nombre,apellidos,email',
        );
        expect(request.url.queryParameters['auth_id'], 'eq.$testAuthId');
        expect(request.headers['Authorization'], startsWith('Bearer '));
        return jsonResponse([profileFixture()]);
      });
      final service = SupabaseAuthService(client);
      expect(await service.validAccessToken(), isNull);
      await login(service);
      expect(service.currentUser?.id, testAuthId);
      final profile = await service.getOwnProfile(testAuthId);
      expect(profile?.id, testProfileId);
      expect(profile?.authId, testAuthId);
      expect(profile?.name, 'Usuario de prueba');
      expect(profiles, 1);
      expect(
        await service.validAccessToken(),
        client.auth.currentSession!.accessToken,
      );
    },
  );

  test('credenciales inválidas no exponen cuerpo ni contraseña', () async {
    final service = SupabaseAuthService(
      clientWith(
        (_) async => jsonResponse({
          'code': 'invalid_credentials',
          'msg': 'sensitive-test-password-token',
        }, 400),
      ),
    );
    await expectLater(
      login(service),
      throwsA(
        failure(AuthFailure.credentials).having(
          (e) => e.toString(),
          'sin datos',
          isNot(contains('sensitive-test')),
        ),
      ),
    );
    expect(service.currentUser, isNull);
  });

  test('error de conexión se transforma en mensaje local seguro', () async {
    final service = SupabaseAuthService(
      clientWith(
        (_) async =>
            throw http.ClientException('sensitive-test-password-token'),
      ),
    );
    await expectLater(
      login(service),
      throwsA(
        failure(AuthFailure.network).having(
          (e) => e.toString(),
          'sin datos',
          isNot(contains('sensitive-test')),
        ),
      ),
    );
  });

  test('timeout y otros errores no incluyen datos del SDK', () {
    for (final error in [
      TimeoutException('sensitive'),
      const AuthException('sensitive'),
      StateError('sensitive'),
    ]) {
      expect(safeAuthException(error).toString(), isNot(contains('sensitive')));
    }
    expect(
      safeAuthException(TimeoutException('sensitive')).kind,
      AuthFailure.network,
    );
  });

  test('ausencia de configuración no autentica ni devuelve token', () async {
    const service = UnavailableAuthService();
    await expectLater(
      login(service),
      throwsA(failure(AuthFailure.configuration)),
    );
    expect(service.currentUser, isNull);
    expect(await service.validAccessToken(), isNull);
  });

  test('perfil ausente no provoca INSERT ni creación automática', () async {
    final service = SupabaseAuthService(
      clientWith(
        (r) async => r.url.path.endsWith('/token')
            ? jsonResponse(authResponseFixture())
            : jsonResponse([]),
      ),
    );
    await login(service);
    expect(await service.getOwnProfile(testAuthId), isNull);
  });

  test('rechaza perfil de otro propietario y solicitudes ajenas', () async {
    final service = SupabaseAuthService(
      clientWith(
        (r) async => r.url.path.endsWith('/token')
            ? jsonResponse(authResponseFixture())
            : jsonResponse([profileFixture(authId: otherAuthId)]),
      ),
    );
    await login(service);
    await expectLater(
      service.getOwnProfile(testAuthId),
      throwsA(failure(AuthFailure.profile)),
    );
    await expectLater(
      service.getOwnProfile(otherAuthId),
      throwsA(failure(AuthFailure.session)),
    );
  });

  test('perfil malformado o denegado tiene error explícito seguro', () async {
    for (final response in [
      jsonResponse([
        {'auth_id': testAuthId},
      ]),
      jsonResponse({'message': 'sensitive', 'code': '42501'}, 403),
    ]) {
      final service = SupabaseAuthService(
        clientWith(
          (r) async => r.url.path.endsWith('/token')
              ? jsonResponse(authResponseFixture())
              : response,
        ),
      );
      await login(service);
      await expectLater(
        service.getOwnProfile(testAuthId),
        throwsA(failure(AuthFailure.profile)),
      );
    }
  });

  test(
    'logout borra sesión y emite cambio aun si falla la revocación remota',
    () async {
      final client = clientWith(
        (r) async => r.url.path.endsWith('/token')
            ? jsonResponse(authResponseFixture())
            : throw http.ClientException('offline'),
      );
      final service = SupabaseAuthService(client);
      final events = <String?>[];
      final subscription = service.userChanges.listen(
        (user) => events.add(user?.id),
      );
      addTearDown(subscription.cancel);
      await login(service);
      await expectLater(
        service.signOut(),
        throwsA(failure(AuthFailure.network)),
      );
      await Future<void>.delayed(Duration.zero);
      expect(service.currentUser, isNull);
      expect(await service.validAccessToken(), isNull);
      expect(events, containsAllInOrder([testAuthId, null]));
    },
  );

  test('sesión caducada se refresca antes de devolver el token', () async {
    var refreshes = 0;
    final token = unsignedTestJwt();
    final client = clientWith((r) async {
      if (r.url.queryParameters['grant_type'] == 'refresh_token') refreshes++;
      return jsonResponse(authResponseFixture(token: token));
    });
    final service = SupabaseAuthService(client);
    await login(service);
    client.auth.currentSession!.expiresAt = 1;
    expect(await service.validAccessToken(), token);
    expect(refreshes, 1);
  });

  test(
    '401 permite forzar refresh SDK aun cuando el JWT no ha caducado',
    () async {
      var refreshes = 0;
      final fresh = unsignedTestJwt(
        expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 7200,
      );
      final client = clientWith((r) async {
        final isRefresh =
            r.url.queryParameters['grant_type'] == 'refresh_token';
        if (isRefresh) refreshes++;
        return jsonResponse(
          authResponseFixture(token: isRefresh ? fresh : null),
        );
      });
      final service = SupabaseAuthService(client);
      await login(service);
      expect(client.auth.currentSession!.isExpired, isFalse);
      expect(await service.validAccessToken(forceRefresh: true), fresh);
      expect(refreshes, 1);
    },
  );

  test('refresh rechazado no entrega un access token vencido', () async {
    final client = clientWith(
      (r) async => r.url.queryParameters['grant_type'] == 'password'
          ? jsonResponse(authResponseFixture())
          : jsonResponse({
              'code': 'refresh_token_not_found',
              'msg': 'sensitive',
            }, 400),
    );
    final service = SupabaseAuthService(client);
    await login(service);
    client.auth.currentSession!.expiresAt = 1;
    await expectLater(
      service.validAccessToken(),
      throwsA(failure(AuthFailure.session)),
    );
  });

  test('logout durante login atrasado no deja sesión en SDK', () async {
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    final client = clientWith((r) {
      if (r.url.path.endsWith('/token')) {
        started.complete();
        return pending.future;
      }
      return Future.value(jsonResponse({}));
    });
    final service = SupabaseAuthService(client);
    final signingIn = login(service);
    final assertion = expectLater(
      signingIn,
      throwsA(failure(AuthFailure.session)),
    );
    await started.future;
    final signingOut = service.signOut();
    pending.complete(jsonResponse(authResponseFixture()));
    await assertion;
    await signingOut;
    expect(service.currentUser, isNull);
    expect(client.auth.currentSession, isNull);
  });

  test('configuración permite clave pública y anon, rechaza secretos y URL insegura', () {
    bool valid(String url, String key) =>
        SupabaseAuthConfig(url: url, publicKey: key).isValid;
    expect(
      valid('https://project.supabase.co', 'sb_publishable_test-only'),
      isTrue,
    );
    expect(
      valid('https://project.supabase.co', unsignedTestJwt(role: 'anon')),
      isTrue,
    );
    for (final key in [
      '',
      'sb_secret_test-only',
      unsignedTestJwt(role: 'service_role'),
      unsignedTestJwt(),
      'unrecognized-key',
    ]) {
      expect(valid('https://project.supabase.co', key), isFalse);
    }
    for (final url in [
      '',
      'http://project.supabase.co',
      'https://user@host',
      'https://project.supabase.co/?token=bad',
      'https://project.supabase.co/path',
    ]) {
      expect(valid(url, 'sb_publishable_test-only'), isFalse);
    }
  });

  test('configuración vacía no inicializa un cliente remoto', () async {
    final service = await initializeViexAuth(
      const SupabaseAuthConfig(url: '', publicKey: ''),
    );
    expect(service, isA<UnavailableAuthService>());
  });

  test('opciones oficiales conservan la sesión y la confirmación manual', () {
    expect(viexAuthOptions.persistSession, isTrue);
    expect(viexAuthOptions.detectSessionInUri, isFalse);
  });

  test('respuestas de Auth sin sesión no se aceptan como login', () async {
    final service = SupabaseAuthService(
      clientWith((_) async => jsonResponse({})),
    );
    await expectLater(login(service), throwsA(failure(AuthFailure.session)));
  });
}

http.Response jsonResponse(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);
