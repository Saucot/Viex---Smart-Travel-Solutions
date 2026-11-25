import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/controllers/mission_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/supabase_auth_service.dart';
import 'package:viex/views/profile_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/map_itinerary_fixture.dart';
import '../fixtures/profile_color_fixture.dart';

const _profileA = UserProfile(
  id: testProfileId,
  authId: testAuthId,
  name: 'Álex de la Peña',
  email: 'alex@example.invalid',
);
const _userB = AuthUser(id: otherAuthId);
const _profileB = UserProfile(
  id: 'perfil-b',
  authId: otherAuthId,
  name: 'Bruno',
  email: 'bruno@example.invalid',
);
const _sky = Color(0xFFD9F4F7);
const _mint = Color(0xFFDCEFE1);
const _rose = Color(0xFFF8DCE5);
const _pearl = Color(0xFFE5E8EC);
final _brush = find.byTooltip('Personalizar color del encabezado');
final _avatar = find.byKey(const ValueKey('profile-avatar'));

Future<GoRouter> _mount(
  WidgetTester tester,
  MapTestRig rig, {
  String location = '/perfil',
  Size size = const Size(430, 932),
  double textScale = 1,
  MissionController? missions,
  FakeProfilePreferences? preferences,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(rig.dispose);
  if (missions != null) addTearDown(missions.dispose);
  final router = buildViexRouter(
    authController: rig.auth,
    budgetController: rig.budget,
    itineraryController: rig.itineraries,
    missionController: missions,
    profileColors: (preferences ?? FakeProfilePreferences()).newController(),
  );
  addTearDown(router.dispose);
  router.go(location);
  await tester.pumpWidget(
    MaterialApp.router(
      routerConfig: router,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0176A9)),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String label) async {
  await _tap(tester, _brush);
  await _tap(tester, find.byTooltip(label));
}

Future<void> _openProfile(WidgetTester tester) async {
  await _tap(tester, find.byTooltip('Abrir menú de cuenta'));
  await _tap(tester, find.text('Información de cuenta'));
}

bool? _isSelected(WidgetTester tester, String label) => tester
    .widget<IconButton>(
      find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == label,
      ),
    )
    .isSelected;

void _expectColor(WidgetTester tester, Color color) {
  final header = tester.widget<DecoratedBox>(
    find.byKey(const ValueKey('profile-header')),
  );
  expect((header.decoration as BoxDecoration).color, color);
  expect(tester.widget<CircleAvatar>(_avatar).backgroundColor, color);
}

