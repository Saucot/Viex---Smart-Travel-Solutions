import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:viex/models/itinerary_draft.dart';
import 'package:viex/models/user_profile.dart';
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
  late Future<http.Response> Function(http.Request) fetchGeneration;
  late List<http.Request> requests;

  setUp(() {
    requests = [];
    fetchItineraries = (_) async => response([]);
    fetchProfile = (_) async => response([profileFixture()]);
    fetchGeneration = (_) async => response({
      'itinerario_id': ownItineraryId,
      'itinerario_generado': {'dias': []},
    });
    final mock = MockClient((request) async {
      requests.add(request);
      final result = switch (request.url.path) {
        '/auth/v1/token' => response(authResponseFixture()),
        '/auth/v1/logout' => response({}),
        '/rest/v1/usuarios' => await fetchProfile(request),
        '/rest/v1/itinerarios' => await fetchItineraries(request),
        '/functions/v1/generar-itinerarios' => await fetchGeneration(request),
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
      clock: () => DateTime(2026, 11, 30, 12),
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

  final profile = UserProfile.fromJson(profileFixture());
  final draft = ItineraryDraft(
    name: ' Viaje de un día ',
    start: DateTime(2026, 11, 30),
    end: DateTime(2026, 11, 30),
    budgetCents: 17550,
    interests: ['Cultura'],
    radiusKm: 5,
  );
  final origin = ItineraryGenerationOrigin(
    latitude: 25.54,
    longitude: -103.42,
    radiusKm: 5,
  );

  test(
    'alta P03 envía solo siete columnas con destino fijo Comarca Lagunera y sin coordenadas',
    () async {
      await signIn();
      fetchItineraries = (request) async {
        expect(request.method, 'POST');
        expect(request.url.queryParameters['select'], 'id');
        expect(
          request.headers['Authorization'],
          'Bearer ${client.auth.currentSession!.accessToken}',
        );
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        expect(payload, {
          'usuario_id': testProfileId,
          'nombre': 'Viaje de un día',
          'destino': 'Comarca Lagunera',
          'fecha_inicio': '2026-11-30',
          'fecha_fin': '2026-11-30',
          'presupuesto': 175.50,
          'preferencias': {
            'intereses': ['Cultura'],
          },
        });
        expect(payload.containsKey('origen'), isFalse);
        expect(payload.containsKey('radio_km'), isFalse);
        return response({'id': ownItineraryId}, 201);
      };
      expect(await service.createDraft(profile, draft), ownItineraryId);
    },
  );

  test('el SDK no recibe POST si la sesión no corresponde', () async {
    await expectLater(
      service.createDraft(profile, draft),
      throwsA(failure(ItineraryFailure.session)),
    );
    await expectLater(
      service.generateItinerary(profile, ownItineraryId, origin: origin),
      throwsA(failure(ItineraryFailure.session)),
    );
    expect(requests, isEmpty);
  });

  test('un INSERT sin UUID deja el resultado incierto', () async {
    await signIn();
    fetchItineraries = (_) async => response({}, 201);
    await expectLater(
      service.createDraft(profile, draft),
      throwsA(failure(ItineraryFailure.outcomeUnknown)),
    );
    expect(
      requests.where((r) => r.url.path.endsWith('/itinerarios')).length,
      1,
    );
  });

  test(
    'un rechazo explícito de RLS se distingue de una pérdida de respuesta',
    () async {
      await signIn();
      fetchItineraries = (_) async =>
          response({'code': '42501', 'message': 'detalle privado'}, 403);
      await expectLater(
        service.createDraft(profile, draft),
        throwsA(failure(ItineraryFailure.forbidden)),
      );
    },
  );

  test('un timeout del INSERT no repite la escritura', () async {
    await signIn();
    final pending = Completer<http.Response>();
    fetchItineraries = (_) => pending.future;
    final fast = SupabaseItineraryService(
      supabaseClient: client,
      authService: auth,
      dataTimeout: const Duration(milliseconds: 100),
      clock: () => DateTime(2026, 11, 30, 12),
    );
    await expectLater(
      fast.createDraft(profile, draft),
      throwsA(failure(ItineraryFailure.outcomeUnknown)),
    );
    pending.complete(response({'id': ownItineraryId}, 201));
    expect(
      requests.where((r) => r.url.path.endsWith('/itinerarios')).length,
      1,
    );
  });

  test(
    'generar-itinerarios envía UUID, origen, radio_km y access token vigentes',
    () async {
      await signIn();
      final customOrigin = ItineraryGenerationOrigin(
        latitude: 25.55123,
        longitude: -103.4321,
        radiusKm: 10,
      );
      fetchGeneration = (request) async {
        expect(request.method, 'POST');
        expect(
          request.headers['Authorization'],
          'Bearer ${client.auth.currentSession!.accessToken}',
        );
        expect(jsonDecode(request.body), {
          'itinerario_id': ownItineraryId,
          'origen': {'latitud': 25.55123, 'longitud': -103.4321},
          'radio_km': 10,
        });
        return response({
          'itinerario_id': ownItineraryId,
          'itinerario_generado': {'dias': []},
        });
      };
      await service.generateItinerary(
        profile,
        ownItineraryId,
        origin: customOrigin,
      );
      expect(
        requests.where((r) => r.url.path.contains('/functions/')).length,
        1,
      );
    },
  );

  for (final body in [
    {'itinerario_id': secondItineraryId, 'itinerario_generado': {}},
    {'itinerario_id': ownItineraryId},
    'respuesta inválida',
  ]) {
    test(
      'generación con respuesta incompatible queda incierta: $body',
      () async {
        await signIn();
        fetchGeneration = (_) async => response(body);
        await expectLater(
          service.generateItinerary(profile, ownItineraryId, origin: origin),
          throwsA(failure(ItineraryFailure.outcomeUnknown)),
        );
      },
    );
  }

  for (final (status, kind) in [
    (400, ItineraryFailure.requestRejected),
    (401, ItineraryFailure.session),
    (403, ItineraryFailure.forbidden),
    (404, ItineraryFailure.notFound),
    (409, ItineraryFailure.conflict),
    (422, ItineraryFailure.requestRejected),
    (429, ItineraryFailure.rateLimited),
    (500, ItineraryFailure.provider),
    (502, ItineraryFailure.provider),
    (503, ItineraryFailure.outcomeUnknown),
  ]) {
    test(
      'generación HTTP $status se tipa sin reintentar ni exponer el error',
      () async {
        await signIn();
        fetchGeneration = (_) async =>
            response({'error': 'detalle interno'}, status);
        await expectLater(
          service.generateItinerary(profile, ownItineraryId, origin: origin),
          throwsA(
            failure(kind)
                .having(
                  (e) => e.toString(),
                  'mensaje',
                  isNot(contains('detalle interno')),
                )
                .having(
                  (e) => e.toString(),
                  'sin coordenadas',
                  isNot(contains('25.54')),
                ),
          ),
        );
        expect(
          requests.where((r) => r.url.path.contains('/functions/')).length,
          1,
        );
      },
    );
  }

  for (final (status, body, expected) in [
    (
      422,
      {'code': 'CATALOGO_VACIO', 'error': 'detalle privado'},
      ItineraryFailure.emptyCatalog,
    ),
    (
      422,
      {'error': 'No se encontraron experiencias cercanas dentro del radio'},
      ItineraryFailure.emptyCatalog,
    ),
    (
      404,
      {'error': 'No hay experiencias disponibles en el radio seleccionado'},
      ItineraryFailure.emptyCatalog,
    ),
    (
      404,
      {'error': 'Itinerario no encontrado'},
      ItineraryFailure.notFound,
    ),
    (
      422,
      {'codigo': 'PRESUPUESTO_INSUFICIENTE', 'error': 'detalle privado'},
      ItineraryFailure.insufficientBudget,
    ),
    (
      422,
      {'error': 'El presupuesto insuficiente no alcanza para las experiencias'},
      ItineraryFailure.insufficientBudget,
    ),
    (
      400,
      {'error': 'No hay experiencias dentro del presupuesto indicado'},
      ItineraryFailure.insufficientBudget,
    ),
  ]) {
    test(
      'clasifica error de dominio HTTP $status ($expected) sin filtrar texto crudo',
      () async {
        await signIn();
        fetchGeneration = (_) async => response(body, status);
        await expectLater(
          service.generateItinerary(profile, ownItineraryId, origin: origin),
          throwsA(
            failure(expected).having(
              (e) => e.toString(),
              'sin detalle privado',
              isNot(contains('detalle privado')),
            ),
          ),
        );
      },
    );
  }

  test('timeout de generación deja el resultado incierto', () async {
    await signIn();
    final pending = Completer<http.Response>();
    fetchGeneration = (_) => pending.future;
    final fast = SupabaseItineraryService(
      supabaseClient: client,
      authService: auth,
      generationTimeout: const Duration(milliseconds: 100),
    );
    await expectLater(
      fast.generateItinerary(profile, ownItineraryId, origin: origin),
      throwsA(failure(ItineraryFailure.outcomeUnknown)),
    );
    pending.complete(response({}, 200));
    expect(requests.where((r) => r.url.path.contains('/functions/')).length, 1);
  });

  test('pérdida de conexión al generar recibe un resultado incierto', () async {
    await signIn();
    fetchGeneration = (_) async =>
        throw http.ClientException('detalle privado');
    await expectLater(
      service.generateItinerary(profile, ownItineraryId, origin: origin),
      throwsA(failure(ItineraryFailure.outcomeUnknown)),
    );
  });

  test('lectura posterior exige coincidencia del UUID y propietario', () async {
    await signIn();
    fetchItineraries = (request) async {
      expect(request.url.queryParameters['id'], 'eq.$ownItineraryId');
      expect(request.url.queryParameters['usuario_id'], 'eq.$testProfileId');
      return response([itineraryFixture()]);
    };
    expect(
      (await service.getOwnItinerary(profile, ownItineraryId))?.id,
      ownItineraryId,
    );
    fetchItineraries = (_) async =>
        response([itineraryFixture(id: secondItineraryId)]);
    await expectLater(
      service.getOwnItinerary(profile, ownItineraryId),
      throwsA(failure(ItineraryFailure.invalidResponse)),
    );
    fetchItineraries = (_) async =>
        response([itineraryFixture(owner: otherProfileId)]);
    await expectLater(
      service.getOwnItinerary(profile, ownItineraryId),
      throwsA(failure(ItineraryFailure.invalidResponse)),
    );
  });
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

  test('createDraft rechaza fecha de inicio pasada según hora local sin HTTP', () async {
    await signIn();
    final lateService = SupabaseItineraryService(
      supabaseClient: client,
      authService: auth,
      clock: () => DateTime(2026, 12, 1, 23, 30),
    );
    await expectLater(
      lateService.createDraft(profile, draft),
      throwsA(failure(ItineraryFailure.invalidDates)),
    );
    expect(
      requests.where((r) => r.url.path.endsWith('/itinerarios')),
      isEmpty,
    );
  });

  test('deleteOwnItineraries envía DELETE filtrado por usuario y confirma IDs', () async {
    await signIn();
    http.Request? captured;
    fetchItineraries = (request) async {
      captured = request;
      return response([
        {'id': ownItineraryId},
        {'id': secondItineraryId},
      ]);
    };
    final deleted = await service.deleteOwnItineraries(profile, [
      ownItineraryId,
      secondItineraryId,
      ownItineraryId,
    ]);
    expect(deleted, [ownItineraryId, secondItineraryId]);
    expect(captured, isNotNull);
    expect(captured!.method, 'DELETE');
    expect(captured!.url.queryParameters['usuario_id'], 'eq.$testProfileId');
    expect(
      captured!.url.queryParameters['id'],
      'in.("$ownItineraryId","$secondItineraryId")',
    );
    expect(captured!.url.queryParameters['select'], 'id');
    expect(
      captured!.headers['Authorization'],
      'Bearer ${client.auth.currentSession!.accessToken}',
    );
  });

  test('deleteOwnItineraries valida sesión, UUIDs y lista no vacía sin HTTP', () async {
    await expectLater(
      service.deleteOwnItineraries(profile, [ownItineraryId]),
      throwsA(failure(ItineraryFailure.session)),
    );
    await signIn();
    await expectLater(
      service.deleteOwnItineraries(profile, const []),
      throwsA(failure(ItineraryFailure.requestRejected)),
    );
    await expectLater(
      service.deleteOwnItineraries(profile, const ['no-es-uuid']),
      throwsA(failure(ItineraryFailure.requestRejected)),
    );
    expect(
      requests.where((r) => r.url.path.endsWith('/itinerarios')),
      isEmpty,
    );
  });

  test('deleteOwnItineraries tipa RLS 42501, sesión PGRST301, vacío e ID ajeno', () async {
    await signIn();
    fetchItineraries = (_) async =>
        response({'code': '42501', 'message': 'detalle privado'}, 403);
    await expectLater(
      service.deleteOwnItineraries(profile, [ownItineraryId]),
      throwsA(
        failure(ItineraryFailure.forbidden).having(
          (e) => e.toString(),
          'sin detalle privado',
          isNot(contains('detalle privado')),
        ),
      ),
    );

    fetchItineraries = (_) async =>
        response({'code': 'PGRST301', 'message': 'jwt expired'}, 401);
    await expectLater(
      service.deleteOwnItineraries(profile, [ownItineraryId]),
      throwsA(failure(ItineraryFailure.session)),
    );

    fetchItineraries = (_) async => response([]);
    await expectLater(
      service.deleteOwnItineraries(profile, [ownItineraryId]),
      throwsA(failure(ItineraryFailure.notFound)),
    );

    fetchItineraries = (_) async => response([
      {'id': secondItineraryId},
    ]);
    await expectLater(
      service.deleteOwnItineraries(profile, [ownItineraryId]),
      throwsA(failure(ItineraryFailure.invalidResponse)),
    );

    fetchItineraries = (_) async => response([
      {'id': ownItineraryId},
    ]);
    expect(
      await service.deleteOwnItineraries(profile, [
        ownItineraryId,
        secondItineraryId,
      ]),
      [ownItineraryId],
    );

    fetchItineraries = (_) async => response([
      {'id': ownItineraryId},
      {'id': ownItineraryId},
    ]);
    await expectLater(
      service.deleteOwnItineraries(profile, [
        ownItineraryId,
        secondItineraryId,
      ]),
      throwsA(failure(ItineraryFailure.invalidResponse)),
    );
  });

  test('deleteOwnItineraries maneja errores de red, timeout y logout en vuelo', () async {
    await signIn();
    fetchItineraries = (_) async => throw http.ClientException('detalle privado');
    await expectLater(
      service.deleteOwnItineraries(profile, [ownItineraryId]),
      throwsA(failure(ItineraryFailure.network)),
    );

    final pendingTimeout = Completer<http.Response>();
    fetchItineraries = (_) => pendingTimeout.future;
    final fast = SupabaseItineraryService(
      supabaseClient: client,
      authService: auth,
      dataTimeout: const Duration(milliseconds: 100),
      clock: () => DateTime(2026, 11, 30, 12),
    );
    await expectLater(
      fast.deleteOwnItineraries(profile, [ownItineraryId]),
      throwsA(failure(ItineraryFailure.network)),
    );
    pendingTimeout.complete(response([{'id': ownItineraryId}]));

    final pendingLogout = Completer<http.Response>();
    final started = Completer<void>();
    fetchItineraries = (_) {
      started.complete();
      return pendingLogout.future;
    };
    final result = service.deleteOwnItineraries(profile, [ownItineraryId]);
    final assertion = expectLater(
      result,
      throwsA(failure(ItineraryFailure.session)),
    );
    await started.future;
    await auth.signOut();
    pendingLogout.complete(response([{'id': ownItineraryId}]));
    await assertion;
  });
}

http.Response response(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);
