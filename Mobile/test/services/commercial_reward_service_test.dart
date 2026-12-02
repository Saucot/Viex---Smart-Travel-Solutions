import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/commercial_catalog_controller.dart';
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
  });
}
