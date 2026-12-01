import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/commercial_catalog_controller.dart';
import 'package:viex/controllers/commercial_experience_controller.dart';
import 'package:viex/controllers/commercial_rewards_controller.dart';
import 'package:viex/controllers/gps_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/commercial_experience.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/commercial_reward.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/reward_location_verifier.dart';
import 'package:viex/views/widgets/natural_ui.dart';
import 'package:viex/views/widgets/reward_qr_code.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/commercial_experience_fixture.dart';
import '../fixtures/commercial_reward_fixture.dart';
import '../fixtures/device_location_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

class _RewardsRig {
  _RewardsRig({
    required List<CommercialPlace> places,
    List<CommercialExperience> experiences = const [],
    List<CommercialCoupon> coupons = const [],
    List<UserCoupon> myCoupons = const [],
    List<UserItinerary> itineraries = const [],
    bool authenticated = true,
    required this.now,
  }) : catalogBackend = FakeCommercialCatalog(places),
       experienceBackend = FakeCommercialExperienceService(experiences),
       rewardBackend = FakeCommercialRewardService(
         coupons: coupons,
         myCoupons: myCoupons,
       ),
       itineraryBackend = FakeItineraryService()
         ..fetch = (() async => itineraries),
       authBackend = FakeAuthService()
         ..user = authenticated ? testAuthUser : null;

  final DateTime Function() now;
  final FakeAuthService authBackend;
  final FakeCommercialCatalog catalogBackend;
  final FakeCommercialExperienceService experienceBackend;
  final FakeCommercialRewardService rewardBackend;
  final FakeItineraryService itineraryBackend;
  final FakeDeviceLocationService locationBackend = FakeDeviceLocationService();

  late final auth = AuthController(authBackend);
  late final catalog = CommercialCatalogController(
    auth,
    catalogBackend,
    clock: now,
  );
  late final experiences = CommercialExperienceController(
    auth,
    experienceBackend,
    catalog: catalog,
  );
  late final gps = GpsController(locationBackend);
  late final verifier = RewardLocationVerifier(gpsController: gps, now: now);
  late final rewards = CommercialRewardsController(
    auth,
    rewardBackend,
    verifier,
    catalog: catalog,
    clock: now,
  );
  late final budget = BudgetController();
  late final itineraries = ItineraryController(
    authController: auth,
    budgetController: budget,
    itineraryService: itineraryBackend,
    clock: now,
  );
  late final GoRouter router = buildViexRouter(
    authController: auth,
    itineraryController: itineraries,
    budgetController: budget,
    catalog: catalog,
    experiences: experiences,
    rewards: rewards,
    clock: now,
  );

