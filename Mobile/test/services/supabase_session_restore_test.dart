import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:viex/services/supabase_auth_config.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';

const _config = SupabaseAuthConfig(
  url: 'https://restore-fixtures.invalid',
  publicKey: 'sb_publishable_test-only',
);
const _sessionKey = 'sb-restore-fixtures-auth-token';
const _preferenceKey = 'viex.profile.color.account.$testAuthId';

http.Response _response(
  http.Request request,
  Object json, [
  int status = 200,
]) => http.Response(
  jsonEncode(json),
  status,
  request: request,
  headers: {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var initialized = false;

  Future<AuthService> start(MockClient mock) async {
    final service = await initializeViexAuth(_config, httpClient: mock);
    expect(service, isA<SupabaseAuthService>());
    initialized = true;
    return service;
  }

  Future<void> stop() async {
    if (!initialized) return;
    initialized = false;
    await Supabase.instance.dispose();
  }

  setUp(
    () => SharedPreferences.setMockInitialValues({_preferenceKey: 'lavender'}),
  );
  tearDown(stop);

  for (final registering in [true, false]) {
    test(
      'SDK guarda, restaura y elimina sesión al reiniciar (alta=$registering)',
      () async {
        final calls = <String>[];
        final mock = MockClient((request) async {
          final action =
              request.url.queryParameters['grant_type'] ??
              request.url.pathSegments.last;
          calls.add(action);
          if (action == 'logout') return _response(request, {});
          return _response(request, authResponseFixture());
        });
        final first = await start(mock);
        expect(first.currentUser, isNull);
        if (registering) {
          await first.signUp(
            email: 'test@example.invalid',
            password: 'test-only-password',
            name: 'Alex Daniel',
            lastNames: 'Moreno García',
          );
        } else {
          await first.signIn(
            email: 'test@example.invalid',
            password: 'test-only-password',
          );
        }
        final prefs = await SharedPreferences.getInstance();
        final saved = jsonDecode(prefs.getString(_sessionKey)!) as Map;
        expect(saved['refresh_token'], isNotNull);
        expect(saved, isNot(contains('password')));

        await stop();
        final restored = await start(mock);
        expect((await restored.restoreSession())?.id, testAuthId);
        expect(calls, [registering ? 'signup' : 'password', 'refresh_token']);
        await restored.signOut();
        expect(await restored.validAccessToken(), isNull);
        expect(prefs.containsKey(_sessionKey), isFalse);
        expect(prefs.getString(_preferenceKey), 'lavender');

        await stop();
        final guest = await start(mock);
        expect(await guest.restoreSession(), isNull);
        expect(calls, [
          registering ? 'signup' : 'password',
          'refresh_token',
          'logout',
        ]);
      },
    );
  }

  test('una sesión local caducada se renueva con un solo refresh', () async {
    final expired = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60;
    SharedPreferences.setMockInitialValues({
      _sessionKey: jsonEncode(
        authResponseFixture(token: unsignedTestJwt(expiresAt: expired)),
      ),
    });
    final requested = Completer<void>();
    final response = Completer<void>();
    var refreshes = 0;
    final service = await start(
      MockClient((request) async {
        expect(request.url.queryParameters['grant_type'], 'refresh_token');
        refreshes++;
        if (!requested.isCompleted) requested.complete();
        await response.future;
        return _response(request, authResponseFixture());
      }),
    );
    final restoration = service.restoreSession();
    await requested.future;
    await Future<void>.delayed(Duration.zero);
    response.complete();
    expect((await restoration)?.id, testAuthId);
    expect(refreshes, 1);
  });

  for (final code in [
    'refresh_token_not_found',
    'refresh_token_already_used',
    'session_expired',
  ]) {
    test('SDK rechaza sesión guardada con $code', () async {
      SharedPreferences.setMockInitialValues({
        _sessionKey: jsonEncode(authResponseFixture()),
      });
      final service = await start(
        MockClient(
          (request) async => request.url.path.endsWith('/logout')
              ? _response(request, {})
              : _response(request, {'code': code, 'msg': 'test-only'}, 400),
        ),
      );
      await expectLater(
        service.restoreSession(),
        throwsA(
          isA<AuthServiceException>().having(
            (error) => error.kind,
            'tipo',
            code == 'session_expired'
                ? AuthFailure.sessionExpired
                : AuthFailure.session,
          ),
        ),
      );
      expect(service.currentUser, isNull);
    });
  }

  test('persiste el borrado local aunque falle la revocación remota', () async {
    final mock = MockClient(
      (request) async => request.url.path.endsWith('/logout')
          ? _response(request, {
              'code': 'validation_failed',
              'msg': 'test-only',
            }, 400)
          : _response(request, authResponseFixture()),
    );
    final service = await start(mock);
    await service.signIn(
      email: 'test@example.invalid',
      password: 'test-only-password',
    );
    await expectLater(service.signOut(), throwsA(isA<AuthServiceException>()));
    expect(service.currentUser, isNull);
    expect(
      (await SharedPreferences.getInstance()).containsKey(_sessionKey),
      isFalse,
    );
    await stop();
    expect((await start(mock)).currentUser, isNull);
  });
}
