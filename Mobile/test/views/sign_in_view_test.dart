import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/supabase_auth_service.dart';
import 'package:viex/views/sign_in_view.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';

void main() {
  final submitButton = find.widgetWithText(FilledButton, 'Iniciar sesión');

  Future<GoRouter> openLogin(
    WidgetTester tester, {
    AuthService? service,
    Size size = const Size(430, 1100),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MyApp(authService: service ?? const UnavailableAuthService()),
    );
    final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
    router.go('/iniciar-sesion');
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> fillForm(WidgetTester tester) async {
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'test@example.invalid',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'test-only-password',
    );
    await tester.ensureVisible(submitButton);
  }

  FakeAuthService fake() {
    final service = FakeAuthService();
    addTearDown(service.close);
    return service;
  }

  testWidgets('sin sesión no se ofrece cerrar sesión', (tester) async {
    await openLogin(tester, service: fake());
    expect(find.text('Cerrar sesión'), findsNothing);
  });

  testWidgets('sesión autenticada permite logout y oculta después la acción', (
    tester,
  ) async {
    final service = fake()..user = testAuthUser;
    await openLogin(tester, service: service);
    expect(service.profileRequests, [testAuthId]);
    expect(find.text('Cerrar sesión'), findsOneWidget);
    await tester.ensureVisible(find.text('Cerrar sesión'));
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(service.currentUser, isNull);
    expect(service.logoutCalls, 1);
    expect(find.text('Cerrar sesión'), findsNothing);
  });

  testWidgets('login pendiente sin sesión no ofrece cerrar sesión', (
    tester,
  ) async {
    final pending = Completer<AuthUser>();
    final service = fake()..login = () => pending.future;
    await openLogin(tester, service: service);
    await fillForm(tester);
    await tester.tap(submitButton);
    await tester.pump();
    expect(service.currentUser, isNull);
    expect(find.text('Cerrar sesión'), findsNothing);
    pending.complete(testAuthUser);
    await tester.pumpAndSettle();
  });

  testWidgets('login navega únicamente después de confirmar perfil propio', (
    tester,
  ) async {
    final service = fake();
    final pending = Completer<UserProfile?>();
    service.fetchProfile = (_) => pending.future;
    final router = await openLogin(tester, service: service);
    await fillForm(tester);
    await tester.tap(submitButton);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/iniciar-sesion');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Iniciando sesión…'),
          )
          .onPressed,
      isNull,
    );
    pending.complete(UserProfile.fromJson(profileFixture()));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/inicio');
    expect(service.loginCalls, 1);
  });

  testWidgets('perfil ausente no navega y permite cerrar sesión', (
    tester,
  ) async {
    final service = fake()..fetchProfile = (_) async => null;
    final router = await openLogin(tester, service: service);
    await fillForm(tester);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/iniciar-sesion');
    expect(find.textContaining('no hay un perfil propio'), findsOneWidget);
    final password = tester.widget<TextFormField>(
      find.byType(TextFormField).at(1),
    );
    expect(password.controller!.text, isEmpty);
    await tester.ensureVisible(find.text('Cerrar sesión'));
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(service.currentUser, isNull);
    expect(find.text('Cerrar sesión'), findsNothing);
  });

  testWidgets('sin configuración comunica el problema sin simular acceso', (
    tester,
  ) async {
    final diagnostics = <String?>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) =>
        diagnostics.add(message);
    try {
      final router = await openLogin(tester);
      await fillForm(tester);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'El inicio de sesión no está disponible en este momento. '
          'Inténtalo más tarde.',
        ),
        findsOneWidget,
      );
      expect(find.text('Cerrar sesión'), findsNothing);
      final travelerMessage = tester
          .widget<Text>(find.byKey(const Key('auth-message')))
          .data!;
      for (final technicalDetail in [
        'Supabase',
        'SUPABASE_URL',
        'SUPABASE_PUBLISHABLE_KEY',
        'SUPABASE_ANON_KEY',
        'HTTPS',
      ]) {
        expect(travelerMessage, isNot(contains(technicalDetail)));
      }
      expect(diagnostics, [
        'VIEX Auth [configuration]: '
            '${const AuthServiceException(AuthFailure.configuration).message}',
      ]);
      for (final secret in ['test-only-password', 'test@example.invalid']) {
        expect(diagnostics.join(), isNot(contains(secret)));
      }
      expect(router.routeInformationProvider.value.uri.path, '/iniciar-sesion');
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        isEmpty,
      );
    } finally {
      debugPrint = originalDebugPrint;
    }
  });

  for (final failure in [AuthFailure.credentials, AuthFailure.network]) {
    testWidgets('login muestra error ${failure.name} y conserva la ruta', (
      tester,
    ) async {
      final service = fake()
        ..login = () async => throw AuthServiceException(failure);
      final router = await openLogin(tester, service: service);
      await fillForm(tester);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();
      expect(find.text(AuthServiceException(failure).message), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/iniciar-sesion');
      expect(find.textContaining('test-only-password'), findsNothing);
      expect(find.text('Cerrar sesión'), findsNothing);
    });
  }

  testWidgets('campos vacíos no envían credenciales al servicio', (
    tester,
  ) async {
    final service = fake();
    await openLogin(tester, service: service);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();
    expect(service.loginCalls, 0);
    expect(find.text('Ingresa un correo válido'), findsOneWidget);
    expect(find.text('Ingresa una contraseña'), findsOneWidget);
  });

  testWidgets(
    'demostración sigue separada y no autentica ni invoca optimizador',
    (tester) async {
      final service = fake();
      final router = await openLogin(tester, service: service);
      await tester.ensureVisible(
        find.text('Ver demostración sin iniciar sesión'),
      );
      await tester.tap(find.text('Ver demostración sin iniciar sesión'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/inicio');
      expect(service.loginCalls, 0);
      expect(service.currentUser, isNull);
    },
  );

  testWidgets(
    'volver atrás durante login no permite navegar por respuesta atrasada',
    (tester) async {
      final pending = Completer<AuthUser>();
      final service = fake()..login = () => pending.future;
      final router = await openLogin(tester, service: service);
      await fillForm(tester);
      await tester.tap(submitButton);
      await tester.pump();
      router.go('/bienvenida');
      await tester.pump();
      pending.complete(testAuthUser);
      await tester.pumpAndSettle();
      expect(find.byType(SignInView), findsNothing);
      expect(router.routeInformationProvider.value.uri.path, '/bienvenida');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('permite mostrar y ocultar la contraseña en inicio de sesión', (
    tester,
  ) async {
    await openLogin(tester, service: fake());
    final passwordField = find.byType(TextField).at(1);
    expect(tester.widget<TextField>(passwordField).obscureText, isTrue);
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(tester.widget<TextField>(passwordField).obscureText, isFalse);
    await tester.tap(find.byTooltip('Ocultar contraseña'));
    await tester.pump();
    expect(tester.widget<TextField>(passwordField).obscureText, isTrue);
  });

  testWidgets('Continuar con Google exige aceptar términos en diálogo antes de autenticar', (
    tester,
  ) async {
    final service = fake();
    final router = await openLogin(tester, service: service);
    expect(find.text('o'), findsOneWidget);
    final googleButton = find.text('Continuar con Google');
    await tester.ensureVisible(googleButton);
    await tester.tap(googleButton);
    await tester.pumpAndSettle();
    expect(find.text('Términos y condiciones'), findsOneWidget);
    expect(find.textContaining('se creará una con tu correo'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(service.googleLoginCalls, 0);
    expect(router.routeInformationProvider.value.uri.path, '/iniciar-sesion');

    await tester.tap(googleButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar y continuar'));
    await tester.pumpAndSettle();
    expect(service.googleLoginCalls, 1);
    expect(service.profileRequests, [testAuthId]);
    expect(router.routeInformationProvider.value.uri.path, '/inicio');
  });

  testWidgets('cancelar selector de Google deja la vista limpia sin error', (
    tester,
  ) async {
    final service = fake()..googleLogin = () async => null;
    final router = await openLogin(tester, service: service);
    await tester.ensureVisible(find.text('Continuar con Google'));
    await tester.tap(find.text('Continuar con Google'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar y continuar'));
    await tester.pumpAndSettle();
    expect(service.googleLoginCalls, 1);
    expect(find.byKey(const Key('auth-message')), findsNothing);
    expect(router.routeInformationProvider.value.uri.path, '/iniciar-sesion');
  });

  testWidgets('error de configuración Google oculta detalles técnicos al viajero', (
    tester,
  ) async {
    final service = fake()
      ..googleLogin = () async =>
          throw const AuthServiceException(AuthFailure.googleConfiguration);
    final router = await openLogin(tester, service: service);
    await tester.ensureVisible(find.text('Continuar con Google'));
    await tester.tap(find.text('Continuar con Google'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aceptar y continuar'));
    await tester.pumpAndSettle();
    final message = tester
        .widget<Text>(find.byKey(const Key('auth-message')))
        .data!;
    expect(message, contains('Google no está disponible'));
    expect(message, isNot(contains('GOOGLE_WEB_CLIENT_ID')));
    expect(router.routeInformationProvider.value.uri.path, '/iniciar-sesion');
  });

  for (final size in [const Size(320, 640), const Size(360, 800)]) {
    testWidgets('inicio de sesión con Google sin overflow a 150% en $size', (
      tester,
    ) async {
      await openLogin(tester, service: fake(), size: size, scale: 1.5);
      await tester.ensureVisible(find.text('Continuar con Google'));
      await tester.pumpAndSettle();
      expect(find.text('Continuar con Google').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
