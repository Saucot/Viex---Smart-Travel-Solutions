import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/supabase_auth_service.dart';

import '../fixtures/auth_fixture.dart';

void main() {
  testWidgets('arranque sin sesión ofrece el acceso habitual', (tester) async {
    final service = FakeAuthService();
    addTearDown(service.close);
    await tester.pumpWidget(MyApp(authService: service));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar Sesión'), findsOneWidget);
    expect(service.restorationCalls, 0);
    expect(service.profileRequests, isEmpty);
  });

  testWidgets('arranque espera Auth y perfil antes de abrir Inicio', (
    tester,
  ) async {
    final restore = Completer<AuthUser?>();
    final profile = Completer<UserProfile?>();
    final service = FakeAuthService()..user = testAuthUser;
    service.restore = () => restore.future;
    service.fetchProfile = (_) => profile.future;
    addTearDown(service.close);
    await tester.pumpWidget(MyApp(authService: service));
    await tester.pump();
    expect(find.text('Restaurando tu sesión…'), findsOneWidget);
    expect(find.text('Iniciar Sesión'), findsNothing);
    expect(find.textContaining('Hola'), findsNothing);
    expect(service.profileRequests, isEmpty);
    restore.complete(testAuthUser);
    await tester.pump();
    expect(find.text('Comprobando tu perfil…'), findsOneWidget);
    expect(find.text('Iniciar Sesión'), findsNothing);
    profile.complete(
      UserProfile.fromJson(profileFixture()..['nombre'] = 'Alex Daniel'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hola, Alex'), findsOneWidget);
    expect(service.profileRequests, [testAuthId]);
    expect(service.loginCalls, 0);
  });

  testWidgets(
    'perfil ausente al restaurar permite reintentar desde el arranque',
    (tester) async {
      final service = FakeAuthService()..user = testAuthUser;
      service.fetchProfile = (_) async => null;
      addTearDown(service.close);
      await tester.pumpWidget(MyApp(authService: service));
      await tester.pumpAndSettle();
      expect(find.textContaining('no hay un perfil propio'), findsOneWidget);
      expect(find.text('Iniciar Sesión'), findsNothing);
      service.fetchProfile = (_) async =>
          UserProfile.fromJson(profileFixture());
      await tester.tap(find.text('Reintentar consulta del perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Hola, Usuario'), findsOneWidget);
      expect(service.restorationCalls, 1);
      expect(service.profileRequests, [testAuthId, testAuthId]);
    },
  );

  testWidgets('una sesión inválida no abre el contenido autenticado', (
    tester,
  ) async {
    final service = FakeAuthService()..user = testAuthUser;
    service.restore = () async {
      service.emit(null);
      throw const AuthServiceException(AuthFailure.session);
    };
    addTearDown(service.close);
    await tester.pumpWidget(MyApp(authService: service));
    await tester.pumpAndSettle();
    expect(find.textContaining('La sesión no es válida'), findsOneWidget);
    expect(find.text('Iniciar Sesión'), findsOneWidget);
    expect(find.textContaining('Hola'), findsNothing);
    expect(service.profileRequests, isEmpty);
  });
}
