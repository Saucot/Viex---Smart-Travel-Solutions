import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/coupon_qr_controller.dart';
import 'package:viex/controllers/mission_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/tourist_mission.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/coupon_qr_service.dart';
import 'package:viex/services/mission_location_verifier.dart';
import 'package:viex/services/supabase_auth_config.dart';
import 'package:viex/views/mission_completed_view.dart';
import 'package:viex/views/mission_list_view.dart';
import 'package:viex/views/mission_location_view.dart';
import 'package:viex/views/mission_riddle_view.dart';
import 'package:viex/views/sign_in_view.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/device_location_fixture.dart';
import '../fixtures/mission_proximity_fixture.dart';

// Regresiones de la política local de sesiones con Auth, GPS y HTTP simulados.
// Los escenarios de riesgo se comprobaron contra la línea base sin corregir.
const _bProfile = '44444444-4444-4444-8444-444444444444';
const _b = AuthUser(id: otherAuthId, email: 'b@example.invalid');

void _observation(String id, Map<String, Object?> result) {
  // Solo identidades sintéticas, estados y contadores: nunca sesiones reales.
  debugPrint('OBSERVATION ${jsonEncode({'case': id, ...result})}');
}

class _Flow {
  _Flow(this.authService, this.auth, this.gps, this.missions, this.router);
  final FakeAuthService authService;
  final AuthController auth;
  final FakeDeviceLocationService gps;
  final MissionController missions;
  final GoRouter router;

  Future<void> switchToB({bool logout = true}) async {
    if (logout) await auth.signOut();
    expect(auth.status, AuthStatus.unauthenticated);
    expect(auth.profile, isNull);
    authService.login = () async => _b;
    await auth.signIn(
      email: 'b@example.invalid',
      password: 'test-only-password',
    );
    expect(auth.user?.id, otherAuthId);
    expect(auth.profile?.id, _bProfile);
    expect(auth.profile?.authId, otherAuthId);
  }
}

Future<_Flow> _mount(
  WidgetTester tester, {
  bool configured = true,
  bool authenticated = true,
  List<TouristMission>? catalogOverride,
}) async {
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final authService = FakeAuthService()
    ..fetchProfile = (id) async => UserProfile.fromJson(
      profileFixture(authId: id)
        ..['id'] = id == testAuthId ? testProfileId : _bProfile,
    );
  final gps = FakeDeviceLocationService()
    ..result = syntheticReading(timestamp: DateTime.now());
  await tester.pumpWidget(
    MyApp(
      authService: authService,
      missionLocationService: gps,
      // Configuración sintética exclusiva de este ensayo, no de producción.
      missionCatalog:
          catalogOverride ??
          (configured ? [syntheticMission(isDemo: false)] : null),
    ),
  );
  final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
  router.go('/iniciar-sesion');
  await tester.pumpAndSettle();
  final auth = tester.widget<SignInView>(find.byType(SignInView)).controller;
  if (authenticated) {
    await auth.signIn(
      email: 'test@example.invalid',
      password: 'test-only-password',
    );
    expect(auth.user?.id, testAuthId);
    expect(auth.profile?.id, testProfileId);
  } else {
    expect(auth.status, AuthStatus.unauthenticated);
    expect(auth.user, isNull);
  }
  router.go('/misiones');
  await tester.pumpAndSettle();
  final missions = tester
      .widget<MissionListView>(find.byType(MissionListView))
      .controller;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await authService.close();
  });
  return _Flow(authService, auth, gps, missions, router);
}

Future<void> _openMission(WidgetTester tester, _Flow flow, String id) async {
  final card = find.byKey(ValueKey('mission-$id'));
  await tester.ensureVisible(card);
  await tester.tap(card);
  await tester.pumpAndSettle();
  final continueMission = find.text('Continuar misión');
  await tester.ensureVisible(continueMission);
  await tester.tap(continueMission);
  await tester.pumpAndSettle();
}

Future<void> _unlock(_Flow flow) async {
  flow.gps.result = syntheticReading(timestamp: DateTime.now());
  await flow.missions.verifyLocation();
  expect(flow.missions.stage, MissionStage.riddleUnlocked);
  expect(flow.missions.verificationStatus, MissionLocationStatus.verified);
}

