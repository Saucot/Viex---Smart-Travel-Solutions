import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/commercial_catalog_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/services/commercial_catalog_service.dart';
import 'package:viex/services/supabase_auth_service.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/views/commercial_catalog_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('filtra inactivos e identidad inválida, admite datos incompletos', () {
    expect(
      CommercialPlace.fromRows(commercialRow(1)..['activo'] = false, []),
      isNull,
    );
    expect(
      CommercialPlace.fromRows(commercialRow(1)..['id'] = 'no UUID', []),
      isNull,
    );
    final place = CommercialPlace.fromRows(
      commercialRow(1, category: null, longitude: null),
      [],
    )!;
    expect(place.description, isNull);
    expect(place.category, isNull);
    expect(place.point, isNull);
    expect(place.source, CommercialLocationSource.unavailable);
  });

  test('prioriza domicilio confirmado y público, sin cruzar registros', () {
    final place = CommercialPlace.fromRows(commercialRow(1), [
      commercialAddress(2),
      commercialAddress(1, latitude: 28)..['ubicacion_confirmada'] = false,
      commercialAddress(1, latitude: 30)..['latitud'] = '30',
      commercialAddress(1),
    ])!;
    expect(place.point, (latitude: 26.0, longitude: -104.0));
    expect(place.addressId, commercialId(999));
    expect(place.address, 'Calle de prueba #12, Torreón');
    expect(place.source, CommercialLocationSource.registered);
  });

  test('conserva duplicados de un punto y oculta puntos contradictorios', () {
    final identical = CommercialPlace.fromRows(commercialRow(1), [
      commercialAddress(1),
      commercialAddress(1, id: 998),
    ])!;
    expect(identical.point, isNotNull);
    expect(identical.addressId, isNull);
    final distinct = CommercialPlace.fromRows(commercialRow(1), [
      commercialAddress(1),
      commercialAddress(1, id: 998, longitude: -105),
    ])!;
    expect(distinct.point, isNull);
    expect(distinct.source, CommercialLocationSource.ambiguous);
  });

  test(
    'usa coordenadas existentes sin intercambiar ni sustituir pares inválidos',
    () {
      expect(
        CommercialPlace.fromRows(commercialRow(1), [
          commercialAddress(1, latitude: 91),
        ])!.source,
        CommercialLocationSource.legacy,
      );
      for (final lat in [double.nan, double.infinity, -91.0, -103.0]) {
        expect(
          CommercialPlace.fromRows(commercialRow(1, latitude: lat), [])!.point,
          isNull,
        );
      }
      expect(
        CommercialPlace.fromRows(commercialRow(1, longitude: 181), [])!.point,
        isNull,
      );
    },
  );

  test('lee proyecciones y páginas usando el JWT existente, incluso para domicilios', () async {
    final requests = <http.Request>[];
    final mock = MockClient((request) async {
      requests.add(request);
      final params = request.url.queryParameters;
      final isCommerce = request.url.path.endsWith('/comercios');
      final second = params['offset'] == '100';
      final result = isCommerce
          ? second
                ? [commercialRow(101)]
                : List.generate(100, (i) => commercialRow(i + 1))
          : [
              commercialAddress(
                second
                    ? 101
                    : params['comercio_id']!.contains(commercialId(101))
                    ? 101
                    : 1,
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
      'https://catalog-tests.invalid',
      'sb_publishable_test-only',
      httpClient: mock,
    );
    addTearDown(client.dispose);
    final places = await SupabaseCommercialCatalogService(client)
        .load('fixture-token', isCurrent: () => true);
    expect(places, hasLength(101));
    expect(requests, hasLength(4));
    for (final (index, request) in requests.indexed) {
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Bearer fixture-token');
      expect(request.headers['apikey'], 'sb_publishable_test-only');
      final params = request.url.queryParameters;
      final commerce = index.isEven;
      expect(
        params['select'],
        commerce
            ? SupabaseCommercialCatalogService.commercialColumns
            : SupabaseCommercialCatalogService.addressColumns,
      );
      expect(
        params['select'],
        isNot(
          matches(
            r'\*|auth_id|referencias|numero_interior|direccion|email|adeudo|telefono',
          ),
        ),
      );
      expect(params[commerce ? 'activo' : 'ubicacion_confirmada'], 'eq.true');
      expect(params['limit'], '100');
      expect(params['offset'], index == 2 ? '100' : '0');
      if (!commerce) expect(params['comercio_id'], startsWith('in.('));
    }
    expect(places.last.source, CommercialLocationSource.registered);
  });

  test('lee la segunda página de domicilios antes de decidir si un punto es ambiguo', () async {
    final requests = <http.Request>[];
    final mock = MockClient((request) async {
      requests.add(request);
      final rows = request.url.path.endsWith('/comercios')
          ? [commercialRow(1)]
          : request.url.queryParameters['offset'] == '100'
          ? [commercialAddress(1, id: 101, latitude: 35)]
          : List.generate(100, (i) => commercialAddress(1, id: i + 1));
      return http.Response(
        jsonEncode(rows),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    final client = SupabaseClient(
      'https://catalog-tests.invalid',
      'sb_publishable_test-only',
      httpClient: mock,
    );
    addTearDown(client.dispose);
    final places = await SupabaseCommercialCatalogService(client)
        .load('fixture-token', isCurrent: () => true);
    expect(requests, hasLength(3));
    expect(places.single.source, CommercialLocationSource.ambiguous);
    expect(places.single.point, isNull);
  });

  test('si la segunda tabla no está autorizada se propaga el error', () async {
    final mock = MockClient((request) async {
      final commerce = request.url.path.endsWith('/comercios');
      return http.Response(
        jsonEncode(
          commerce
              ? [commercialRow(1)]
              : {'code': '42501', 'message': 'fixture'},
        ),
        commerce ? 200 : 403,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    });
    final client = SupabaseClient(
      'https://catalog-tests.invalid',
      'sb_publishable_test-only',
      httpClient: mock,
    );
    addTearDown(client.dispose);
    await expectLater(
      SupabaseCommercialCatalogService(client)
          .load('fixture-token', isCurrent: () => true),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', '42501')),
    );
  });

  test(
    'paginación cancelada durante la consulta de domicilios descarta resultados parciales',
    () async {
      var active = true;
      final requests = <http.Request>[];
      final mock = MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/comercios')) {
          return http.Response(
            jsonEncode([commercialRow(1)]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        // Invalida la consulta mientras la lectura de domicilios está en vuelo.
        active = false;
        return http.Response(
          jsonEncode(List.generate(100, (i) => commercialAddress(1, id: i + 1))),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      });
      final client = SupabaseClient(
        'https://catalog-tests.invalid',
        'sb_publishable_test-only',
        httpClient: mock,
      );
      addTearDown(client.dispose);
      final places = await SupabaseCommercialCatalogService(client).load(
        'fixture-token',
        isCurrent: () => active,
      );
      expect(places, isEmpty);
      expect(requests, hasLength(2));
    },
  );

  test(
    'ante rechazo JWT renueva una vez el token y conserva la sesión; ante 42501 no renueva',
    () async {
      final place = CommercialPlace.fromRows(
        commercialRow(1, name: 'Café renovado'),
        [],
      )!;
      final backend = FakeCommercialCatalog([place]);
      final source = FakeAuthService()
        ..user = testAuthUser
        ..token = (() async => 'expired-jwt')
        ..refresh = (() async => 'fresh-jwt');
      final auth = AuthController(source);
      var jwtFailures = 0;
      backend.tokenHandler = (token) async {
        if (token == 'expired-jwt') {
          jwtFailures++;
          throw const PostgrestException(message: 'JWT expired', code: 'PGRST303');
        }
        return [place];
      };
      final catalog = CommercialCatalogController(auth, backend);
      addTearDown(source.close);
      addTearDown(auth.dispose);
      addTearDown(catalog.dispose);
      await flush();

      expect(jwtFailures, 1);
      expect(source.refreshCalls, 1);
      expect(backend.tokens, ['expired-jwt', 'fresh-jwt']);
      expect(catalog.places, [place]);
      expect(catalog.error, isNull);
      expect(auth.status, AuthStatus.authenticated);

      // 42501 no solicita forceRefresh y distingue falta de permisos.
      backend.tokenHandler = (_) async =>
          throw const PostgrestException(message: 'forbidden', code: '42501');
      await catalog.refresh();
      expect(source.refreshCalls, 1);
      expect(catalog.places, isEmpty);
      expect(catalog.loaded, false);
      expect(catalog.error, contains('no tiene acceso'));

      // JWT persistente tras un único refresh: limpia catálogo sin destruir sesión Auth.
      backend.tokenHandler = (_) async =>
          throw const PostgrestException(message: 'bad jwt', code: 'PGRST301');
      await catalog.refresh();
      expect(source.refreshCalls, 2);
      expect(catalog.places, isEmpty);
      expect(catalog.loaded, false);
      expect(catalog.error, contains('no pudo validarse'));
      expect(auth.status, AuthStatus.authenticated);
    },
  );

  test(
    'si el refresh ante JWT expirado falla por red conserva sesión y catálogo; si falla por sesión invalida Auth',
    () async {
      final place = CommercialPlace.fromRows(
        commercialRow(1, name: 'Café previo'),
        [],
      )!;
      final backend = FakeCommercialCatalog([place]);
      final source = FakeAuthService()..user = testAuthUser;
      final auth = AuthController(source);
      final catalog = CommercialCatalogController(auth, backend);
      addTearDown(source.close);
      addTearDown(auth.dispose);
      addTearDown(catalog.dispose);
      await flush();
      expect(catalog.places, [place]);

      backend.tokenHandler = (_) async =>
          throw const PostgrestException(message: 'expired', code: '401');
      source.refresh = () async =>
          throw const AuthServiceException(AuthFailure.network);
      await catalog.refresh();
      expect(auth.status, AuthStatus.authenticated);
      expect(catalog.places, [place]);
      expect(catalog.loaded, true);
      expect(catalog.error, contains('Revisa tu conexión'));

      source.refresh = () async =>
          throw const AuthServiceException(AuthFailure.sessionExpired);
      await catalog.refresh();
      await flush();
      expect(auth.status, AuthStatus.error);
      expect(catalog.available, false);
      expect(catalog.places, isEmpty);
      expect(catalog.loaded, false);
    },
  );

  test('carga una vez por perfil y descarta una respuesta anterior al cambiar de cuenta', () async {
    final old = Completer<List<CommercialPlace>>();
    final alpha = CommercialPlace.fromRows(
      commercialRow(1, name: 'Anterior'),
      [],
    )!;
    final beta = CommercialPlace.fromRows(
      commercialRow(2, name: 'Café Nuevo'),
      [commercialAddress(2)],
    )!;
    final backend = FakeCommercialCatalog([beta])..handler = () => old.future;
    final source = FakeAuthService()..user = testAuthUser;
    final auth = AuthController(source);
    final catalog = CommercialCatalogController(auth, backend);
    addTearDown(source.close);
    addTearDown(auth.dispose);
    addTearDown(catalog.dispose);
    await flush();
    expect(catalog.loading, true);
    await catalog.refresh();
    expect(backend.requests, 1);

    backend.handler = null;
    source.emit(
      const AuthUser(id: otherAuthId, email: 'other@example.invalid'),
    );
    await flush();
    old.complete([alpha]);
    await flush();
    expect(catalog.places, [beta]);
    expect(catalog.matching('cafe NUEVO', 'CAFETERIA'), [beta]);
    expect(catalog.matching('TORREON', null), [beta]);
    expect(catalog.matching('nada', null), isEmpty);
    expect(catalog.find(beta.id), beta);
    expect(catalog.find(alpha.id), isNull);

    backend.handler = () async => throw const FormatException('fixture');
    await catalog.refresh();
    expect(catalog.error, isNotNull);
    expect(catalog.places, [beta]);
    backend.handler = () async =>
        throw const PostgrestException(message: 'fixture', code: '42501');
    await catalog.refresh();
    expect(catalog.error, contains('no tiene acceso'));
    expect(catalog.places, isEmpty);

    backend.handler = null;
    final moved = CommercialPlace.fromRows(commercialRow(2), [
      commercialAddress(2, latitude: 20),
    ])!;
    backend.places = [moved];
    await catalog.refresh();
    expect(catalog.find(beta.id)?.point?.latitude, 20);
    backend.places = [];
    await catalog.refresh();
    expect(catalog.loaded, true);
    expect(catalog.places, isEmpty);
    await auth.signOut();
    expect(catalog.available, false);
    expect(catalog.loaded, false);
    expect(catalog.places, isEmpty);
  });

  test(
    'distancias en línea recta, frescura y precisión independiente del permiso',
    () {
      final now = DateTime.utc(2026, 11, 27);
      DeviceLocation position(DateTime time, double? accuracy) =>
          DeviceLocation(
            latitude: 0,
            longitude: 0,
            horizontalAccuracy: accuracy,
            timestamp: time,
            accuracyStatus: DeviceLocationAccuracy.approximate,
          );
      final origin = CommercialPlace.fromRows(
        commercialRow(1, latitude: 0, longitude: 0),
        [],
      )!;
      final east = CommercialPlace.fromRows(
        commercialRow(2, latitude: 0, longitude: 1),
        [],
      )!;
      final invalid = CommercialPlace.fromRows(
        commercialRow(3, latitude: null),
        [],
      )!;
      final sample = position(now, 500);
      expect(usableCommercialPosition(sample, now), true);
      expect(usableCommercialPosition(position(now, 1100), now), false);
      expect(usableCommercialPosition(position(now, null), now), false);
      expect(
        usableCommercialPosition(
          position(now.add(const Duration(seconds: 1)), 1),
          now,
        ),
        false,
      );
      expect(
        usableCommercialPosition(
          position(now.subtract(const Duration(minutes: 2)), 1),
          now,
        ),
        false,
      );
      final distances = commercialDistances([east, invalid, origin], sample);
      expect(distances.map((item) => item.place), [origin, east]);
      expect(distances.first.meters, 0);
      expect(distances.last.meters, closeTo(111195, 350));
      expect(commercialDistanceLabel(999.9), '999 m');
      expect(commercialDistanceLabel(1000), '1.0 km');
    },
  );

  test(
    'selección determinista de Inicio favorece diversidad, ubicación registrada y completitud sin eliminar homónimos',
    () {
      CommercialPlace make(
        int id,
        String name, {
        String? category,
        String? description,
        double? lat,
        List<Map<String, Object?>> addresses = const [],
      }) => CommercialPlace.fromRows(
        commercialRow(id, name: name, category: category, latitude: lat)
          ..['descripcion'] = description,
        addresses,
      )!;

      final cafeA = make(
        1,
        'Café Norte',
        category: 'Cafetería',
        description: 'Tostado artesanal',
        lat: 25,
        addresses: [commercialAddress(1)],
      );
      final cafeB = make(
        2,
        'Café Sur',
        category: 'Cafeterias',
        description: 'Expreso local',
        lat: 25,
        addresses: [commercialAddress(2)],
      );
      final museoLegacy = make(
        3,
        'Museo Regional',
        category: 'Museos',
        lat: 25,
      );
      final museoRegistrado = make(
        4,
        'Museo del Desierto',
        category: 'Cultura',
        description: 'Exhibiciones permanentes',
        lat: 25,
        addresses: [commercialAddress(4)],
      );
      final parqueSinUbicacion = make(
        5,
        'Parque Central',
        category: 'Parque',
        description: 'Área verde',
        lat: null,
      );
      final restaurante = make(
        6,
        'Cocina Lagunera',
        category: 'Restaurante',
        description: 'Platillos típicos',
        lat: 25,
        addresses: [commercialAddress(6)],
      );

      final selected = selectFeaturedCommercialPlaces(
        [
          parqueSinUbicacion,
          cafeB,
          museoLegacy,
          cafeA,
          restaurante,
          museoRegistrado,
        ],
        limit: 3,
        categoryGroupOf: commercialCategoryGroupKey,
      );

      expect(selected.map((p) => p.id), [
        cafeA.id,
        restaurante.id,
        museoRegistrado.id,
      ]);

      // Homónimos con distinto UUID se conservan todos y se desempata por UUID estable.
      final hom1 = make(
        10,
        'Nevería Centro',
        category: 'Heladería',
        lat: 25,
        addresses: [commercialAddress(10)],
      );
      final hom2 = make(
        11,
        'Nevería Centro',
        category: 'Heladería',
        lat: 25,
        addresses: [
          commercialAddress(11)..['calle'] = 'Av. Morelos',
        ],
      );
      final homSelected = selectFeaturedCommercialPlaces(
        [hom2, hom1],
        limit: 3,
        categoryGroupOf: commercialCategoryGroupKey,
      );
      expect(homSelected.map((p) => p.id), [hom1.id, hom2.id]);
      expect(
        duplicateCommercialNames([hom1, hom2]),
        contains(commercialSearchKey('Nevería Centro')),
      );
      expect(hom1.publicLocationHint, 'Calle de prueba #12, Torreón');
      expect(hom2.publicLocationHint, 'Av. Morelos #12, Torreón');

      // Cuando el domicilio solo tiene municipio (sin calle), conserva el municipio como referencia pública.
      final onlyMunicipality = make(
        12,
        'Tienda Rural',
        category: 'Artesanías',
        addresses: [
          commercialAddress(12)
            ..['calle'] = ''
            ..['numero_exterior'] = ''
            ..['municipio'] = 'Gómez Palacio',
        ],
      );
      expect(onlyMunicipality.address, 'Gómez Palacio');
      expect(onlyMunicipality.municipality, 'Gómez Palacio');
      expect(onlyMunicipality.publicLocationHint, 'Gómez Palacio');
    },
  );

  test(
    'búsqueda comercial incluye descripción sin distinción de acentos e iconografía cubre variantes ortográficas',
    () async {
      final described = CommercialPlace.fromRows(
        commercialRow(1, name: 'Galería Laguna', category: 'Cultura')
          ..['descripcion'] = 'Exposición de fotografía y escultura contemporánea',
        [],
      )!;
      final backend = FakeCommercialCatalog([described]);
      final source = FakeAuthService()..user = testAuthUser;
      final auth = AuthController(source);
      final catalog = CommercialCatalogController(auth, backend);
      addTearDown(source.close);
      addTearDown(auth.dispose);
      addTearDown(catalog.dispose);
      await flush();

      expect(catalog.matching('fotografia', null), [described]);
      expect(catalog.matching('CONTEMPORANEA', 'cultura'), [described]);

      final expectedIcons = <String?, IconData>{
        'Museo': Icons.museum_outlined,
        'Cultura y Galerías': Icons.museum_outlined,
        'Heladería': Icons.icecream_outlined,
        'Neveria y postres': Icons.icecream_outlined,
        'Cafetería': Icons.coffee_outlined,
        'Cafe de especialidad': Icons.coffee_outlined,
        'Vida nocturna': Icons.nightlife_outlined,
        'Cerveceria artesanal': Icons.nightlife_outlined,
        'Gastronomía': Icons.restaurant_outlined,
        'Restaurante regional': Icons.restaurant_outlined,
        'Alojamiento': Icons.bed_outlined,
        'Hotel boutique': Icons.bed_outlined,
        'Naturaleza': Icons.park_outlined,
        'Ecoturismo y parques': Icons.park_outlined,
        'Artesanías': Icons.shopping_bag_outlined,
        'Compras locales': Icons.shopping_bag_outlined,
        'Entretenimiento': Icons.theater_comedy_outlined,
        'Cine y teatro': Icons.theater_comedy_outlined,
        'Otro giro desconocido': Icons.storefront_outlined,
        null: Icons.storefront_outlined,
      };
      for (final entry in expectedIcons.entries) {
        expect(
          commercialCategoryIcon(entry.key),
          entry.value,
          reason: 'Categoría: ${entry.key}',
        );
      }
    },
  );

  test(
    'ItineraryController.load(selectSingle: true) no sobrescribe una selección explícita en vuelo',
    () async {
      final first = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Viaje inicial'),
      );
      final second = UserItinerary.fromJson(
        itineraryFixture(id: secondItineraryId, name: 'Viaje elegido'),
      );
      final source = FakeAuthService()..user = testAuthUser;
      final auth = AuthController(source);
      final budget = BudgetController();
      final service = FakeItineraryService()
        ..fetch = () async => [first, second];
      final controller = ItineraryController(
        authController: auth,
        budgetController: budget,
        itineraryService: service,
      );
      addTearDown(source.close);
      addTearDown(auth.dispose);
      addTearDown(budget.dispose);
      addTearDown(controller.dispose);
      await flush();

      // Carga inicial con dos viajes sin selección previa.
      await controller.load();
      expect(controller.selected, isNull);

      // Nueva carga con selectSingle: true en vuelo; el usuario selecciona explícitamente
      // `second` antes de que llegue la respuesta, y la carga tardía conserva esa selección.
      final pending = Completer<List<UserItinerary>>();
      service.fetch = () => pending.future;
      final inFlight = controller.load(selectSingle: true);
      expect(controller.selectItinerary(second.id), true);
      pending.complete([first, second]);
      await inFlight;
      expect(controller.selected?.id, second.id);
    },
  );
}
