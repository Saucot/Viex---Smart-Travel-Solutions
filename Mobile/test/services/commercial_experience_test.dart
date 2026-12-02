import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/commercial_catalog_controller.dart';
import 'package:viex/controllers/commercial_catalog_lifecycle_binding.dart';
import 'package:viex/controllers/commercial_experience_controller.dart';
import 'package:viex/models/commercial_experience.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/commercial_experience_service.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/commercial_experience_fixture.dart';

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('CommercialExperience model', () {
    test('parsea experiencias gratuitas y de pago en MXN desde num y String', () {
      final freeNum = CommercialExperience.fromRow(
        experienceRow(1, comercio: 1, title: '  Cata abierta ', cost: 0),
      )!;
      expect(freeNum.id, experienceId(1));
      expect(freeNum.comercioId, commercialId(1));
      expect(freeNum.title, 'Cata abierta');
      expect(freeNum.estimatedCost, 0.0);
      expect(freeNum.isFree, isTrue);
      expect(freeNum.costLabel, 'Gratuito');

      final freeStr = CommercialExperience.fromRow(
        experienceRow(2, comercio: 1, cost: '0.00'),
      )!;
      expect(freeStr.isFree, isTrue);
      expect(freeStr.costLabel, 'Gratuito');

      final paidNum = CommercialExperience.fromRow(
        experienceRow(3, comercio: 1, cost: 185.5),
      )!;
      expect(paidNum.isFree, isFalse);
      expect(paidNum.estimatedCost, 185.5);
      expect(paidNum.costLabel, '\$185.50 MXN');

      final paidStr = CommercialExperience.fromRow(
        experienceRow(4, comercio: 2, cost: '240.00', description: '  Detalle  '),
      )!;
      expect(paidStr.isFree, isFalse);
      expect(paidStr.estimatedCost, 240.0);
      expect(paidStr.costLabel, '\$240.00 MXN');
      expect(paidStr.description, 'Detalle');

      final same = CommercialExperience.fromRow(
        experienceRow(1, comercio: 1, title: 'Cata abierta', cost: 0.0),
      )!;
      expect(freeNum, same);
      expect(freeNum.hashCode, same.hashCode);
    });

    test('rechaza UUIDs, textos o costos inválidos y tolera descripción vacía', () {
      expect(
        CommercialExperience.fromRow(
          experienceRow(1, comercio: 1)..['id'] = 'no-uuid',
        ),
        isNull,
      );
      expect(
        CommercialExperience.fromRow(
          experienceRow(1, comercio: 1)..['comercio_id'] = 'no-uuid',
        ),
        isNull,
      );
      expect(
        CommercialExperience.fromRow(
          experienceRow(1, comercio: 1, title: '   '),
        ),
        isNull,
      );
      expect(
        CommercialExperience.fromRow(
          experienceRow(1, comercio: 1)..['descripcion'] = 123,
        ),
        isNull,
      );
      for (final badCost in [
        null,
        -1,
        -0.01,
        double.nan,
        double.infinity,
        100000000.0,
        'abc',
        '-5',
        '1e5',
        true,
      ]) {
        expect(
          CommercialExperience.fromRow(
            experienceRow(1, comercio: 1, cost: badCost),
          ),
          isNull,
          reason: 'costo inválido: $badCost',
        );
      }

      final noDescription = CommercialExperience.fromRow(
        experienceRow(5, comercio: 1)..['descripcion'] = null,
      )!;
      expect(noDescription.description, isEmpty);
    });
  });

  group('SupabaseCommercialExperienceService', () {
    test(
      'consume catalogo_experiencias_elegibles con paginación por p_after_id y orden determinista',
      () async {
        final requests = <http.Request>[];
        final bodies = <Map<String, dynamic>>[];
        final mock = MockClient((request) async {
          requests.add(request);
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          bodies.add(body);
          final afterId = body['p_after_id'];
          final result = afterId == null
              ? List.generate(
                  100,
                  (i) => experienceRow(
                    i + 1,
                    comercio: 1,
                    title: 'Experiencia ${i + 1}',
                    cost: i == 0 ? 0 : 120.5,
                  ),
                )
              : [
                  experienceRow(
                    101,
                    comercio: 2,
                    title: 'Ágora Nocturna',
                    cost: '350.00',
                  ),
                ];
          return http.Response(
            jsonEncode(result),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        });
        final client = SupabaseClient(
          'https://experience-tests.invalid',
          'sb_publishable_test-only',
          httpClient: mock,
        );
        addTearDown(client.dispose);

        final items = await SupabaseCommercialExperienceService(
          client,
        ).load('fixture-token', isCurrent: () => true);

        expect(items, hasLength(101));
        expect(requests, hasLength(2));
        for (final request in requests) {
          expect(request.method, 'POST');
          expect(
            request.url.path,
            endsWith('/rpc/${SupabaseCommercialExperienceService.rpcName}'),
          );
          expect(request.headers['authorization'], 'Bearer fixture-token');
          expect(request.headers['apikey'], 'sb_publishable_test-only');
        }
        expect(bodies[0], {
          'p_comercio_id': null,
          'p_limit': 100,
          'p_after_id': null,
        });
        expect(bodies[1], {
          'p_comercio_id': null,
          'p_limit': 100,
          'p_after_id': experienceId(100),
        });
        // Orden alfabético sin acentos: 'Ágora Nocturna' va primero.
        expect(items.first.title, 'Ágora Nocturna');
        expect(items.first.costLabel, '\$350.00 MXN');
        expect(items.any((e) => e.id == experienceId(1) && e.isFree), isTrue);
      },
    );

    test(
      'filtra por p_comercio_id, descarta filas de otro comercio y omite UUID inválido',
      () async {
        final bodies = <Map<String, dynamic>>[];
        final mock = MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode([
              experienceRow(1, comercio: 1, title: 'Propia', cost: 0),
              experienceRow(2, comercio: 2, title: 'Ajena', cost: 100),
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        });
        final client = SupabaseClient(
          'https://experience-tests.invalid',
          'sb_publishable_test-only',
          httpClient: mock,
        );
        addTearDown(client.dispose);

        final service = SupabaseCommercialExperienceService(client);
        final invalid = await service.load(
          'fixture-token',
          comercioId: 'invalido',
          isCurrent: () => true,
        );
        expect(invalid, isEmpty);
        expect(bodies, isEmpty);

        final items = await service.load(
          'fixture-token',
          comercioId: commercialId(1),
          isCurrent: () => true,
        );
        expect(bodies.single, {
          'p_comercio_id': commercialId(1),
          'p_limit': 100,
          'p_after_id': null,
        });
        expect(items.map((e) => e.title), ['Propia']);
      },
    );

    test(
      'cancela paginación obsoleta, detiene cursores repetidos y propaga 42501',
      () async {
        var active = true;
        var calls = 0;
        final cancelMock = MockClient((request) async {
          calls++;
          active = false;
          return http.Response(
            jsonEncode(
              List.generate(100, (i) => experienceRow(i + 1, comercio: 1)),
            ),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        });
        final cancelClient = SupabaseClient(
          'https://experience-tests.invalid',
          'sb_publishable_test-only',
          httpClient: cancelMock,
        );
        addTearDown(cancelClient.dispose);
        expect(
          await SupabaseCommercialExperienceService(
            cancelClient,
          ).load('fixture-token', isCurrent: () => active),
          isEmpty,
        );
        expect(calls, 1);

        var repeatCalls = 0;
        final repeatMock = MockClient((request) async {
          repeatCalls++;
          return http.Response(
            jsonEncode(
              List.generate(100, (i) => experienceRow(i + 1, comercio: 1)),
            ),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        });
        final repeatClient = SupabaseClient(
          'https://experience-tests.invalid',
          'sb_publishable_test-only',
          httpClient: repeatMock,
        );
        addTearDown(repeatClient.dispose);
        final repeated = await SupabaseCommercialExperienceService(
          repeatClient,
        ).load('fixture-token', isCurrent: () => true);
        expect(repeated, hasLength(100));
        expect(repeatCalls, 2);

        final forbiddenClient = SupabaseClient(
          'https://experience-tests.invalid',
          'sb_publishable_test-only',
          httpClient: MockClient(
            (request) async => http.Response(
              jsonEncode({'code': '42501', 'message': 'forbidden'}),
              403,
              headers: {'content-type': 'application/json'},
              request: request,
            ),
          ),
        );
        addTearDown(forbiddenClient.dispose);
        await expectLater(
          SupabaseCommercialExperienceService(
            forbiddenClient,
          ).load('fixture-token', isCurrent: () => true),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '42501'),
          ),
        );
      },
    );
  });

  group('CommercialExperienceController', () {
    test(
      'renueva JWT una sola vez ante rechazo, distingue 42501 y preserva sesión Auth',
      () async {
        final exp = experienceFixture(1, comercio: 1, title: 'Cata renovada');
        final service = FakeCommercialExperienceService([exp]);
        final authSource = FakeAuthService()
          ..user = testAuthUser
          ..token = (() async => 'expired-jwt')
          ..refresh = (() async => 'fresh-jwt');
        final auth = AuthController(authSource);
        service.tokenHandler = (token, comercioId) async {
          if (token == 'expired-jwt') {
            throw const PostgrestException(
              message: 'JWT expired',
              code: 'PGRST303',
            );
          }
          return [exp];
        };
        final controller = CommercialExperienceController(auth, service);
        addTearDown(() async {
          controller.dispose();
          auth.dispose();
          await authSource.close();
        });
        await flush();

        expect(authSource.refreshCalls, 1);
        expect(service.tokens, ['expired-jwt', 'fresh-jwt']);
        expect(controller.experiences, [exp]);
        expect(controller.error, isNull);
        expect(auth.status, AuthStatus.authenticated);

        // 42501 no dispara forceRefresh y limpia datos.
        service.tokenHandler = (_, _) async =>
            throw const PostgrestException(message: 'denied', code: '42501');
        await controller.refresh(force: true);
        expect(authSource.refreshCalls, 1);
        expect(controller.experiences, isEmpty);
        expect(controller.loaded, isFalse);
        expect(controller.error, contains('no tiene acceso'));

        // Error de red durante refresh conserva sesión y catálogo previo.
        service.tokenHandler = null;
        await controller.refresh(force: true);
        expect(controller.experiences, [exp]);

        service.tokenHandler = (_, _) async =>
            throw const PostgrestException(message: 'expired', code: '401');
        authSource.refresh = () async =>
            throw const AuthServiceException(AuthFailure.network);
        await controller.refresh(force: true);
        expect(auth.status, AuthStatus.authenticated);
        expect(controller.experiences, [exp]);
        expect(controller.error, contains('Revisa tu conexión'));

        // Sesión expirada al refrescar invalida Auth y limpia experiencias.
        authSource.refresh = () async =>
            throw const AuthServiceException(AuthFailure.sessionExpired);
        await controller.refresh(force: true);
        await flush();
        expect(auth.status, AuthStatus.error);
        expect(controller.available, isFalse);
        expect(controller.experiences, isEmpty);
        expect(controller.loaded, isFalse);
      },
    );

    test(
      'descarta respuestas obsoletas al cambiar de cuenta o de establecimiento',
      () async {
        final slowAccountA = Completer<List<CommercialExperience>>();
        final expA = experienceFixture(1, comercio: 1, title: 'Cuenta A');
        final expB = experienceFixture(2, comercio: 2, title: 'Cuenta B');
        final service = FakeCommercialExperienceService([expB])
          ..handler = (_) => slowAccountA.future;
        final authSource = FakeAuthService()..user = testAuthUser;
        final auth = AuthController(authSource);
        final controller = CommercialExperienceController(auth, service);
        addTearDown(() async {
          controller.dispose();
          auth.dispose();
          await authSource.close();
        });
        await flush();
        expect(controller.loading, isTrue);

        service.handler = null;
        authSource.emit(
          const AuthUser(id: otherAuthId, email: 'other@example.invalid'),
        );
        await flush();
        slowAccountA.complete([expA]);
        await flush();
        expect(controller.experiences, [expB]);

        // Cambio rápido de establecimiento en detalle: A tarda más que B.
        final slowPlace1 = Completer<List<CommercialExperience>>();
        final expPlace1 = experienceFixture(
          10,
          comercio: 1,
          title: 'Exp Comercio 1',
        );
        final expPlace2 = experienceFixture(
          20,
          comercio: 2,
          title: 'Exp Comercio 2',
        );
        service.handler = (comercioId) {
          if (comercioId == commercialId(1)) return slowPlace1.future;
          return Future.value([expPlace2]);
        };
        final pending1 = controller.loadForPlace(commercialId(1));
        await flush();
        expect(controller.activeComercioId, commercialId(1));
        expect(controller.placeLoading, isTrue);

        await controller.loadForPlace(commercialId(2));
        expect(controller.activeComercioId, commercialId(2));
        expect(controller.placeExperiences, [expPlace2]);

        slowPlace1.complete([expPlace1]);
        await pending1;
        await flush();
        expect(controller.activeComercioId, commercialId(2));
        expect(controller.placeExperiences, [expPlace2]);

        // Cierre de sesión limpia ambos estados.
        await auth.signOut();
        expect(controller.available, isFalse);
        expect(controller.experiences, isEmpty);
        expect(controller.placeExperiences, isEmpty);
        expect(controller.activeComercioId, isNull);
      },
    );

    testWidgets(
      'reutiliza la revalidación periódica del catálogo sin timers propios y retira experiencias de comercios no elegibles',
      (tester) async {
        var now = DateTime.utc(2026, 11, 29, 12);
        final place1 = CommercialPlace.fromRows(
          commercialRow(1, name: 'Café Uno'),
          [commercialAddress(1)],
        )!;
        final place2 = CommercialPlace.fromRows(
          commercialRow(2, name: 'Museo Dos', category: 'Cultura'),
          [commercialAddress(2)],
        )!;
        final exp1 = experienceFixture(
          1,
          comercio: 1,
          title: 'Cata de café',
          cost: 0,
        );
        final exp2 = experienceFixture(
          2,
          comercio: 2,
          title: 'Visita nocturna',
          cost: 120,
        );
        final exp2Updated = experienceFixture(
          2,
          comercio: 2,
          title: 'Visita nocturna especial',
          cost: 150,
        );

        final catalogBackend = FakeCommercialCatalog([place1, place2]);
        final experienceBackend = FakeCommercialExperienceService([exp1, exp2]);
        final authSource = FakeAuthService()..user = testAuthUser;
        final auth = AuthController(authSource);
        final catalog = CommercialCatalogController(
          auth,
          catalogBackend,
          clock: () => now,
          minRevalidateInterval: const Duration(seconds: 30),
        );
        final experiences = CommercialExperienceController(
          auth,
          experienceBackend,
          catalog: catalog,
        );
        final lifecycle = CommercialCatalogLifecycleBinding(
          catalog,
          periodicInterval: const Duration(minutes: 3),
        );
        addTearDown(() async {
          lifecycle.dispose();
          experiences.dispose();
          catalog.dispose();
          auth.dispose();
          await authSource.close();
        });

        await tester.pump();
        // Carga inicial: 1 consulta de catálogo y 1 de experiencias, sin duplicados.
        expect(catalogBackend.requests, 1);
        expect(experienceBackend.requests, 1);
        expect(experiences.experiences, [exp1, exp2]);

        // Abrir detalle de comercio 1.
        await experiences.loadForPlace(place1.id);
        expect(experiences.placeExperiences, [exp1]);
        expect(experienceBackend.requests, 2);

        // Comercio 1 pierde elegibilidad y llega la revalidación periódica del catálogo (3 min).
        catalogBackend.places = [place2];
        experienceBackend.experiences = [exp2Updated];
        now = now.add(const Duration(minutes: 3));
        await tester.pump(const Duration(minutes: 3));

        expect(catalogBackend.requests, 2);
        expect(experienceBackend.requests, 3);
        expect(experiences.experiences, [exp2Updated]);
        expect(experiences.placeExperiences, isEmpty);
        expect(experiences.placeLoaded, isFalse);

        // Al abrir detalle de comercio 2 y revalidar al volver de segundo plano,
        // también se actualiza el detalle de comercio 2.
        await experiences.loadForPlace(place2.id);
        expect(experiences.placeExperiences, [exp2Updated]);
        final callsBeforeResume = experienceBackend.requests;

        final exp2Second = experienceFixture(
          3,
          comercio: 2,
          title: 'Taller gratuito',
          cost: 0,
        );
        experienceBackend.experiences = [exp2Updated, exp2Second];
        now = now.add(const Duration(seconds: 45));
        lifecycle.didChangeAppLifecycleState(AppLifecycleState.paused);
        lifecycle.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();

        expect(experienceBackend.requests, callsBeforeResume + 2);
        expect(experiences.experiences, [exp2Updated, exp2Second]);
        expect(experiences.placeExperiences, [exp2Updated, exp2Second]);

        // Si todos los comercios pierden elegibilidad, las experiencias se retiran inmediatamente.
        catalogBackend.places = const [];
        now = now.add(const Duration(minutes: 3));
        await tester.pump(const Duration(minutes: 3));
        expect(experiences.experiences, isEmpty);
        expect(experiences.placeExperiences, isEmpty);
        expect(experiences.loaded, isTrue);

        lifecycle.dispose();
      },
    );

    testWidgets(
      'comercio recientemente incorporado: refreshWithCatalog y refresh(force: true) actualizan catálogo antes de filtrar (H-04)',
      (tester) async {
        final place1 = CommercialPlace.fromRows(
          commercialRow(1, name: 'Café Uno'),
          [commercialAddress(1)],
        )!;
        final place2New = CommercialPlace.fromRows(
          commercialRow(2, name: 'Galería Nueva', category: 'Arte'),
          [commercialAddress(2)],
        )!;
        final exp1 = experienceFixture(1, comercio: 1, title: 'Cata inicial');
        final exp2New = experienceFixture(
          2,
          comercio: 2,
          title: 'Recorrido inaugural',
          cost: 240,
        );

        final catalogBackend = FakeCommercialCatalog([place1]);
        final experienceBackend = FakeCommercialExperienceService([exp1]);
        final authSource = FakeAuthService()..user = testAuthUser;
        final auth = AuthController(authSource);
        final catalog = CommercialCatalogController(auth, catalogBackend);
        final experiences = CommercialExperienceController(
          auth,
          experienceBackend,
          catalog: catalog,
        );
        addTearDown(() async {
          experiences.dispose();
          catalog.dispose();
          auth.dispose();
          await authSource.close();
        });

        await tester.pump();
        expect(experiences.experiences, [exp1]);

        // B2B incorpora comercio 2 con una experiencia mientras el catálogo local solo tiene place1.
        catalogBackend.places = [place1, place2New];
        experienceBackend.experiences = [exp1, exp2New];

        // refresh(force: true) detecta comercio desconocido en catálogo y lo revalida antes de filtrar.
        await experiences.refresh(force: true);
        expect(catalog.find(place2New.id), isNotNull);
        expect(experiences.experiences, [exp1, exp2New]);

        // Un tercer comercio incorporado tras la última consulta también se integra vía refreshWithCatalog().
        final place3New = CommercialPlace.fromRows(
          commercialRow(3, name: 'Taller Tres', category: 'Artesanías'),
          [commercialAddress(3)],
        )!;
        final exp3New = experienceFixture(
          3,
          comercio: 3,
          title: 'Taller abierto',
          cost: 0,
        );
        catalogBackend.places = [place1, place2New, place3New];
        experienceBackend.experiences = [exp1, exp2New, exp3New];
        final requestsBefore = catalogBackend.requests;
        await experiences.refreshWithCatalog();
        await tester.pump();
        expect(catalogBackend.requests, greaterThan(requestsBefore));
        expect(experiences.experiences, [exp1, exp2New, exp3New]);
      },
    );
  });
}