void main() {
  testWidgets('una lectura tardía de A no cambia el color visible de B', (
    tester,
  ) async {
    final rig = MapTestRig();
    final pendingA = Completer<String?>();
    final reads = <String>[];
    final preferences = FakeProfilePreferences(
      onRead: (key) async {
        reads.add(key);
        return key == 'viex.profile.color.account.$testAuthId'
            ? pendingA.future
            : 'rose';
      },
    );
    rig.authService.fetchProfile = (id) async =>
        id == testAuthId ? _profileA : _profileB;
    rig.authService.emit(testAuthUser);
    await _mount(tester, rig, preferences: preferences);
    expect(find.text(_profileA.name), findsNWidgets(2));
    _expectColor(tester, _sky);

    rig.authService.emit(_userB);
    await tester.pumpAndSettle();
    expect(find.text(_profileB.name), findsNWidgets(2));
    _expectColor(tester, _rose);

    pendingA.complete('mint');
    await tester.pumpAndSettle();
    expect(find.text(_profileA.name), findsNothing);
    _expectColor(tester, _rose);
    expect(reads, [
      'viex.profile.color.account.$testAuthId',
      'viex.profile.color.account.$otherAuthId',
    ]);

    rig.authService.emit(testAuthUser);
    await tester.pumpAndSettle();
    _expectColor(tester, _mint);
  });

  testWidgets('el menú de cuenta abre Perfil con la sesión compartida', (
    tester,
  ) async {
    final rig = MapTestRig();
    rig.authService.fetchProfile = (_) async => _profileA;
    rig.authService.emit(testAuthUser);
    await _mount(tester, rig, location: '/inicio');

    expect(find.text('Hola, Álex de la Peña'), findsOneWidget);
    await _openProfile(tester);
    expect(find.byType(NavigationBar), findsNothing);
    expect(
      tester.widget<ProfileView>(find.byType(ProfileView)).authController,
      same(rig.auth),
    );
    expect(find.text('Mi perfil'), findsOneWidget);
    expect(find.text(_profileA.name), findsNWidgets(2));
    expect(find.text(_profileA.email), findsNWidgets(2));
    expect(find.text('ÁP'), findsOneWidget);
    await _tap(tester, find.byTooltip('Volver'));
    await _tap(
      tester,
      find.widgetWithText(NavigationDestination, 'Itinerarios'),
    );
    expect(find.text('Mis itinerarios'), findsOneWidget);
    expect(rig.authService.profileRequests, [testAuthId]);
  });

  testWidgets('el acceso de Misiones permite volver al catálogo', (
    tester,
  ) async {
    final rig = MapTestRig();
    final missions = MissionController(authController: rig.auth);
    final router = await _mount(
      tester,
      rig,
      location: '/misiones',
      missions: missions,
    );

    await _openProfile(tester);
    expect(find.byType(ProfileView), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Catálogo de misiones'), findsOneWidget);
  });

  for (final (name, initials) in [
    ('  Zoë  ', 'Z'),
    ('  A\u0301lex\t de  la\n Peña  ', 'A\u0301P'),
    ('李 江', '李江'),
    ('👩🏽‍🚀 Luna', '👩🏽‍🚀L'),
  ]) {
    testWidgets('iniciales por grafema para $initials', (tester) async {
      final rig = MapTestRig();
      rig.authService.fetchProfile = (_) async => UserProfile(
        id: testProfileId,
        authId: testAuthId,
        name: name,
        email: _profileA.email,
      );
      rig.authService.emit(testAuthUser);
      await _mount(tester, rig);

      expect(
        find.descendant(of: _avatar, matching: find.text(initials)),
        findsOneWidget,
      );
    });
  }

  testWidgets('invitado puede abrir el inicio de sesión existente', (
    tester,
  ) async {
    final rig = MapTestRig();
    await _mount(tester, rig);

    _expectColor(tester, _sky);
    expect(
      find.descendant(of: _avatar, matching: find.byIcon(Icons.person_outline)),
      findsOneWidget,
    );
    expect(find.text('Cerrar sesión'), findsNothing);
    await _tap(tester, find.widgetWithText(FilledButton, 'Iniciar sesión'));
    expect(find.text('Ver demostración sin iniciar sesión'), findsOneWidget);
  });

  for (final missing in [true, false]) {
    testWidgets(
      'el perfil anterior desaparece si el siguiente ${missing ? 'falta' : 'falla'}',
      (tester) async {
        final rig = MapTestRig();
        final next = Completer<UserProfile?>();
        rig.authService.fetchProfile = (id) async =>
            id == testAuthId ? _profileA : next.future;
        rig.authService.emit(testAuthUser);
        await _mount(tester, rig);
        await _tap(tester, _brush);

        rig.authService.emit(_userB);
        await tester.pump();
        expect(find.text('Comprobando sesión…'), findsOneWidget);
        expect(find.text(_profileA.name), findsNothing);
        expect(find.text(_profileA.email), findsNothing);
        expect(find.text('Color del encabezado'), findsNothing);

        if (missing) {
          next.complete(null);
        } else {
          next.completeError(const AuthServiceException(AuthFailure.profile));
        }
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            missing
                ? 'no hay un perfil propio'
                : 'No se pudo consultar tu perfil',
          ),
          findsOneWidget,
        );
        expect(find.text(_profileA.email), findsNothing);
        expect(_brush, findsNothing);
      },
    );
  }

  testWidgets('aplica los seis tonos, marca la selección y permite descartar', (
    tester,
  ) async {
    await _mount(tester, MapTestRig());

    _expectColor(tester, _sky);
    for (final (label, color) in [
      ('Lavanda', const Color(0xFFE5DDF5)),
      ('Menta', _mint),
      ('Arena', const Color(0xFFFBEACB)),
      ('Rosa', _rose),
      ('Gris perla', _pearl),
      ('Celeste VIEX', _sky),
    ]) {
      await _choose(tester, label);
      expect(find.text('Color del encabezado'), findsNothing);
      _expectColor(tester, color);
      await _tap(tester, _brush);
      expect(_isSelected(tester, label), true);
      expect(find.byIcon(Icons.check), findsOneWidget);
      await tester.tapAt(const Offset(30, 240));
      await tester.pumpAndSettle();
      expect(find.text('Color del encabezado'), findsNothing);
      _expectColor(tester, color);
    }
  });

  testWidgets(
    'aísla los colores de dos cuentas e invitado al navegar y salir',
    (tester) async {
      final rig = MapTestRig();
      final logout = Completer<void>();
      rig.authService.fetchProfile = (id) async =>
          id == testAuthId ? _profileA : _profileB;
      rig.authService.logout = () => logout.future;
      await _mount(tester, rig);
      await _choose(tester, 'Gris perla');

      rig.authService.emit(testAuthUser);
      await tester.pumpAndSettle();
      _expectColor(tester, _sky);
      await _choose(tester, 'Menta');
      await _tap(tester, find.byTooltip('Volver'));
      await _openProfile(tester);
      _expectColor(tester, _mint);

      rig.authService.emit(_userB);
      await tester.pumpAndSettle();
      _expectColor(tester, _sky);
      expect(find.text(_profileA.name), findsNothing);
      expect(find.text(_profileB.name), findsNWidgets(2));
      await _choose(tester, 'Rosa');

      rig.authService.emit(testAuthUser);
      await tester.pumpAndSettle();
      _expectColor(tester, _mint);
      rig.authService.emit(_userB);
      await tester.pumpAndSettle();
      _expectColor(tester, _rose);

      await tester.tap(find.text('Cerrar sesión'));
      await tester.pump();
      expect(rig.authService.logoutCalls, 1);
      expect(find.text(_profileB.email), findsNothing);
      logout.complete();
      await tester.pumpAndSettle();
      expect(
        find.text('Inicia sesión para ver los datos de tu cuenta.'),
        findsOneWidget,
      );
      _expectColor(tester, _pearl);
    },
  );

  testWidgets('pantalla y menú caben a 320 × 640 con texto al 130 %', (
    tester,
  ) async {
    final rig = MapTestRig();
    rig.authService.fetchProfile = (_) async => const UserProfile(
      id: testProfileId,
      authId: testAuthId,
      name: 'Alejandra Josefina de la Peña Hernández',
      email: 'alejandra.josefina.delapena.hernandez@example.invalid',
    );
    rig.authService.emit(testAuthUser);
    await _mount(tester, rig, size: const Size(320, 640), textScale: 1.3);

    await _tap(tester, _brush);
    expect(find.text('Color del encabezado'), findsOneWidget);
    for (final label in [
      'Celeste VIEX',
      'Lavanda',
      'Menta',
      'Arena',
      'Rosa',
      'Gris perla',
    ]) {
      final rect = tester.getRect(find.byTooltip(label));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.bottom, lessThanOrEqualTo(640));
    }
    await _tap(tester, find.byTooltip('Gris perla'));
    _expectColor(tester, _pearl);
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 100);
    expect(tester.takeException(), isNull);
  });
}