  Future<void> mount(
    WidgetTester tester,
    String path, {
    bool settle = true,
    Size size = const Size(430, 932),
    double textScale = 1.0,
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    addTearDown(() async {
      router.dispose();
      rewards.dispose();
      verifier.dispose();
      gps.dispose();
      experiences.dispose();
      catalog.dispose();
      itineraries.dispose();
      budget.dispose();
      auth.dispose();
      await authBackend.close();
    });

    await tester.pumpWidget(
      MaterialApp.router(routerConfig: router, theme: naturalTheme()),
    );
    router.go(path);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }
}

Future<void> _scrollAndTap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      220,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.35);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  final now = DateTime.utc(2026, 12, 1, 12, 0, 0);

  final place1 = CommercialPlace.fromRows(
    commercialRow(1, name: 'Café Laguna'),
    [commercialAddress(1, latitude: 25.54389, longitude: -103.41898)],
  )!;
  final place2 = CommercialPlace.fromRows(
    commercialRow(2, name: 'Museo Regional', category: 'Museo'),
    [commercialAddress(2, latitude: 25.55000, longitude: -103.42000)],
  )!;

  DeviceLocation readingAt({
    double latitude = 25.54390,
    double longitude = -103.41899,
    double? horizontalAccuracy = 10,
    Duration age = const Duration(seconds: 5),
    DeviceLocationAccuracy accuracyStatus = DeviceLocationAccuracy.precise,
    bool isMocked = false,
  }) => DeviceLocation(
    latitude: latitude,
    longitude: longitude,
    horizontalAccuracy: horizontalAccuracy,
    timestamp: now.subtract(age),
    accuracyStatus: accuracyStatus,
    isMocked: isMocked,
  );

  testWidgets(
    'navega desde actividad del itinerario hacia ficha comercial con catálogo vacío y disponible',
    (tester) async {
      final tripJson = itineraryFixture(name: 'Ruta Lagunera');
      tripJson['itinerario_generado'] = {
        'dias': [
          {
            'dia': 1,
            'actividades': [
              {
                'nombre': 'Visita a Café Laguna',
                'costo_estimado': 80,
                'comercio_id': place1.id,
                'experiencia_id': experienceId(1),
                'ubicacion': {
                  'nombre_lugar': 'Café Laguna',
                  'latitud': 25.54389,
                  'longitud': -103.41898,
                },
              },
            ],
          },
        ],
      };
      final trip = UserItinerary.fromJson(tripJson);
      final coupon = couponFixture(
        1,
        comercio: 1,
        title: '2x1 en espresso',
        description: 'Aplica de lunes a viernes.',
        requiresRiddle: false,
      );
      final expiredCoupon = couponFixture(
        2,
        comercio: 1,
        title: 'Promo vencida',
        expiresAt: now.subtract(const Duration(days: 1)),
      );

      final rig = _RewardsRig(
        places: [place1],
        coupons: const [],
        itineraries: [trip],
        now: () => now,
      );
      await rig.mount(tester, '/itinerarios');

      await _scrollAndTap(tester, find.text('Visita a Café Laguna'));
      await _scrollAndTap(tester, find.text('Ver comercio y recompensas'));

      expect(find.text('Establecimiento'), findsOneWidget);
      expect(find.text('Cupones y recompensas'), findsOneWidget);
      expect(
        find.text('Este establecimiento no tiene cupones disponibles por ahora.'),
        findsOneWidget,
      );

      // Recarga con cupones disponibles y vencidos.
      rig.rewardBackend.coupons = [coupon, expiredCoupon];
      await rig.rewards.loadForPlace(place1.id, force: true);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('2x1 en espresso'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('2x1 en espresso'), findsOneWidget);
      expect(find.text('Aplica de lunes a viernes.'), findsOneWidget);
      expect(find.text('Sin acertijo'), findsNWidgets(2));
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text('Obtener cupón'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Promo vencida'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Promo vencida'), findsOneWidget);
      expect(find.text('Vencido'), findsOneWidget);
    },
  );

  testWidgets(
    'flujo completo sin acertijo: valida geofencing (fuera de radio, precisión, obsoleta, simulada), obtiene token, muestra QR y actualiza Mis cupones',
    (tester) async {
      final coupon = couponFixture(
        1,
        comercio: 1,
        title: 'Café americano gratis',
        requiresRiddle: false,
      );
      final redeemedCoupon = userCouponFixture(
        90,
        coupon: 90,
        comercio: 2,
        comercioName: 'Museo Regional',
        title: 'Entrada 2x1',
        redeemedAt: now.subtract(const Duration(days: 2)),
        canjeado: true,
        estado: 'canjeado',
      );
      final expiredOwned = userCouponFixture(
        91,
        coupon: 91,
        comercio: 2,
        comercioName: 'Museo Regional',
        title: 'Recorrido pasado',
        expiresAt: now.subtract(const Duration(days: 1)),
      );

      final rig = _RewardsRig(
        places: [place1, place2],
        coupons: [coupon],
        myCoupons: [redeemedCoupon, expiredOwned],
        now: () => now,
      );
      rig.rewardBackend.claimToken = tokenId(101);

      await rig.mount(tester, '/comercio/${place1.id}/recompensa/${coupon.id}');

      // 1. Fuera de radio (> 100 m).
      rig.locationBackend.result = readingAt(latitude: 25.5465);
      await _scrollAndTap(tester, find.text('Obtener cupón'));
      expect(find.textContaining('100 m'), findsWidgets);
      expect(rig.rewardBackend.claimCalls, 0);

      // 2. Precisión insuficiente (> 50 m).
      rig.locationBackend.result = readingAt(horizontalAccuracy: 75);
      await _scrollAndTap(tester, find.text('Obtener cupón'));
      expect(find.textContaining('50 m'), findsWidgets);
      expect(rig.rewardBackend.claimCalls, 0);

      // 3. Ubicación obsoleta (> 60 s).
      rig.locationBackend.result = readingAt(
        age: const Duration(seconds: 70),
      );
      await _scrollAndTap(tester, find.text('Obtener cupón'));
      expect(find.textContaining('60 segundos'), findsOneWidget);
      expect(rig.rewardBackend.claimCalls, 0);

      // 4. Ubicación simulada rechazada.
      rig.locationBackend.result = readingAt(isMocked: true);
      await _scrollAndTap(tester, find.text('Obtener cupón'));
      expect(find.textContaining('simulada'), findsOneWidget);
      expect(rig.rewardBackend.claimCalls, 0);

      // 5. Lectura válida dentro del radio: obtiene token individual y muestra QR.
      rig.locationBackend.result = readingAt();
      rig.rewardBackend.myCoupons = [
        userCouponFixture(
          101,
          coupon: 1,
          comercio: 1,
          comercioName: 'Café Laguna',
          title: 'Café americano gratis',
        ),
        redeemedCoupon,
        expiredOwned,
      ];
      await _scrollAndTap(tester, find.text('Obtener cupón'));

      expect(rig.rewardBackend.claimCalls, 1);
      expect(find.text('Cupón obtenido'), findsOneWidget);
      expect(find.byType(RewardQrCodeWidget), findsOneWidget);
      expect(find.text(tokenId(101)), findsOneWidget);

      // Navega a Mis cupones y diferencia obtenidos/disponibles, canjeados y vencidos.
      await _scrollAndTap(tester, find.text('Ver Mis cupones'));
      expect(find.text('Mis cupones'), findsOneWidget);
      expect(find.text('Café americano gratis'), findsOneWidget);
      expect(find.text('Obtenido · Disponible'), findsOneWidget);
      expect(find.text('Mostrar QR de canje'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Entrada 2x1'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Canjeado'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Recorrido pasado'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Vencido'), findsOneWidget);

      // Abre hoja QR desde Mis cupones.
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await _scrollAndTap(tester, find.text('Mostrar QR de canje'));
      expect(find.text('Tu código QR de canje'), findsOneWidget);
      expect(find.text(tokenId(101)), findsOneWidget);
    },
  );

  testWidgets(
    'flujo con acertijo: consulta pregunta con GPS, revalida GPS antes de obtener, maneja respuesta incorrecta y correcta, y respeta cambio de sesión / pérdida de elegibilidad',
    (tester) async {
      final coupon = couponFixture(
        5,
        comercio: 1,
        title: 'Postre de cortesía',
        requiresRiddle: true,
      );
      final rig = _RewardsRig(
        places: [place1, place2],
        coupons: [coupon],
        now: () => now,
      );
      rig.locationBackend.result = readingAt();
      rig.rewardBackend.riddleQuestion = '¿Cuál es el río que cruza La Laguna?';
      rig.rewardBackend.claimHandler = (req) async {
        if (req.answer?.toLowerCase() != 'nazas') {
          throw const PostgrestException(
            message: 'RESPUESTA_INCORRECTA',
            code: 'P0001',
          );
        }
        return tokenId(505);
      };

      await rig.mount(tester, '/comercio/${place1.id}/recompensa/${coupon.id}');

      await _scrollAndTap(tester, find.text('Verificar ubicación y ver acertijo'));
      expect(rig.locationBackend.reads, 1);
      expect(rig.rewardBackend.riddleCalls, 1);
      expect(find.text('¿Cuál es el río que cruza La Laguna?'), findsOneWidget);

      // Envía respuesta incorrecta -> revalida GPS (lectura 2) y conserva la pregunta.
      await tester.enterText(find.byType(TextField), 'Bravo');
      await _scrollAndTap(tester, find.text('Enviar respuesta y obtener cupón'));
      expect(rig.locationBackend.reads, 2);
      expect(
        find.textContaining('respuesta del acertijo no es correcta'),
        findsOneWidget,
      );
      expect(find.text('¿Cuál es el río que cruza La Laguna?'), findsOneWidget);

      // Envía respuesta correcta -> revalida GPS nuevamente (lectura 3) y emite QR individual.
      await tester.enterText(find.byType(TextField), 'Nazas');
      rig.rewardBackend.myCoupons = [
        userCouponFixture(505, coupon: 5, comercio: 1, title: 'Postre de cortesía'),
      ];
      await _scrollAndTap(tester, find.text('Enviar respuesta y obtener cupón'));
      expect(rig.locationBackend.reads, 3);
      expect(find.text('Cupón obtenido'), findsOneWidget);
      expect(find.text(tokenId(505)), findsOneWidget);

      // Cambio de sesión durante solicitud pendiente limpia el estado y no muestra QR anterior.
      final coupon2 = couponFixture(
        6,
        comercio: 2,
        title: 'Pase cultural',
        requiresRiddle: false,
      );
      rig.rewardBackend.coupons = [coupon, coupon2];
      final slowClaim = Completer<String>();
      rig.rewardBackend.claimHandler = (_) => slowClaim.future;

      rig.router.go('/comercio/${place2.id}/recompensa/${coupon2.id}');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Obtener cupón'));
      await tester.pump();

      rig.authBackend.emit(
        const AuthUser(id: otherAuthId, email: 'other@example.invalid'),
      );
      await tester.pump();
      slowClaim.complete(tokenId(999));
      await tester.pumpAndSettle();

      expect(find.text(tokenId(999)), findsNothing);
      expect(find.text(tokenId(505)), findsNothing);

      // Comercio deja de ser elegible: la pantalla informa no disponibilidad.
      rig.catalogBackend.places = [place1];
      await rig.catalog.revalidate(force: true);
      await tester.pumpAndSettle();
      expect(
        find.text('El establecimiento ya no está disponible en esta sesión.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'accesibilidad a 150% en pantalla compacta 320x640 sin desbordamientos en ficha, recompensa y Mis cupones',
    (tester) async {
      final coupon = couponFixture(
        1,
        comercio: 1,
        title: 'Descuento especial en degustación regional de temporada',
        description: 'Incluye bebida de cortesía al presentar tu QR individual.',
        requiresRiddle: true,
      );
      final owned = userCouponFixture(
        1,
        coupon: 1,
        comercio: 1,
        comercioName: 'Café Laguna',
        title: 'Descuento especial en degustación regional de temporada',
      );
      final rig = _RewardsRig(
        places: [place1],
        coupons: [coupon],
        myCoupons: [owned],
        now: () => now,
      );

      await rig.mount(
        tester,
        '/comercio/${place1.id}',
        size: const Size(320, 640),
        textScale: 1.5,
      );
      await tester.scrollUntilVisible(
        find.text('Ver mi QR'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);

      await _scrollAndTap(tester, find.text('Ver mi QR'));
      expect(find.byType(RewardQrCodeWidget), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();

      rig.router.go('/mis-cupones');
      await tester.pumpAndSettle();
      expect(find.text('Mostrar QR de canje'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RewardClaimView nunca muestra QR ni estado disponible cuando mis_cupones informa canjeado o vencido',
    (tester) async {
      final coupon = couponFixture(
        1,
        comercio: 1,
        title: 'Promo verificada',
        requiresRiddle: false,
      );
      final rig = _RewardsRig(
        places: [place1],
        coupons: [coupon],
        now: () => now,
      );
      rig.locationBackend.result = readingAt();
      rig.rewardBackend.claimToken = tokenId(202);

      // Adquisición inicial con fallo en refreshMyCoupons (usa respaldo temporal).
      var failRefresh = true;
      rig.rewardBackend.myCouponsHandler = (_) async {
        if (failRefresh) throw StateError('sin red temporal');
        return rig.rewardBackend.myCoupons;
      };

      await rig.mount(tester, '/comercio/${place1.id}/recompensa/${coupon.id}');
      await _scrollAndTap(tester, find.text('Obtener cupón'));
      expect(find.text('Cupón obtenido'), findsOneWidget);
      expect(find.byType(RewardQrCodeWidget), findsOneWidget);

      // Al sincronizar, el servidor informa que el cupón ya fue canjeado (sin cupon_id).
      failRefresh = false;
      rig.rewardBackend.myCoupons = [
        userCouponFixture(
          202,
          coupon: null,
          comercio: 1,
          canjeado: true,
          redeemedAt: now.subtract(const Duration(minutes: 1)),
          estado: 'canjeado',
        ),
      ];
      await _scrollAndTap(tester, find.text('Reintentar actualización'));
      expect(find.text('Cupón canjeado'), findsOneWidget);
      expect(find.text('Cupón obtenido'), findsNothing);
      expect(find.byType(RewardQrCodeWidget), findsNothing);

      // Si el servidor informa vencido, tampoco muestra QR activo.
      rig.rewardBackend.myCoupons = [
        userCouponFixture(
          202,
          coupon: 1,
          comercio: 1,
          estado: 'vencido',
          expiresAt: now.add(const Duration(days: 2)),
        ),
      ];
      await rig.rewards.refreshMyCoupons(force: true);
      await tester.pumpAndSettle();
      expect(
        find.text('Este cupón ya venció y no puede obtenerse.'),
        findsOneWidget,
      );
      expect(find.text('Cupón obtenido'), findsNothing);
      expect(find.byType(RewardQrCodeWidget), findsNothing);
    },
  );
}
