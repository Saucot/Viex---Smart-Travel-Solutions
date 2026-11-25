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
  Future<GoRouter> openLogin(
    WidgetTester tester, {
    AuthService? service,
  }) async {
    tester.view.physicalSize = const Size(430, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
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
    await tester.ensureVisible(find.text('Iniciar sesión con correo'));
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
    await tester.tap(find.text('Iniciar sesión con correo'));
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
    await tester.tap(find.text('Iniciar sesión con correo'));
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
    await tester.tap(find.text('Iniciar sesión con correo'));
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
      await tester.tap(find.text('Iniciar sesión con correo'));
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
      await tester.tap(find.text('Iniciar sesión con correo'));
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
    await tester.tap(find.text('Iniciar sesión con correo'));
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
      await tester.tap(find.text('Iniciar sesión con correo'));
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
}
