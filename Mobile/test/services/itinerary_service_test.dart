import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:viex/services/itinerary_service.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  late SupabaseAuthService auth;
  late SupabaseItineraryService service;
  late Future<http.Response> Function(http.Request) fetchItineraries;
  late Future<http.Response> Function(http.Request) fetchProfile;
  late List<http.Request> requests;

  setUp(() {
    requests = [];
    fetchItineraries = (_) async => response([]);
    fetchProfile = (_) async => response([profileFixture()]);
    final mock = MockClient((request) async {
      requests.add(request);
      final result = switch (request.url.path) {
        '/auth/v1/token' => response(authResponseFixture()),
        '/auth/v1/logout' => response({}),
        '/rest/v1/usuarios' => await fetchProfile(request),
        '/rest/v1/itinerarios' => await fetchItineraries(request),
        _ => throw StateError('Petición fuera del alcance de lectura'),
      };
      return http.Response.bytes(
        result.bodyBytes,
        result.statusCode,
        headers: result.headers,
        request: request,
      );
    });
    client = SupabaseClient(
      'https://itinerary-tests.invalid',
      'sb_publishable_test-only',
      httpClient: mock,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
    );
    auth = SupabaseAuthService(client);
    service = SupabaseItineraryService(
      supabaseClient: client,
      authService: auth,
    );
    addTearDown(() async {
      await client.dispose();
      mock.close();
    });
  });

  Future<void> signIn() => auth.signIn(
    email: 'test@example.invalid',
    password: 'test-only-password',
  );
  TypeMatcher<ItineraryServiceException> failure(ItineraryFailure kind) =>
      isA<ItineraryServiceException>().having((e) => e.kind, 'tipo', kind);

  test('sin sesión no consulta ninguna tabla', () async {
    await expectLater(
      service.listOwnItineraries(),
      throwsA(failure(ItineraryFailure.session)),
    );
    expect(requests, isEmpty);
  });

  test('perfil propio ausente no consulta ni crea itinerarios', () async {
    fetchProfile = (_) async => response([]);
    await signIn();
    await expectLater(
      service.listOwnItineraries(),
      throwsA(failure(ItineraryFailure.profileMissing)),
    );
    expect(requests.where((r) => r.url.path.endsWith('/itinerarios')), isEmpty);
    expect(
      requests
          .where((r) => r.url.path.startsWith('/rest/'))
          .every((r) => r.method == 'GET'),
      isTrue,
    );
  });

  test('GET vincula Auth, perfil e itinerarios con sesión del SDK', () async {
    fetchProfile = (request) async {
      expect(request.url.queryParameters['auth_id'], 'eq.$testAuthId');
      return response([profileFixture()]);
    };
    fetchItineraries = (request) async {
      expect(request.method, 'GET');
      expect(request.url.queryParameters['usuario_id'], 'eq.$testProfileId');
      expect(
        request.url.queryParameters['usuario_id'],
        isNot('eq.$testAuthId'),
      );
      expect(
        request.url.queryParameters['select'],
        SupabaseItineraryService.columns,
      );
      expect(
        request.headers['Authorization'],
        'Bearer ${client.auth.currentSession!.accessToken}',
      );
      return response([itineraryFixture()]);
    };
    await signIn();
    final result = await service.listOwnItineraries();
    expect(result.single.id, ownItineraryId);
    expect(result.single.canRequestSimulation, isTrue);
    expect(requests.where((r) => r.url.path.contains('/functions/')), isEmpty);
    expect(
      requests
          .where((r) => r.url.path.startsWith('/rest/'))
          .every((r) => r.method == 'GET'),
      isTrue,
    );
  });

  test('lista vacía es un resultado válido', () async {
    await signIn();
    expect(await service.listOwnItineraries(), isEmpty);
  });

  test(
    'varios itinerarios propios incluyen los pendientes sin marcarlos listos',
    () async {
      fetchItineraries = (_) async => response([
        itineraryFixture(),
        itineraryFixture(id: secondItineraryId, generated: false),
      ]);
      await signIn();
      final result = await service.listOwnItineraries();
      expect(result.length, 2);
      expect(result.last.canRequestSimulation, isFalse);
      expect(() => result.clear(), throwsUnsupportedError);
    },
  );

  test('fila ajena o IDs duplicados invalidan la lista entera', () async {
    await signIn();
    for (final rows in [
      [
        itineraryFixture(),
        itineraryFixture(id: secondItineraryId, owner: otherProfileId),
      ],
      [itineraryFixture(), itineraryFixture()],
    ]) {
      fetchItineraries = (_) async => response(rows);
      await expectLater(
        service.listOwnItineraries(),
        throwsA(failure(ItineraryFailure.invalidResponse)),
      );
    }
  });

  test('perfil vinculado a otra identidad nunca habilita lectura', () async {
    fetchProfile = (_) async => response([profileFixture(authId: otherAuthId)]);
    await signIn();
    await expectLater(
      service.listOwnItineraries(),
      throwsA(failure(ItineraryFailure.query)),
    );
    expect(requests.where((r) => r.url.path.endsWith('/itinerarios')), isEmpty);
  });

  test('errores SQL se presentan sin revelar cuerpo o secretos', () async {
    fetchItineraries = (_) async =>
        response({'code': '42501', 'message': 'test-only-secret'}, 403);
    await signIn();
    await expectLater(
      service.listOwnItineraries(),
      throwsA(
        failure(ItineraryFailure.query).having(
          (e) => e.toString(),
          'sin secretos',
          isNot(contains('test-only-secret')),
        ),
      ),
    );
  });

  test('error de red o timeout no filtra excepciones originales', () async {
    await signIn();
    for (final error in [
      http.ClientException('test-only-secret'),
      TimeoutException('test-only-secret'),
    ]) {
      fetchItineraries = (_) async => throw error;
      await expectLater(
        service.listOwnItineraries(),
        throwsA(
          failure(ItineraryFailure.network).having(
            (e) => e.toString(),
            'sin secretos',
            isNot(contains('test-only-secret')),
          ),
        ),
      );
    }
  });

  test(
    'fila malformada se rechaza en vez de convertirla en lista vacía',
    () async {
      fetchItineraries = (_) async => response([
        {'id': ownItineraryId},
      ]);
      await signIn();
      await expectLater(
        service.listOwnItineraries(),
        throwsA(failure(ItineraryFailure.invalidResponse)),
      );
    },
  );

  test('logout mientras responde la consulta descarta la lista', () async {
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    fetchItineraries = (_) {
      started.complete();
      return pending.future;
    };
    await signIn();
    final result = service.listOwnItineraries();
    final assertion = expectLater(
      result,
      throwsA(failure(ItineraryFailure.session)),
    );
    await started.future;
    await auth.signOut();
    pending.complete(response([itineraryFixture()]));
    await assertion;
  });

  test(
    'sesión cerrada no consulta itinerarios aunque hubiera login previo',
    () async {
      await signIn();
      await auth.signOut();
      await expectLater(
        service.listOwnItineraries(),
        throwsA(failure(ItineraryFailure.session)),
      );
      expect(
        requests.where((r) => r.url.path.endsWith('/itinerarios')),
        isEmpty,
      );
    },
  );
}

http.Response response(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);
