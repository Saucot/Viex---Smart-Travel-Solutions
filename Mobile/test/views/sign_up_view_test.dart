import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/supabase_auth_service.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';

const _testPassword = ' test-only-password ';
final _submit = find.widgetWithText(FilledButton, 'Crear cuenta');

Future<GoRouter> _mount(
  WidgetTester tester,
  FakeAuthService service, {
  String path = '/registro',
  Size size = const Size(393, 852),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(service.close);
  await tester.pumpWidget(MyApp(authService: service));
  final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
  router.go(path);
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(
  WidgetTester tester,
  Finder finder, {
  bool settle = true,
}) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Future<void> _enter(WidgetTester tester, int index, String value) async {
  final field = find.byType(TextFormField).at(index);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pump();
}

Future<void> _fill(
  WidgetTester tester, {
  String email = ' test@example.invalid ',
  String confirmation = _testPassword,
}) async {
  final values = [
    '  Álex Daniel  ',
    " D’Ávila-López de la Cruz ",
    email,
    _testPassword,
    confirmation,
  ];
  for (var i = 0; i < values.length; i++) {
    await _enter(tester, i, values[i]);
  }
}

Future<void> _acceptTerms(WidgetTester tester) =>
    _tap(tester, find.text('Términos y condiciones'));

void main() {
  testWidgets('bloquea nombres en blanco, correo vacío y contraseña vacía', (
    tester,
  ) async {
    final service = FakeAuthService();
    await _mount(tester, service);
    await _enter(tester, 0, '   ');
    await _enter(tester, 1, '   ');
    await _tap(tester, _submit);
    expect(find.text('Completa este campo'), findsNWidgets(2));
    expect(find.text('Ingresa un correo válido'), findsOneWidget);
    expect(find.text('Mínimo 8 caracteres'), findsOneWidget);
    expect(find.text('Las contraseñas deben coincidir'), findsOneWidget);
    expect(service.registrationCalls, 0);
  });

  testWidgets(
    'rechaza correo inválido y comparación de contraseña con espacios distintos',
    (tester) async {
      final service = FakeAuthService();
      await _mount(tester, service);
      await _fill(
        tester,
        email: 'usuario@',
        confirmation: _testPassword.trim(),
      );
      await _acceptTerms(tester);
      await _tap(tester, _submit);
      expect(find.text('Ingresa un correo válido'), findsOneWidget);
      expect(find.text('Las contraseñas deben coincidir'), findsOneWidget);
      expect(service.registrationCalls, 0);
    },
  );

  testWidgets(
    'alta pendiente mantiene el origen del login e informa sin prometer entrega',
    (tester) async {
      final service = FakeAuthService();
      final router = await _mount(tester, service, path: '/explorar');
      router.push('/iniciar-sesion');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Registrarse'));
      await _fill(tester);
      await _tap(tester, _submit);
      expect(find.text('Acepta los términos para continuar.'), findsOneWidget);
      expect(service.registrationCalls, 0);
      await _acceptTerms(tester);
      await _tap(tester, _submit);
      expect(service.registrationCalls, 1);
      expect(service.profileRequests, isEmpty);
      expect(service.currentUser, isNull);
      expect(router.state.uri.path, '/registro');
      expect(find.text('Confirma tu correo'), findsOneWidget);
      expect(find.text('test@example.invalid'), findsOneWidget);
      expect(find.textContaining('Si recibes un enlace'), findsOneWidget);
      expect(find.textContaining('correo no deseado'), findsOneWidget);
      expect(find.textContaining('Cuenta creada'), findsNothing);
      await _tap(tester, find.text('Ir a iniciar sesión'));
      expect(router.state.uri.path, '/iniciar-sesion');
      await _enter(tester, 0, 'test@example.invalid');
      await _enter(tester, 1, _testPassword);
      await _tap(tester, find.widgetWithText(FilledButton, 'Iniciar sesión'));
      expect(router.state.uri.path, '/explorar');
    },
  );

  testWidgets(
    'botón y campos deshabilitados durante el alta; salir ignora el resultado',
    (tester) async {
      final pending = Completer<AuthUser?>();
      final service = FakeAuthService()..register = () => pending.future;
      final router = await _mount(tester, service);
      await _fill(tester);
      await _acceptTerms(tester);
      await _tap(tester, _submit, settle: false);
      final button = find.widgetWithText(FilledButton, 'Registrando…');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
        isFalse,
      );
      expect(service.registrationCalls, 1);
      router.go('/explorar');
      await tester.pump();
      pending.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('Confirma tu correo'), findsNothing);
      expect(find.text('Explorar'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'una sesión válida muestra saludo, nombre completo e iniciales en VIEX',
    (tester) async {
      final service = FakeAuthService()
        ..register = (() async => testAuthUser)
        ..fetchProfile = (id) async => UserProfile.fromJson(
          profileFixture(authId: id)
            ..['nombre'] = 'Alex Daniel'
            ..['apellidos'] = 'Moreno García',
        );
      final router = await _mount(tester, service);
      await _fill(tester);
      await _acceptTerms(tester);
      await _tap(tester, _submit);
      expect(router.state.uri.path, '/inicio');
      expect(find.text('Hola, Alex'), findsOneWidget);
      expect(find.text('AM'), findsOneWidget);
      await _tap(tester, find.byTooltip('Abrir menú de cuenta'));
      expect(find.text('Alex Daniel Moreno García'), findsOneWidget);
      await _tap(tester, find.text('Información de cuenta'));
      expect(find.text('Alex Daniel Moreno García'), findsNWidgets(2));
      expect(find.text('AM'), findsOneWidget);
      await _tap(tester, find.text('Cerrar sesión'));
      expect(find.text('Alex Daniel Moreno García'), findsNothing);
    },
  );

  testWidgets('alta con sesión vuelve a la sección previa sin repetir login', (
    tester,
  ) async {
    final service = FakeAuthService()..register = () async => testAuthUser;
    final router = await _mount(tester, service, path: '/explorar');
    router.push('/iniciar-sesion');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Registrarse'));
    await _fill(tester);
    await _acceptTerms(tester);
    await _tap(tester, _submit);
    expect(router.state.uri.path, '/explorar');
    expect(router.canPop(), isFalse);
    expect(service.registrationCalls, 1);
    expect(service.loginCalls, 0);
    expect(service.logoutCalls, 0);
    expect(service.profileRequests, [testAuthId]);
  });

  testWidgets(
    'si falla el perfil se reintenta la lectura sin volver a registrar',
    (tester) async {
      final service = FakeAuthService();
      service.register = () async => testAuthUser;
      service.fetchProfile = (_) async =>
          throw const AuthServiceException(AuthFailure.network);
      final router = await _mount(tester, service);
      await _fill(tester);
      await _acceptTerms(tester);
      await _tap(tester, _submit);
      expect(router.state.uri.path, '/registro');
      expect(find.textContaining('No se pudo conectar'), findsOneWidget);
      expect(find.text('Iniciar Sesión'), findsNothing);
      service.fetchProfile = (id) async =>
          UserProfile.fromJson(profileFixture(authId: id));
      await _tap(tester, find.text('Reintentar consulta del perfil'));
      expect(router.state.uri.path, '/inicio');
      expect(service.profileRequests, [testAuthId, testAuthId]);
      expect(service.registrationCalls, 1);
      expect(service.loginCalls, 0);
    },
  );

  testWidgets('alta fallida informa el problema y permite reintentar', (
    tester,
  ) async {
    final service = FakeAuthService()
      ..register = () async =>
          throw const AuthServiceException(AuthFailure.network);
    await _mount(tester, service);
    await _fill(tester);
    await _acceptTerms(tester);
    await _tap(tester, _submit);
    expect(find.textContaining('No se pudo conectar'), findsOneWidget);
    expect(find.text('Confirma tu correo'), findsNothing);
    service.register = () async => null;
    await _tap(tester, _submit);
    expect(service.registrationCalls, 2);
    expect(find.text('Confirma tu correo'), findsOneWidget);
  });

  for (final size in [const Size(320, 640), const Size(360, 800)]) {
    testWidgets('registro con teclado, scroll y texto al 130 % en $size', (
      tester,
    ) async {
      final service = FakeAuthService();
      await _mount(tester, service, size: size, scale: 1.3);
      await _enter(tester, 3, _testPassword);
      expect(tester.testTextInput.isVisible, isTrue);
      tester.view.viewInsets = const FakeViewPadding(bottom: 246);
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Mostrar contraseña'));
      final password = find.byType(TextField).at(3);
      expect(tester.widget<TextField>(password).obscureText, isFalse);
      await _tap(tester, find.byTooltip('Ocultar contraseña'));
      expect(tester.widget<TextField>(password).obscureText, isTrue);
      await _enter(tester, 4, _testPassword);
      await tester.ensureVisible(_submit);
      await tester.pumpAndSettle();
      expect(_submit.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Registrarse con Google exige aceptar términos y vuelve a sección previa', (
    tester,
  ) async {
    final service = FakeAuthService();
    final router = await _mount(tester, service, path: '/explorar');
    router.push('/registro');
    await tester.pumpAndSettle();
    expect(find.text('o'), findsOneWidget);

    final googleButton = find.text('Registrarse con Google');
    await _tap(tester, googleButton);
    expect(find.text('Acepta los términos para continuar.'), findsOneWidget);
    expect(service.googleLoginCalls, 0);

    await _acceptTerms(tester);
    await _tap(tester, googleButton);
    expect(service.googleLoginCalls, 1);
    expect(service.profileRequests, [testAuthId]);
    expect(router.state.uri.path, '/explorar');
  });

  testWidgets('Registrarse con Google maneja cancelación limpia y perfil ausente', (
    tester,
  ) async {
    final service = FakeAuthService()..googleLogin = () async => null;
    final router = await _mount(tester, service);
    await _acceptTerms(tester);
    final googleButton = find.text('Registrarse con Google');
    await _tap(tester, googleButton);
    expect(service.googleLoginCalls, 1);
    expect(find.byKey(const Key('registration-message')), findsNothing);
    expect(router.state.uri.path, '/registro');

    service
      ..googleLogin = (() async => testAuthUser)
      ..fetchProfile = ((_) async => null);
    await _tap(tester, googleButton);
    expect(find.textContaining('no hay un perfil propio'), findsOneWidget);
    expect(router.state.uri.path, '/registro');

    service.fetchProfile = (id) async =>
        UserProfile.fromJson(profileFixture(authId: id));
    await _tap(tester, find.text('Reintentar consulta del perfil'));
    expect(router.state.uri.path, '/inicio');
    expect(service.googleLoginCalls, 2);
  });

  for (final size in [const Size(320, 640), const Size(360, 800)]) {
    testWidgets('registro con Google sin overflow a 150% en $size', (
      tester,
    ) async {
      final service = FakeAuthService();
      await _mount(tester, service, size: size, scale: 1.5);
      final googleButton = find.text('Registrarse con Google');
      await tester.ensureVisible(googleButton);
      await tester.pumpAndSettle();
      expect(googleButton.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