void main() {
  testWidgets('M01 regresión: B no hereda la selección de A', (tester) async {
    final f = await _mount(
      tester,
      configured: false,
      catalogOverride: [
        syntheticMission(
          id: 'session-mission-01',
          isDemo: false,
          includeLocation: false,
        ),
      ],
    );
    await _openMission(tester, f, 'session-mission-01');
    expect(f.missions.selectedMission?.id, 'session-mission-01');
    final previousTitle = f.missions.selectedMission!.title;
    await f.switchToB();
    await tester.pumpAndSettle();
    expect(f.missions.selectedMission, isNull);
    expect(f.missions.stage, isNull);
    expect(
      f.missions.progress.values,
      everyElement(MissionStage.awaitingLocation),
    );
    expect(f.missions.verification, isNull);
    expect(f.missions.canAnswer, isFalse);
    expect(find.text(previousTitle), findsNothing);
    expect(find.text('Continuar al acertijo'), findsNothing);
    // La política limpia datos; no exige una redirección automática nueva.
    f.router.go('/misiones');
    await tester.pumpAndSettle();
    expect(find.byType(MissionListView), findsOneWidget);
    expect(f.gps.reads, 0);
  });

  testWidgets('M02 regresión: B no hereda acertijo ni verificación de A', (
    tester,
  ) async {
    final f = await _mount(tester);
    await _openMission(tester, f, 'synthetic-mission');
    await _unlock(f);
    await tester.pumpAndSettle();
    await f.switchToB();
    await tester.pumpAndSettle();
    expect(f.missions.verification, isNull);
    expect(f.missions.selectedMission, isNull);
    expect(f.missions.canAnswer, isFalse);
    expect(
      f.missions.progress['synthetic-mission'],
      MissionStage.awaitingLocation,
    );
    f.router.go('/misiones/synthetic-mission/acertijo');
    await tester.pumpAndSettle();
    expect(find.byType(MissionRiddleView), findsNothing);
    expect(find.byType(MissionListView), findsOneWidget);
  });

  testWidgets('M03 regresión: B no hereda la finalización local de A', (
    tester,
  ) async {
    final f = await _mount(tester);
    await _openMission(tester, f, 'synthetic-mission');
    await _unlock(f);
    expect(f.missions.submitAnswer('mapa'), MissionAnswerResult.completed);
    await tester.pumpAndSettle();
    await f.switchToB();
    f.router.go('/misiones');
    await tester.pumpAndSettle();
    expect(
      f.missions.progress['synthetic-mission'],
      MissionStage.awaitingLocation,
    );
    expect(
      find.textContaining('Misión completada en esta sesión.'),
      findsNothing,
    );
    expect(f.missions.selectedMission, isNull);
    await _openMission(tester, f, 'synthetic-mission');
    expect(find.byType(MissionCompletedView), findsNothing);
    expect(find.byType(MissionLocationView), findsOneWidget);
    expect(f.missions.canAnswer, isFalse);
  });

  testWidgets(
    'M04 regresión: logout invalida GPS sincrónicamente y descarta respuesta de A',
    (tester) async {
      final f = await _mount(tester);
      await _openMission(tester, f, 'synthetic-mission');
      final pending = Completer<DeviceLocation>();
      f.gps.pending = pending;
      final verifying = f.missions.verifyLocation();
      expect(f.gps.reads, 1);
      final previousCancellations = f.gps.cancellations;
      final closing = f.auth.signOut();
      final synchronousCancellation =
          !f.missions.isVerifying &&
          f.missions.selectedMission == null &&
          f.gps.cancellations > previousCancellations;
      await closing;
      await f.switchToB(logout: false);
      // Sin cambiar de ruta deliberadamente: Auth debe bastar para invalidar.
      pending.complete(syntheticReading(timestamp: DateTime.now()));
      await verifying;
      await tester.pumpAndSettle();
      expect(
        {
          'cancelled_synchronously': synchronousCancellation,
          'selection_cleared': f.missions.selectedMission == null,
          'verification_cleared': f.missions.verification == null,
          'riddle_blocked': !f.missions.canAnswer,
          'progress_reset':
              f.missions.progress['synthetic-mission'] ==
              MissionStage.awaitingLocation,
        },
        {
          'cancelled_synchronously': true,
          'selection_cleared': true,
          'verification_cleared': true,
          'riddle_blocked': true,
          'progress_reset': true,
        },
      );
    },
  );

  testWidgets(
    'M05 control: abandonar ruta cancela GPS pese al cambio de cuenta',
    (tester) async {
      final f = await _mount(tester);
      await _openMission(tester, f, 'synthetic-mission');
      final pending = Completer<DeviceLocation>();
      f.gps.pending = pending;
      final verifying = f.missions.verifyLocation();
      f.router.go('/iniciar-sesion');
      await tester.pumpAndSettle();
      expect(f.missions.isVerifying, isFalse);
      await f.switchToB();
      pending.complete(syntheticReading(timestamp: DateTime.now()));
      await verifying;
      await tester.pumpAndSettle();
      expect(
        f.missions.progress['synthetic-mission'],
        MissionStage.awaitingLocation,
      );
      expect(f.missions.canAnswer, isFalse);
      expect(f.gps.cancellations, greaterThan(0));
      _observation('M05', {
        'route_exit_cancelled': true,
        'late_gps_unlocked': false,
      });
    },
  );

  testWidgets(
    'M06 control: reset explícito existente descarta la lectura anterior',
    (tester) async {
      final f = await _mount(tester);
      await _openMission(tester, f, 'synthetic-mission');
      final pending = Completer<DeviceLocation>();
      f.gps.pending = pending;
      final verifying = f.missions.verifyLocation();
      await f.switchToB();
      // Control experimental: esta llamada NO existe conectada a Auth en producción.
      f.missions.reset();
      await tester.pumpAndSettle();
      pending.complete(syntheticReading(timestamp: DateTime.now()));
      await verifying;
      expect(f.missions.selectedMission, isNull);
      expect(
        f.missions.progress['synthetic-mission'],
        MissionStage.awaitingLocation,
      );
      expect(f.missions.verification, isNull);
      expect(f.missions.canAnswer, isFalse);
      _observation('M06', {'explicit_reset': true, 'late_gps_unlocked': false});
    },
  );

  testWidgets(
    'M07 control: renovación válida de A conserva selección y progreso',
    (tester) async {
      final f = await _mount(tester);
      await _openMission(tester, f, 'synthetic-mission');
      await _unlock(f);
      final selected = f.missions.selectedMission;
      final verification = f.missions.verification;
      f.authService.refresh = () async => 'test-only-refreshed-token';
      expect(await f.auth.validAccessToken(forceRefresh: true), isNotNull);
      f.authService.emit(testAuthUser);
      await tester.pumpAndSettle();
      expect(f.auth.user?.id, testAuthId);
      expect(f.missions.selectedMission, same(selected));
      expect(f.missions.verification, same(verification));
      expect(f.missions.stage, MissionStage.riddleUnlocked);
      expect(f.gps.reads, 1);
      expect(f.authService.refreshCalls, 1);
    },
  );

  testWidgets('M08 A logout A no restaura progreso de la sesión anterior', (
    tester,
  ) async {
    final f = await _mount(tester);
    await _openMission(tester, f, 'synthetic-mission');
    await _unlock(f);
    expect(f.missions.submitAnswer('mapa'), MissionAnswerResult.completed);
    await f.auth.signOut();
    await f.auth.signIn(
      email: 'a@example.invalid',
      password: 'test-only-password',
    );
    await tester.pumpAndSettle();
    expect(f.auth.user?.id, testAuthId);
    expect(f.missions.selectedMission, isNull);
    expect(f.missions.verification, isNull);
    expect(
      f.missions.progress['synthetic-mission'],
      MissionStage.awaitingLocation,
    );
  });

  testWidgets('M09 anónimo A descarta progreso sin transferirlo a la cuenta', (
    tester,
  ) async {
    final f = await _mount(tester, authenticated: false);
    await _openMission(tester, f, 'synthetic-mission');
    await _unlock(f);
    expect(f.missions.submitAnswer('mapa'), MissionAnswerResult.completed);
    await f.auth.signIn(
      email: 'a@example.invalid',
      password: 'test-only-password',
    );
    await tester.pumpAndSettle();
    expect(f.auth.user?.id, testAuthId);
    expect(f.missions.selectedMission, isNull);
    expect(
      f.missions.progress['synthetic-mission'],
      MissionStage.awaitingLocation,
    );
    expect(f.missions.verification, isNull);
  });

  testWidgets('M10 pérdida de sesión A deja una demostración anónima limpia', (
    tester,
  ) async {
    final f = await _mount(tester);
    await _openMission(tester, f, 'synthetic-mission');
    await _unlock(f);
    f.authService.emit(null);
    expect(f.auth.status, AuthStatus.unauthenticated);
    expect(f.missions.selectedMission, isNull);
    expect(f.missions.verification, isNull);
    expect(
      f.missions.progress['synthetic-mission'],
      MissionStage.awaitingLocation,
    );
    await tester.pumpAndSettle();
    f.router.go('/misiones');
    await tester.pumpAndSettle();
    await _openMission(tester, f, 'synthetic-mission');
    expect(find.byType(MissionLocationView), findsOneWidget);
    expect(f.missions.selectedMission?.id, 'synthetic-mission');
    expect(f.missions.stage, MissionStage.awaitingLocation);
  });

  testWidgets('M11 GPS tardío después de logout no desbloquea en anónimo', (
    tester,
  ) async {
    final f = await _mount(tester);
    await _openMission(tester, f, 'synthetic-mission');
    final pending = Completer<DeviceLocation>();
    f.gps.pending = pending;
    final verifying = f.missions.verifyLocation();
    expect(f.gps.reads, 1);
    await f.auth.signOut();
    pending.complete(syntheticReading(timestamp: DateTime.now()));
    await verifying;
    await tester.pumpAndSettle();
    expect(f.auth.user, isNull);
    expect(f.missions.selectedMission, isNull);
    expect(f.missions.verification, isNull);
    expect(f.missions.canAnswer, isFalse);
    expect(
      f.missions.progress['synthetic-mission'],
      MissionStage.awaitingLocation,
    );
  });

  testWidgets(
    'M12 cambio directo A B cancela GPS antes de cargar el perfil B',
    (tester) async {
      final f = await _mount(tester);
      await _openMission(tester, f, 'synthetic-mission');
      final pending = Completer<DeviceLocation>();
      final profileB = Completer<UserProfile?>();
      f.gps.pending = pending;
      f.authService.fetchProfile = (id) => profileB.future;
      final verifying = f.missions.verifyLocation();
      f.authService.emit(_b);
      final clearedDuringLoading =
          f.auth.status == AuthStatus.loading &&
          f.missions.selectedMission == null &&
          !f.missions.isVerifying;
      pending.complete(syntheticReading(timestamp: DateTime.now()));
      await verifying;
      profileB.complete(
        UserProfile.fromJson(
          profileFixture(authId: otherAuthId)..['id'] = _bProfile,
        ),
      );
      await tester.pumpAndSettle();
      expect(clearedDuringLoading, isTrue);
      expect(f.auth.user?.id, otherAuthId);
      expect(f.missions.selectedMission, isNull);
      expect(f.missions.verification, isNull);
      expect(f.missions.canAnswer, isFalse);
    },
  );

  testWidgets('M13 catálogo real de demostración sigue accesible sin sesión', (
    tester,
  ) async {
    final f = await _mount(tester, authenticated: false, configured: false);
    expect(f.auth.user, isNull);
    expect(find.byType(MissionListView), findsOneWidget);
    expect(f.missions.missions.map((m) => m.id), [
      'demo-mission-01',
      'demo-mission-02',
    ]);
    await _openMission(tester, f, 'demo-mission-02');
    expect(find.byType(MissionLocationView), findsOneWidget);
    expect(f.missions.selectedMission?.id, 'demo-mission-02');
    expect(f.missions.stage, MissionStage.awaitingLocation);
    expect(f.gps.reads, 0);
    expect(f.missions.canAnswer, isFalse);
  });

  testWidgets(
    'M14 GPS de una sesión A anterior no sirve al volver a entrar como A',
    (tester) async {
      final f = await _mount(tester);
      await _openMission(tester, f, 'synthetic-mission');
      final pending = Completer<DeviceLocation>();
      f.gps.pending = pending;
      final previousCheck = f.missions.verifyLocation();
      await f.auth.signOut();
      await f.auth.signIn(
        email: 'a@example.invalid',
        password: 'test-only-password',
      );
      expect(f.auth.user?.id, testAuthId);
      f.missions.selectMission('synthetic-mission');
      pending.complete(syntheticReading(timestamp: DateTime.now()));
      await previousCheck;
      await tester.pumpAndSettle();
      expect(f.missions.stage, MissionStage.awaitingLocation);
      expect(f.missions.verification, isNull);
      expect(f.missions.canAnswer, isFalse);
      f.gps.pending = null;
      f.gps.result = syntheticReading(timestamp: DateTime.now());
      await f.missions.verifyLocation();
      expect(f.missions.stage, MissionStage.riddleUnlocked);
      expect(f.gps.reads, 2);
    },
  );

  group('Comparación con CouponQrController real y HTTP simulado', () {
    late FakeAuthService authService;
    late AuthController auth;
    late CouponQrService service;
    late CouponQrController coupons;
    late MockClient client;
    late Future<http.Response> Function(http.Request) respond;
    var requests = 0;

    Future<void> loginA() =>
        auth.signIn(email: 'a@example.invalid', password: 'test-only-password');
    Future<void> toB() async {
      await auth.signOut();
      expect(coupons.result, isNull);
      expect(coupons.status, CouponQrStatus.signedOut);
      authService.login = () async => _b;
      await auth.signIn(
        email: 'b@example.invalid',
        password: 'test-only-password',
      );
      expect(auth.user?.id, otherAuthId);
      expect(auth.profile?.id, _bProfile);
    }

    http.Response ok(String title) => http.Response(
      jsonEncode({'estado': 'valido', 'titulo': title}),
      200,
      headers: {'content-type': 'application/json'},
    );

    setUp(() {
      authService = FakeAuthService()
        ..fetchProfile = (id) async => UserProfile.fromJson(
          profileFixture(authId: id)
            ..['id'] = id == testAuthId ? testProfileId : _bProfile,
        );
      auth = AuthController(authService);
      requests = 0;
      respond = (_) async => ok('Resultado sintético A');
      client = MockClient((r) {
        requests++;
        return respond(r);
      });
      service = CouponQrService(
        config: const SupabaseAuthConfig(
          url: 'https://session-characterization.invalid',
          publicKey: 'sb_publishable_test-only',
        ),
        authService: authService,
        client: client,
      );
      coupons = CouponQrController(
        authController: auth,
        couponService: service,
      );
    });
    tearDown(() async {
      coupons.dispose();
      service.close();
      client.close();
      auth.dispose();
      await authService.close();
    });

    test(
      'Q01 control: resultado A se limpia al cerrar sesión y entrar B',
      () async {
        await loginA();
        await coupons.validate(code: 'synthetic-code');
        expect(coupons.status, CouponQrStatus.loaded);
        expect(coupons.result, isNotNull);
        await toB();
        expect(coupons.status, CouponQrStatus.initial);
        expect(coupons.result, isNull);
        expect(coupons.error, isNull);
        expect(coupons.canRetry, isFalse);
        expect(requests, 1);
        _observation('Q01', {'account': 'B', 'previous_result_cleared': true});
      },
    );

    test(
      'Q02 control: HTTP pendiente de A no publica resultado en B',
      () async {
        await loginA();
        final pending = Completer<http.Response>();
        respond = (_) => pending.future;
        final validating = coupons.validate(code: 'synthetic-code');
        for (var i = 0; i < 20 && requests == 0; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(requests, 1);
        await toB();
        pending.complete(ok('Respuesta antigua A'));
        await validating;
        expect(coupons.status, CouponQrStatus.initial);
        expect(coupons.result, isNull);
        expect(coupons.error, isNull);
        respond = (_) async => ok('Resultado nuevo B');
        await coupons.validate(code: 'synthetic-code-b');
        expect(coupons.status, CouponQrStatus.loaded);
        expect(coupons.result?.title, 'Resultado nuevo B');
        expect(requests, 2);
        _observation('Q02', {
          'late_a_response_discarded': true,
          'new_b_request_works': true,
        });
      },
    );
  });
}
