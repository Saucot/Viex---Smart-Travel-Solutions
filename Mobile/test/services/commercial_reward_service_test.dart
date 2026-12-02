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
import 'package:viex/controllers/commercial_rewards_controller.dart';
import 'package:viex/controllers/gps_controller.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/commercial_reward.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/commercial_reward_service.dart';
import 'package:viex/services/reward_location_verifier.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/commercial_reward_fixture.dart';
import '../fixtures/device_location_fixture.dart';

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  final nowUtc = DateTime.utc(2026, 12, 1, 12, 0, 0);
  final place1 = CommercialPlace.fromRows(
    commercialRow(1, name: 'Café Laguna'),
    [commercialAddress(1, latitude: 25.54389, longitude: -103.41898)],
  )!;
  final place2 = CommercialPlace.fromRows(
    commercialRow(2, name: 'Museo Regional'),
    [commercialAddress(2, latitude: 25.55000, longitude: -103.42000)],
  )!;

  DeviceLocation validReading({DateTime? timestamp}) => DeviceLocation(
    latitude: 25.54390,
    longitude: -103.41899,
    horizontalAccuracy: 12,
    timestamp: timestamp ?? nowUtc.subtract(const Duration(seconds: 4)),
    accuracyStatus: DeviceLocationAccuracy.precise,
  );

  group('SupabaseCommercialRewardService', () {
    test('consume únicamente las 4 RPC nuevas con parámetros exactos y sin RPCs legadas', () async {
      final requests = <http.Request>[];
      final mock = MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path.endsWith('/rpc/catalogo_cupones_elegibles')) {
          return http.Response(
            jsonEncode([
              couponRow(1, comercio: 1, title: 'Cupón A', requiresRiddle: true),
              couponRow(2, comercio: 99, title: 'Otro comercio'),
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (path.endsWith('/rpc/consultar_acertijo_cercano')) {
          return http.Response(
            jsonEncode('¿De qué año es la torre?'),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (path.endsWith('/rpc/obtener_cupon_cercano')) {
          return http.Response(
            jsonEncode(tokenId(10)),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        if (path.endsWith('/rpc/mis_cupones')) {
          return http.Response(
            jsonEncode([
              userCouponRow(10, coupon: 1, comercio: 1),
              userCouponRow(11, coupon: 2, comercio: 1)..['token_canje'] = 'NO-UUID',
            ]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response('[]', 404, request: request);
      });

      final client = SupabaseClient(
        'https://rewards-tests.invalid',
        'sb_publishable_test-only',
        httpClient: mock,
      );
      addTearDown(client.dispose);

      final service = SupabaseCommercialRewardService(client);
      final coupons = await service.loadEligibleCoupons(
        'jwt-1',
        comercioId: commercialId(1),
        isCurrent: () => true,
      );
      expect(coupons.map((c) => c.id), [couponId(1)]);

      final question = await service.fetchNearbyRiddle(
        'jwt-1',
        couponId: couponId(1),
        latitude: 25.5439,
        longitude: -103.419,
        accuracyMeters: 12.5,
        capturedAtUtc: nowUtc,
      );
      expect(question, '¿De qué año es la torre?');

      final token = await service.claimNearbyCoupon(
        'jwt-1',
        couponId: couponId(1),
        latitude: 25.5439,
        longitude: -103.419,
        accuracyMeters: 12.5,
        capturedAtUtc: nowUtc,
        answer: '1907',
      );
      expect(token, tokenId(10));

      final mine = await service.loadMyCoupons('jwt-1', isCurrent: () => true);
      expect(mine.map((m) => m.tokenCanje), [tokenId(10)]);

      final rpcPaths = requests.map((r) => r.url.path).toList();
      expect(rpcPaths, [
        '/rest/v1/rpc/catalogo_cupones_elegibles',
        '/rest/v1/rpc/consultar_acertijo_cercano',
        '/rest/v1/rpc/obtener_cupon_cercano',
        '/rest/v1/rpc/mis_cupones',
      ]);
      for (final req in requests) {
        expect(req.headers['authorization'], 'Bearer jwt-1');
        expect(req.url.path, isNot(endsWith('/rpc/consultar_acertijo')));
        expect(req.url.path, isNot(endsWith('/rpc/obtener_cupon')));
        expect(req.url.path, isNot(contains('usuarios_cupones')));
        expect(req.url.path, isNot(contains('respuestas_correctas')));
      }
      expect(jsonDecode(requests[0].body), {'p_comercio_id': commercialId(1)});
      expect(jsonDecode(requests[1].body), {
        'p_cupon_id': couponId(1),
        'p_latitud': 25.5439,
        'p_longitud': -103.419,
        'p_precision_m': 12.5,
        'p_capturado_at': '2026-12-01T12:00:00.000Z',
      });
      expect(jsonDecode(requests[2].body), {
        'p_cupon_id': couponId(1),
        'p_latitud': 25.5439,
        'p_longitud': -103.419,
        'p_precision_m': 12.5,
        'p_capturado_at': '2026-12-01T12:00:00.000Z',
        'p_respuesta': '1907',
      });
    });

    test('soporta retorno null en consultar_acertijo_cercano y rechaza token no UUID', () async {
      final mock = MockClient((request) async {
        if (request.url.path.endsWith('/rpc/consultar_acertijo_cercano')) {
          return http.Response(
            'null',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response(
          jsonEncode('VIEX-NO-UUID'),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      });
      final client = SupabaseClient(
        'https://rewards-tests.invalid',
        'sb_publishable_test-only',
        httpClient: mock,
      );
      addTearDown(client.dispose);

      final service = SupabaseCommercialRewardService(client);
      expect(
        await service.fetchNearbyRiddle(
          'jwt-1',
          couponId: couponId(1),
          latitude: 25.54,
          longitude: -103.41,
          accuracyMeters: 10,
          capturedAtUtc: nowUtc,
        ),
        isNull,
      );

      await expectLater(
        service.claimNearbyCoupon(
          'jwt-1',
          couponId: couponId(1),
          latitude: 25.54,
          longitude: -103.41,
          accuracyMeters: 10,
          capturedAtUtc: nowUtc,
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('CommercialRewardsController', () {
    test('flujo con acertijo revalida GPS dos veces, maneja RESPUESTA_INCORRECTA, obtiene token idempotente y actualiza Mis cupones', () async {
      final authSource = FakeAuthService()..user = testAuthUser;
      final auth = AuthController(authSource);
      final catalogBackend = FakeCommercialCatalog([place1]);
      final catalog = CommercialCatalogController(auth, catalogBackend);

      final coupon = couponFixture(1, comercio: 1, requiresRiddle: true);
      final rewardService = FakeCommercialRewardService(
        coupons: [coupon],
        riddleQuestion: '¿Qué ciudad forma la Comarca?',
      );
      var gpsCount = 0;
      final locationService = FakeDeviceLocationService();
      final gps = GpsController(locationService);
      final verifier = RewardLocationVerifier(
        gpsController: gps,
        now: () => nowUtc,
      );
      final controller = CommercialRewardsController(
        auth,
        rewardService,
        verifier,
        catalog: catalog,
        clock: () => nowUtc,
      );

      addTearDown(() async {
        controller.dispose();
        verifier.dispose();
        gps.dispose();
        catalog.dispose();
        auth.dispose();
        await authSource.close();
      });

      await _flush();
      await controller.loadForPlace(place1.id);
      expect(controller.placeCoupons, [coupon]);

      // Primera lectura GPS al desbloquear acertijo.
      locationService.result = validReading(
        timestamp: nowUtc.subtract(const Duration(seconds: 5)),
      );
      await controller.unlockRiddle(place: place1, coupon: coupon);
      expect(locationService.reads, 1);
      expect(controller.claimStep, RewardClaimStep.riddleReady);
      expect(controller.riddleQuestion, '¿Qué ciudad forma la Comarca?');

      // Respuesta incorrecta: conserva la pregunta, realiza nueva lectura GPS.
      rewardService.claimHandler = (req) async {
        if (req.answer != 'Torreón') {
          throw const PostgrestException(
            message: 'RESPUESTA_INCORRECTA',
            code: 'P0001',
          );
        }
        return tokenId(77);
      };
      locationService.result = validReading(
        timestamp: nowUtc.subtract(const Duration(seconds: 3)),
      );
      await controller.claimCoupon(
        place: place1,
        coupon: coupon,
        answer: 'Incorrecta',
      );
      expect(locationService.reads, 2);
      expect(controller.claimStep, RewardClaimStep.riddleReady);
      expect(
        controller.claimError,
        contains('respuesta del acertijo no es correcta'),
      );

      // Respuesta correcta: realiza tercera lectura GPS (revalidación) y actualiza Mis cupones.
      rewardService.myCoupons = [userCouponFixture(77, coupon: 1, comercio: 1)];
      locationService.result = validReading(
        timestamp: nowUtc.subtract(Duration(seconds: ++gpsCount)),
      );
      await controller.claimCoupon(
        place: place1,
        coupon: coupon,
        answer: 'Torreón',
      );
      expect(locationService.reads, 3);
      expect(controller.claimStep, RewardClaimStep.claimed);
      expect(controller.claimedToken, tokenId(77));
      expect(controller.ownedCouponFor(coupon.id)?.tokenCanje, tokenId(77));
      expect(controller.effectiveMyCoupons, hasLength(1));

      // Obtención repetida idempotente devuelve el mismo token sin duplicar en Mis cupones.
      controller.cancelActiveClaim();
      await controller.unlockRiddle(place: place1, coupon: coupon);
      await controller.claimCoupon(
        place: place1,
        coupon: coupon,
        answer: 'Torreón',
      );
      expect(controller.claimedToken, tokenId(77));
      expect(controller.effectiveMyCoupons, hasLength(1));
    });

    test('bloquea solicitudes concurrentes, maneja CUPON_AGOTADO y limpia estado al cambiar de sesión o perder elegibilidad', () async {
      final authSource = FakeAuthService()..user = testAuthUser;
      final auth = AuthController(authSource);
      final catalogBackend = FakeCommercialCatalog([place1, place2]);
      final catalog = CommercialCatalogController(auth, catalogBackend);

      final directCoupon = couponFixture(2, comercio: 1, requiresRiddle: false);
      final pendingClaim = Completer<String>();
      final rewardService = FakeCommercialRewardService(
        coupons: [directCoupon],
      )..claimHandler = (_) => pendingClaim.future;

      final locationService = FakeDeviceLocationService()
        ..result = validReading();
      final gps = GpsController(locationService);
      final verifier = RewardLocationVerifier(
        gpsController: gps,
        now: () => nowUtc,
      );
      final controller = CommercialRewardsController(
        auth,
        rewardService,
        verifier,
        catalog: catalog,
        clock: () => nowUtc,
      );

      addTearDown(() async {
        controller.dispose();
        verifier.dispose();
        gps.dispose();
        catalog.dispose();
        auth.dispose();
        await authSource.close();
      });

      await _flush();
      await controller.loadForPlace(place1.id);

      // Dos pulsaciones seguidas solo disparan una solicitud.
      final first = controller.claimCoupon(place: place1, coupon: directCoupon);
      final second = controller.claimCoupon(place: place1, coupon: directCoupon);
      await _flush();
      expect(controller.isClaimBusy, isTrue);
      expect(rewardService.claimCalls, 1);

      // Cambio de cuenta mientras hay una solicitud pendiente descarta la respuesta tardía.
      authSource.emit(
        const AuthUser(id: otherAuthId, email: 'other@example.invalid'),
      );
      await _flush();
      pendingClaim.complete(tokenId(55));
      await Future.wait([first, second]);
      await _flush();

      expect(controller.claimedToken, isNull);
      expect(controller.claimStep, RewardClaimStep.idle);
      expect(controller.effectiveMyCoupons, isEmpty);

      // CUPON_AGOTADO traduce mensaje y recarga cupones del establecimiento.
      rewardService.claimHandler = (_) async =>
          throw const PostgrestException(message: 'CUPON_AGOTADO', code: 'P0001');
      await controller.loadForPlace(place1.id);
      final callsBeforeExhausted = rewardService.couponsCalls;
      await controller.claimCoupon(place: place1, coupon: directCoupon);
      await _flush();
      expect(controller.claimStep, RewardClaimStep.error);
      expect(controller.claimError, contains('agotado'));
      expect(rewardService.couponsCalls, greaterThan(callsBeforeExhausted));

      // Comercio pierde elegibilidad en catálogo: retira sus cupones y cancela reclamo activo.
      catalogBackend.places = [place2];
      await catalog.revalidate(force: true);
      await _flush();
      expect(controller.placeCoupons, isEmpty);
      expect(controller.claimStep, RewardClaimStep.idle);
    });

    test('renueva JWT una sola vez ante PGRST303 sin destruir la sesión', () async {
      final authSource = FakeAuthService()
        ..user = testAuthUser
        ..token = (() async => 'expired-jwt')
        ..refresh = (() async => 'fresh-jwt');
      final auth = AuthController(authSource);
      final catalogBackend = FakeCommercialCatalog([place1]);
      final catalog = CommercialCatalogController(auth, catalogBackend);
      final coupon = couponFixture(1, comercio: 1);
      final rewardService = FakeCommercialRewardService(
        coupons: [coupon],
      )..myCouponsHandler = (token) async {
        if (token == 'expired-jwt') {
          throw const PostgrestException(message: 'JWT expired', code: 'PGRST303');
        }
        return [userCouponFixture(1, coupon: 1, comercio: 1)];
      };
      final gps = GpsController(
        FakeDeviceLocationService()..result = validReading(),
      );
      final verifier = RewardLocationVerifier(
        gpsController: gps,
        now: () => nowUtc,
      );
      final controller = CommercialRewardsController(
        auth,
        rewardService,
        verifier,
        catalog: catalog,
        clock: () => nowUtc,
      );

      addTearDown(() async {
        controller.dispose();
        verifier.dispose();
        gps.dispose();
        catalog.dispose();
        auth.dispose();
        await authSource.close();
      });

      await _flush();
      expect(authSource.refreshCalls, 1);
      expect(controller.myCouponsLoaded, isTrue);
      expect(controller.effectiveMyCoupons, hasLength(1));
      expect(auth.status, AuthStatus.authenticated);
    });

    test('el respaldo temporal nunca sobrescribe un estado remoto canjeado ni vencido y respeta expiración local', () async {
      var clock = nowUtc;
      final authSource = FakeAuthService()..user = testAuthUser;
      final auth = AuthController(authSource);
      final catalogBackend = FakeCommercialCatalog([place1]);
      final catalog = CommercialCatalogController(
        auth,
        catalogBackend,
        clock: () => clock,
      );
      final expiringSoon = couponFixture(
        1,
        comercio: 1,
        expiresAt: nowUtc.add(const Duration(minutes: 10)),
      );
      final rewardService = FakeCommercialRewardService(
        coupons: [expiringSoon],
        claimToken: tokenId(88),
      );
      final gps = GpsController(
        FakeDeviceLocationService()..result = validReading(),
      );
      final verifier = RewardLocationVerifier(
        gpsController: gps,
        now: () => clock,
      );
      final controller = CommercialRewardsController(
        auth,
        rewardService,
        verifier,
        catalog: catalog,
        clock: () => clock,
      );

      addTearDown(() async {
        controller.dispose();
        verifier.dispose();
        gps.dispose();
        catalog.dispose();
        auth.dispose();
        await authSource.close();
      });

      await _flush();
      await controller.loadForPlace(place1.id);

      // Caso C: falla refreshMyCoupons tras adquirir -> el respaldo temporal
      // queda disponible inicialmente y pasa a expired cuando avanza el reloj.
      var failMyCoupons = true;
      rewardService.myCouponsHandler = (_) async {
        if (failMyCoupons) throw StateError('falla transitoria');
        return rewardService.myCoupons;
      };
      await controller.claimCoupon(place: place1, coupon: expiringSoon);
      expect(controller.claimStep, RewardClaimStep.claimed);
      expect(controller.claimRefreshMyCouponsWarning, isTrue);
      expect(
        controller.ownedCouponFor(expiringSoon.id)?.statusAt(clock),
        UserCouponStatus.available,
      );

      clock = nowUtc.add(const Duration(minutes: 11));
      expect(
        controller.ownedCouponFor(expiringSoon.id)?.statusAt(clock),
        UserCouponStatus.expired,
      );

      // Caso A: el servidor devuelve canjeado incluso sin cupon_id (solo token_canje);
      // aunque luego vuelva a fallar el refresco o se reintente claimCoupon,
      // prevalece redeemed y no vuelve a available ni muestra QR activo.
      clock = nowUtc;
      failMyCoupons = false;
      rewardService.myCoupons = [
        userCouponFixture(
          88,
          coupon: null,
          comercio: 1,
          canjeado: true,
          redeemedAt: nowUtc.subtract(const Duration(minutes: 1)),
          estado: 'canjeado',
        ),
      ];
      expect(await controller.refreshMyCoupons(force: true), isTrue);
      expect(controller.claimedToken, isNull);
      expect(controller.claimStep, RewardClaimStep.idle);
      expect(
        controller.ownedCouponFor(expiringSoon.id)?.statusAt(clock),
        UserCouponStatus.redeemed,
      );
      expect(controller.effectiveMyCoupons, hasLength(1));
      expect(
        controller.effectiveMyCoupons.single.statusAt(clock),
        UserCouponStatus.redeemed,
      );

      // Reintentar claimCoupon cuando el estado remoto ya es canjeado no revive respaldo.
      failMyCoupons = true;
      await controller.claimCoupon(place: place1, coupon: expiringSoon);
      expect(controller.claimedToken, isNull);
      expect(controller.claimStep, RewardClaimStep.idle);
      expect(
        controller.ownedCouponFor(expiringSoon.id)?.statusAt(clock),
        UserCouponStatus.redeemed,
      );

      // Caso B: el servidor devuelve vencido por estado remoto.
      failMyCoupons = false;
      rewardService.myCoupons = [
        userCouponFixture(
          88,
          coupon: 1,
          comercio: 1,
          estado: 'vencido',
          expiresAt: nowUtc.add(const Duration(days: 5)),
        ),
      ];
      expect(await controller.refreshMyCoupons(force: true), isTrue);
      expect(
        controller.ownedCouponFor(expiringSoon.id)?.statusAt(clock),
        UserCouponStatus.expired,
      );
      await controller.claimCoupon(place: place1, coupon: expiringSoon);
      expect(controller.claimedToken, isNull);
      expect(controller.claimStep, RewardClaimStep.idle);
      expect(controller.effectiveMyCoupons.single.statusAt(clock), UserCouponStatus.expired);
    });

    testWidgets(
      'H-01: CommercialCatalogLifecycleBinding revalida mis_cupones al reanudar y por temporizador con intervalo mínimo de 30s',
      (tester) async {
        var clock = nowUtc;
        final catalogBackend = FakeCommercialCatalog([place1]);
        final coupon = couponFixture(1, comercio: 1, requiresRiddle: false);
        final owned = userCouponFixture(
          101,
          coupon: 1,
          acquisition: 10,
          comercio: 1,
        );
        final rewardService = FakeCommercialRewardService(
          coupons: [coupon],
          myCoupons: [owned],
        );
        final authSource = FakeAuthService()..user = testAuthUser;
        final auth = AuthController(authSource);
        final catalog = CommercialCatalogController(
          auth,
          catalogBackend,
          clock: () => clock,
        );
        final gps = GpsController(FakeDeviceLocationService());
        final verifier = RewardLocationVerifier(
          gpsController: gps,
          now: () => clock,
        );
        final controller = CommercialRewardsController(
          auth,
          rewardService,
          verifier,
          catalog: catalog,
          clock: () => clock,
        );
        final binding = CommercialCatalogLifecycleBinding(
          catalog,
          rewards: controller,
          periodicInterval: const Duration(minutes: 3),
        );
        addTearDown(() async {
          binding.dispose();
          controller.dispose();
          verifier.dispose();
          gps.dispose();
          catalog.dispose();
          auth.dispose();
          await authSource.close();
        });

        await tester.pump();
        final callsInitial = rewardService.myCouponsCalls;
        expect(controller.myCoupons.single.isRedeemed, isFalse);

        // Antes de 30s no dispara revalidación duplicada.
        clock = clock.add(const Duration(seconds: 15));
        binding.didChangeAppLifecycleState(AppLifecycleState.paused);
        binding.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();
        expect(rewardService.myCouponsCalls, callsInitial);

        // Tras >= 30s al reanudar, refleja canje externo hecho desde B2B.
        rewardService.myCoupons = [
          userCouponFixture(
            101,
            coupon: 1,
            acquisition: 10,
            comercio: 1,
            canjeado: true,
            redeemedAt: clock,
            estado: 'canjeado',
          ),
        ];
        clock = clock.add(const Duration(seconds: 20));
        binding.didChangeAppLifecycleState(AppLifecycleState.paused);
        binding.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();
        expect(rewardService.myCouponsCalls, callsInitial + 1);
        expect(controller.myCoupons.single.isRedeemed, isTrue);

        // Tick periódico también revalida mis_cupones.
        clock = clock.add(const Duration(minutes: 3));
        await tester.pump(const Duration(minutes: 3));
        expect(rewardService.myCouponsCalls, callsInitial + 2);
        binding.dispose();
      },
    );

    test(
      'H-03 y H-08: pre-revalidación usa nueva ubicación confirmada, rechaza legacy y recarga una sola vez ante errores remotos',
      () async {
        var clock = nowUtc;
        final legacyPlace = CommercialPlace.fromRows(
          commercialRow(1, name: 'Solo Legacy', latitude: 25.54389, longitude: -103.41898),
          const [],
        )!;
        final confirmedUpdated = CommercialPlace.fromRows(
          commercialRow(1, name: 'Confirmado Nuevo'),
          [commercialAddress(1, latitude: 25.56000, longitude: -103.43000)],
        )!;
        final coupon = couponFixture(1, comercio: 1, requiresRiddle: false);

        final catalogBackend = FakeCommercialCatalog([legacyPlace]);
        final rewardService = FakeCommercialRewardService(coupons: [coupon]);
        final authSource = FakeAuthService()..user = testAuthUser;
        final auth = AuthController(authSource);
        final catalog = CommercialCatalogController(auth, catalogBackend);
        final gpsService = FakeDeviceLocationService()
          ..result = DeviceLocation(
            latitude: 25.54390,
            longitude: -103.41899,
            horizontalAccuracy: 12,
            timestamp: clock,
            accuracyStatus: DeviceLocationAccuracy.precise,
          );
        final gps = GpsController(gpsService);
        final verifier = RewardLocationVerifier(
          gpsController: gps,
          now: () => clock,
        );
        final controller = CommercialRewardsController(
          auth,
          rewardService,
          verifier,
          catalog: catalog,
          clock: () => clock,
        );
        addTearDown(() async {
          controller.dispose();
          verifier.dispose();
          gps.dispose();
          catalog.dispose();
          auth.dispose();
          await authSource.close();
        });

        await _flush();
        await controller.loadForPlace(legacyPlace.id);

        // Si en catálogo solo existe ubicación legacy, rechaza antes de enviar GPS al RPC.
        await controller.claimCoupon(place: legacyPlace, coupon: coupon);
        expect(rewardService.claimCalls, 0);
        expect(controller.claimError, contains('ubicación confirmada'));

        // Si B2B confirma un domicilio nuevo y revalidación previa lo trae, valida contra la nueva ubicación.
        catalogBackend.places = [confirmedUpdated];
        await controller.claimCoupon(place: legacyPlace, coupon: coupon);
        expect(rewardService.claimCalls, 0);
        expect(controller.claimError, contains('100 m'));

        // Con GPS en la nueva ubicación confirmada, FUERA_DEL_RADIO / UBICACION_COMERCIAL_NO_DISPONIBLE / RESPUESTA_REQUERIDA
        // recargan una sola vez sin reintentos infinitos.
        gpsService.result = DeviceLocation(
          latitude: 25.56001,
          longitude: -103.43001,
          horizontalAccuracy: 12,
          timestamp: clock,
          accuracyStatus: DeviceLocationAccuracy.precise,
        );
        for (final errorCode in const [
          'FUERA_DEL_RADIO',
          'UBICACION_COMERCIAL_NO_DISPONIBLE',
          'RESPUESTA_REQUERIDA',
          'ACERTIJO_NO_DISPONIBLE',
        ]) {
          rewardService.claimHandler = (_) async =>
              throw PostgrestException(message: errorCode, code: 'P0001');
          final claimBefore = rewardService.claimCalls;
          final catalogBefore = catalogBackend.requests;
          final couponsBefore = rewardService.couponsCalls;
          await controller.claimCoupon(place: confirmedUpdated, coupon: coupon);
          for (var i = 0; i < 5; i++) {
            await _flush();
          }
          final reloadsCatalog =
              errorCode == 'FUERA_DEL_RADIO' ||
              errorCode == 'UBICACION_COMERCIAL_NO_DISPONIBLE';
          expect(rewardService.claimCalls, claimBefore + 1);
          expect(rewardService.couponsCalls, couponsBefore + 2);
          expect(
            catalogBackend.requests,
            catalogBefore + (reloadsCatalog ? 2 : 1),
          );
        }
      },
    );

    test(
      'H-05 y D-012: refreshMyCoupons previo no borra adquisición nueva y cambio de cuenta descarta respuestas tardías',
      () async {
        var clock = nowUtc;
        final coupon = couponFixture(1, comercio: 1, requiresRiddle: false);
        final catalogBackend = FakeCommercialCatalog([place1, place2]);
        final rewardService = FakeCommercialRewardService(
          coupons: [coupon],
          claimToken: tokenId(701),
        );
        final authSource = FakeAuthService()..user = testAuthUser;
        final auth = AuthController(authSource);
        final catalog = CommercialCatalogController(auth, catalogBackend);
        final gps = GpsController(
          FakeDeviceLocationService()..result = validReading(timestamp: clock),
        );
        final verifier = RewardLocationVerifier(
          gpsController: gps,
          now: () => clock,
        );
        final controller = CommercialRewardsController(
          auth,
          rewardService,
          verifier,
          catalog: catalog,
          clock: () => clock,
        );
        addTearDown(() async {
          controller.dispose();
          verifier.dispose();
          gps.dispose();
          catalog.dispose();
          auth.dispose();
          await authSource.close();
        });

        await _flush();
        await controller.loadForPlace(place1.id);

        // H-05: una consulta mis_cupones iniciada ANTES de claimCoupon y resuelta DESPUÉS
        // con la lista vieja vacía no debe borrar el cupón sintético recién adquirido.
        final staleRefreshCompleter = Completer<List<UserCoupon>>();
        rewardService.myCouponsHandler = (_) => staleRefreshCompleter.future;
        final staleRefreshFuture = controller.refreshMyCoupons(force: true);
        await _flush();

        // La adquisición completa mientras el refresco posterior del propio claim falla transitoriamente,
        // dejando el respaldo temporal activo.
        rewardService.myCouponsHandler = (_) async =>
            throw StateError('red lenta tras adquirir');
        await controller.claimCoupon(place: place1, coupon: coupon);
        expect(controller.claimStep, RewardClaimStep.claimed);
        expect(controller.effectiveMyCoupons.single.tokenCanje, tokenId(701));

        // Al completarse tardíamente la consulta previa a la adquisición, se descarta y conserva el cupón.
        staleRefreshCompleter.complete(const []);
        await staleRefreshFuture;
        await _flush();
        expect(
          controller.effectiveMyCoupons.map((c) => c.tokenCanje),
          [tokenId(701)],
        );

        // Una consulta autoritativa iniciada DESPUÉS purga sintéticos obsoletos que no están en servidor.
        final serverReplacement = userCouponFixture(
          801,
          coupon: 99,
          acquisition: 81,
          comercio: 2,
          title: 'Autoritativo del servidor',
        );
        rewardService.myCouponsHandler = (_) async => [serverReplacement];
        expect(await controller.refreshMyCoupons(force: true), isTrue);
        expect(
          controller.effectiveMyCoupons.map((c) => c.tokenCanje),
          [tokenId(801)],
        );

        // D-012: respuestas tardías de myCoupons y placeCoupons tras cambio de cuenta se descartan.
        final slowAccountAMyCoupons = Completer<List<UserCoupon>>();
        final slowAccountACoupons = Completer<List<CommercialCoupon>>();
        rewardService.myCouponsHandler = (_) => slowAccountAMyCoupons.future;
        rewardService.couponsHandler = (_, _) => slowAccountACoupons.future;
        final pendingA1 = controller.refreshMyCoupons(force: true);
        final pendingA2 = controller.loadForPlace(place1.id, force: true);
        await _flush();

        final accountBCoupon = userCouponFixture(
          808,
          coupon: 2,
          acquisition: 80,
          comercio: 2,
          title: 'Cupón Cuenta B',
        );
        final place2Coupon = couponFixture(
          9,
          comercio: 2,
          title: 'Oferta Cuenta B',
        );
        rewardService.myCouponsHandler = (_) async => [accountBCoupon];
        rewardService.couponsHandler = (_, _) async => [place2Coupon];
        authSource.emit(
          const AuthUser(id: otherAuthId, email: 'other@example.invalid'),
        );
        await _flush();
        await controller.loadForPlace(place2.id, force: true);

        slowAccountAMyCoupons.complete([
          userCouponFixture(999, coupon: 1, title: 'Tardío Cuenta A'),
        ]);
        slowAccountACoupons.complete([coupon]);
        await pendingA1;
        await pendingA2;
        await _flush();

        expect(
          controller.myCoupons.map((c) => c.title),
          ['Cupón Cuenta B'],
        );
        expect(
          controller.placeCoupons.map((c) => c.title),
          ['Oferta Cuenta B'],
        );
      },
    );

    test(
      'Punto 1: _knownTokenByCouponId rechaza tokens inválidos, no confunde cupon_id explícito y se depura al refrescar',
      () async {
        var clock = nowUtc;
        final couponA = couponFixture(1, comercio: 1, requiresRiddle: false);
        final couponB = couponFixture(2, comercio: 1, requiresRiddle: false);
        final catalogBackend = FakeCommercialCatalog([place1]);
        final rewardService = FakeCommercialRewardService(
          coupons: [couponA, couponB],
          myCoupons: [
            userCouponFixture(101, coupon: 1, acquisition: 11, comercio: 1),
          ],
        );
        final authSource = FakeAuthService()..user = testAuthUser;
        final auth = AuthController(authSource);
        final catalog = CommercialCatalogController(auth, catalogBackend);
        final gps = GpsController(
          FakeDeviceLocationService()..result = validReading(timestamp: clock),
        );
        final verifier = RewardLocationVerifier(
          gpsController: gps,
          now: () => clock,
        );
        final controller = CommercialRewardsController(
          auth,
          rewardService,
          verifier,
          catalog: catalog,
          clock: () => clock,
        );
        addTearDown(() async {
          controller.dispose();
          verifier.dispose();
          gps.dispose();
          catalog.dispose();
          auth.dispose();
          await authSource.close();
        });

        await _flush();
        expect(controller.ownedCouponFor(couponA.id)?.tokenCanje, tokenId(101));

        // Si el servidor devuelve una fila con cupon_id explícito distinto al consultado (aunque
        // coincidiera en token_canje), ownedCouponFor no debe atribuirla al cupón A.
        rewardService.myCouponsHandler = (_) async => [
          userCouponFixture(101, coupon: 2, acquisition: 12, comercio: 1),
        ];
        expect(await controller.refreshMyCoupons(force: true), isTrue);
        expect(controller.ownedCouponFor(couponA.id), isNull);
        expect(controller.ownedCouponFor(couponB.id)?.tokenCanje, tokenId(101));

        // Una fila sin cupon_id sigue enlazándose con couponB vía _knownTokenByCouponId.
        rewardService.myCouponsHandler = (_) async => [
          userCouponFixture(101, coupon: null, acquisition: 12, comercio: 1),
        ];
        expect(await controller.refreshMyCoupons(force: true), isTrue);
        expect(controller.ownedCouponFor(couponB.id)?.tokenCanje, tokenId(101));

        // Respuesta autoritativa vacía depura _knownTokenByCouponId obsoleto: una fila futura
        // sin cupon_id ya no se asocia falsamente a couponB.
        rewardService.myCouponsHandler = (_) async => const [];
        expect(await controller.refreshMyCoupons(force: true), isTrue);
        rewardService.myCouponsHandler = (_) async => [
          userCouponFixture(101, coupon: null, acquisition: 12, comercio: 1),
        ];
        expect(await controller.refreshMyCoupons(force: true), isTrue);
        expect(controller.ownedCouponFor(couponB.id), isNull);

        // claimNearbyCoupon que devuelve un token no-UUID (o igual al cupon_id) falla sin contaminar estado.
        await controller.loadForPlace(place1.id);
        rewardService.claimHandler = (_) async => 'no-es-uuid';
        await controller.claimCoupon(place: place1, coupon: couponA);
        expect(controller.claimedToken, isNull);
        expect(controller.ownedCouponFor(couponA.id), isNull);

        rewardService.claimHandler = (_) async => couponA.id;
        await controller.claimCoupon(place: place1, coupon: couponA);
        expect(controller.claimedToken, isNull);
        expect(controller.ownedCouponFor(couponA.id), isNull);
      },
    );
  });
}
