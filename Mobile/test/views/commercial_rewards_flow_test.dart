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
import 'package:viex/controllers/mission_controller.dart';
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
    missionController: missions,
    catalog: catalog,
    experiences: experiences,
    rewards: rewards,
    clock: now,
  );
  late final missions = MissionController(authController: auth);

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
      missions.dispose();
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

  testWidgets(
    'H-01: MyCouponsView actualiza al abrir, al cerrar modal QR, al volver y advierte estado sin confirmar ante error',
    (tester) async {
      final owned = userCouponFixture(
        301,
        coupon: 1,
        acquisition: 31,
        comercio: 1,
        title: 'Bebida de bienvenida',
      );
      final rig = _RewardsRig(
        places: [place1],
        myCoupons: [owned],
        now: () => now,
      );

      await rig.mount(tester, '/mis-cupones');
      final afterOpenCalls = rig.rewardBackend.myCouponsCalls;
      expect(afterOpenCalls, greaterThanOrEqualTo(1));
      expect(find.text('Mostrar QR de canje'), findsOneWidget);

      // Al cerrar modal QR se consulta mis_cupones; si B2B ya canjeó el cupón, oculta QR.
      rig.rewardBackend.myCoupons = [
        userCouponFixture(
          301,
          coupon: 1,
          acquisition: 31,
          comercio: 1,
          title: 'Bebida de bienvenida',
          canjeado: true,
          redeemedAt: now,
          estado: 'canjeado',
        ),
      ];
      await _scrollAndTap(tester, find.text('Mostrar QR de canje'));
      expect(find.byType(RewardQrCodeWidget), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();

      expect(rig.rewardBackend.myCouponsCalls, afterOpenCalls + 1);
      expect(find.text('Mostrar QR de canje'), findsNothing);
      expect(find.text('Canjeado'), findsWidgets);

      // Si luego se vuelve a otro cupón disponible y ocurre error al reintentar al volver (didPopNext),
      // no presenta el estado previo como confirmado.
      rig.rewardBackend.myCoupons = [owned];
      await rig.rewards.refreshMyCoupons(force: true);
      await tester.pumpAndSettle();
      expect(find.text('Obtenido · Disponible'), findsOneWidget);

      rig.rewardBackend.myCouponsHandler = (_) async =>
          throw StateError('sin conexión');
      rig.router.push('/comercio/${place1.id}');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Estado sin confirmar'), findsOneWidget);
      expect(
        find.text(
          'No se pudo confirmar el estado actual con el servidor. La información mostrada puede estar desactualizada.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'H-03, H-06 y H-08: RewardClaimView exige domicilio confirmado, refleja cambio a acertijo y conserva CUPON_AGOTADO al desaparecer',
    (tester) async {
      final legacyOnlyPlace = CommercialPlace.fromRows(
        commercialRow(1, name: 'Café Legacy', latitude: 25.54389, longitude: -103.41898),
        const [],
      )!;
      final couponDirect = couponFixture(
        1,
        comercio: 1,
        title: 'Promo dinámica',
        requiresRiddle: false,
      );
      final couponRiddle = couponFixture(
        1,
        comercio: 1,
        title: 'Promo dinámica',
        requiresRiddle: true,
      );
      final rigLegacy = _RewardsRig(
        places: [legacyOnlyPlace],
        coupons: [couponDirect],
        now: () => now,
      );
      rigLegacy.locationBackend.result = readingAt();
      await rigLegacy.mount(
        tester,
        '/comercio/${legacyOnlyPlace.id}/recompensa/${couponDirect.id}',
      );
      expect(
        find.text(
          'Este establecimiento no cuenta con una ubicación confirmada para validar recompensas.',
        ),
        findsOneWidget,
      );
      await _scrollAndTap(tester, find.text('Obtener cupón'));
      expect(rigLegacy.rewardBackend.claimCalls, 0);
      expect(rigLegacy.rewards.claimError, contains('ubicación confirmada'));

      // Escenario H-03 y H-06 en establecimiento con domicilio confirmado.
      final rig = _RewardsRig(
        places: [place1],
        coupons: [couponDirect],
        now: () => now,
      );
      rig.locationBackend.result = readingAt();
      await rig.mount(
        tester,
        '/comercio/${place1.id}/recompensa/${couponDirect.id}',
      );
      expect(find.text('Obtener cupón'), findsOneWidget);

      // B2B activa acertijo mientras el turista está en la ficha y RPC responde RESPUESTA_REQUERIDA.
      rig.rewardBackend.coupons = [couponRiddle];
      rig.rewardBackend.claimHandler = (_) async =>
          throw const PostgrestException(
            message: 'RESPUESTA_REQUERIDA',
            code: 'P0001',
          );
      await _scrollAndTap(tester, find.text('Obtener cupón'));
      expect(find.text('Verificar ubicación y ver acertijo'), findsOneWidget);

      // Ahora B2B agota/retira el cupón y claimNearbyCoupon responde CUPON_AGOTADO:
      // aunque la recarga deje placeCoupons vacío, se conserva el mensaje específico del backend.
      await _scrollAndTap(
        tester,
        find.text('Verificar ubicación y ver acertijo'),
      );
      expect(find.text('Acertijo del comercio'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Arábica');
      rig.rewardBackend.claimHandler = (_) async {
        rig.rewardBackend.coupons = const [];
        throw const PostgrestException(
          message: 'CUPON_AGOTADO',
          code: 'P0001',
        );
      };
      await _scrollAndTap(tester, find.text('Enviar respuesta y obtener cupón'));
      expect(
        find.text('Este cupón alcanzó su límite de canjes y ya está agotado.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'H-09: sesión autenticada no muestra contenido comercial o misiones ficticias y modo invitado conserva demostración',
    (tester) async {
      final rig = _RewardsRig(
        places: const [],
        myCoupons: [
          userCouponFixture(1, coupon: 1, acquisition: 1, title: 'Cupón real'),
        ],
        now: () => now,
      );
      await rig.mount(tester, '/inicio');
      expect(find.text('Explorar demostración'), findsNothing);
      expect(find.text('Acertijo del día'), findsNothing);
      expect(find.text('Catálogo de demostración'), findsNothing);

      rig.router.go('/misiones');
      await tester.pumpAndSettle();
      expect(find.text('Misiones de demostración · progreso local'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Aún no hay misiones reales disponibles para esta cuenta.'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Aún no hay misiones reales disponibles para esta cuenta.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Ver Mis cupones'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Recompensas comerciales'), findsOneWidget);
      expect(find.text('Ver Mis cupones'), findsOneWidget);

      rig.router.go('/misiones/progreso');
      await tester.pumpAndSettle();
      expect(
        find.text('Aún no hay misiones reales para esta cuenta.'),
        findsOneWidget,
      );

      // Al cerrar sesión, modo invitado conserva catálogo de demostración claramente etiquetado.
      await rig.auth.signOut();
      await tester.pumpAndSettle();
      rig.router.go('/inicio');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Selección de demostración'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Selección de demostración'), findsOneWidget);

      rig.router.go('/misiones');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Misiones de demostración · progreso local'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Misiones de demostración · progreso local'), findsOneWidget);

      rig.router.go('/explorar');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Catálogo de demostración'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Catálogo de demostración'), findsOneWidget);
    },
  );

  testWidgets(
    'Punto 2: al fallar revalidación de mis_cupones se oculta QR y acciones de mostrar QR en Mis cupones, Ficha y Recompensa hasta reintentar con éxito',
    (tester) async {
      final coupon = couponFixture(
        1,
        comercio: 1,
        title: 'Promo revalidada',
        requiresRiddle: false,
      );
      final owned = userCouponFixture(
        401,
        coupon: 1,
        acquisition: 41,
        comercio: 1,
        title: 'Promo revalidada',
      );
      final rig = _RewardsRig(
        places: [place1],
        coupons: [coupon],
        myCoupons: [owned],
        now: () => now,
      );

      // 1. MyCouponsView: falla al reintentar -> oculta "Mostrar QR de canje" y advierte estado sin confirmar.
      await rig.mount(tester, '/mis-cupones');
      expect(find.text('Mostrar QR de canje'), findsOneWidget);

      var failMyCoupons = true;
      rig.rewardBackend.myCouponsHandler = (_) async {
        if (failMyCoupons) throw StateError('red caída');
        return rig.rewardBackend.myCoupons;
      };
      await _scrollAndTap(tester, find.byTooltip('Actualizar cupones'));
      expect(find.text('Estado sin confirmar'), findsOneWidget);
      expect(find.text('Mostrar QR de canje'), findsNothing);

      // 2. CommercialDetailView: con error vigente en mis_cupones oculta "Ver mi QR".
      rig.router.push('/comercio/${place1.id}');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Estado sin confirmar'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Estado sin confirmar'), findsOneWidget);
      expect(find.text('Ver mi QR'), findsNothing);
      expect(find.text('Reintentar actualización'), findsOneWidget);

      // 3. RewardClaimView: sin revalidación confirmada no muestra el QR de un cupón previamente obtenido.
      rig.router.push('/comercio/${place1.id}/recompensa/${coupon.id}');
      await tester.pumpAndSettle();
      expect(find.text('Estado sin confirmar'), findsOneWidget);
      expect(find.text('Cupón obtenido'), findsNothing);
      expect(find.byType(RewardQrCodeWidget), findsNothing);

      // Reintento exitoso recupera estado confirmado y QR válido.
      failMyCoupons = false;
      await _scrollAndTap(tester, find.text('Reintentar actualización'));
      expect(find.text('Cupón obtenido'), findsOneWidget);
      expect(find.byType(RewardQrCodeWidget), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Ver mi QR'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Ver mi QR'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Mostrar QR de canje'), findsOneWidget);
    },
  );

  testWidgets(
    'Punto 3: sesión autenticada sin servicios comerciales disponibles nunca muestra contenido ni retos de demostración',
    (tester) async {
      final authBackend = FakeAuthService()..user = testAuthUser;
      addTearDown(authBackend.close);
      await tester.pumpWidget(MyApp(authService: authBackend));
      await tester.pumpAndSettle();

      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      router.go('/inicio');
      await tester.pumpAndSettle();
      expect(find.text('Selección de demostración'), findsNothing);
      expect(find.text('Explorar demostración'), findsNothing);
      expect(
        find.textContaining('demostración local'),
        findsNothing,
      );

      router.go('/explorar');
      await tester.pumpAndSettle();
      expect(find.text('Catálogo de demostración'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('El catálogo de experiencias aún no está disponible.'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('El catálogo de experiencias aún no está disponible.'),
        findsOneWidget,
      );

      router.go('/misiones');
      await tester.pumpAndSettle();
      expect(find.text('Misiones de demostración · progreso local'), findsNothing);
      expect(find.byKey(const ValueKey('mission-demo-mission-01')), findsNothing);
      expect(find.text('Acertijo del día'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Los servicios comerciales no están disponibles en este momento.'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Los servicios comerciales no están disponibles en este momento.'),
        findsOneWidget,
      );

      router.go('/misiones/progreso');
      await tester.pumpAndSettle();
      expect(
        find.text('Aún no hay misiones reales para esta cuenta.'),
        findsOneWidget,
      );

      router.go('/experiencia/exp-1');
      await tester.pumpAndSettle();
      expect(find.text('Experiencia no disponible.'), findsOneWidget);

      router.go('/misiones/acertijo-del-dia');
      await tester.pumpAndSettle();
      expect(find.text('Acertijo de demostración'), findsNothing);
      expect(find.text('Próximamente'), findsOneWidget);
    },
  );
}
