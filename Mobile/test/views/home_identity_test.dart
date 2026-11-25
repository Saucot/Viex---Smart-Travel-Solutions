import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/supabase_auth_service.dart';
import 'package:viex/views/home_view.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';

void main() {
  const guestGreeting = 'Hola 👋';
  const profileA = UserProfile(
    id: testProfileId,
    authId: testAuthId,
    name: 'Andrea',
    email: 'andrea@example.invalid',
  );
  const userB = AuthUser(id: otherAuthId);
  const profileB = UserProfile(
    id: '44444444-4444-4444-8444-444444444444',
    authId: otherAuthId,
    name: 'Bruno',
    email: 'bruno@example.invalid',
  );

  Future<void> openHome(WidgetTester tester, FakeAuthService service) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(service.close);
    await tester.pumpWidget(MyApp(authService: service));
    final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
    router.go('/inicio');
    await tester.pumpAndSettle();
  }

  testWidgets('Inicio sin sesión muestra saludo neutral y avatar genérico', (
    tester,
  ) async {
    await openHome(tester, FakeAuthService());

    expect(find.text(guestGreeting), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CircleAvatar),
        matching: find.byIcon(Icons.person),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Inicio actualiza el nombre al cambiar de cuenta y al salir', (
    tester,
  ) async {
    final pendingProfile = Completer<UserProfile>();
    final service = FakeAuthService()
      ..user = testAuthUser
      ..fetchProfile = (id) async =>
          id == testAuthId ? profileA : await pendingProfile.future;
    await openHome(tester, service);
    expect(find.text('Hola, Andrea'), findsOneWidget);

    service.emit(userB);
    await tester.pump();
    expect(find.text('Hola, Andrea'), findsNothing);
    expect(find.text('Hola, Bruno'), findsNothing);
    expect(find.text(guestGreeting), findsOneWidget);

    pendingProfile.complete(profileB);
    await tester.pumpAndSettle();
    expect(find.text('Hola, Andrea'), findsNothing);
    expect(find.text('Hola, Bruno'), findsOneWidget);

    await tester
        .widget<HomeView>(find.byType(HomeView))
        .authController
        .signOut();
    await tester.pumpAndSettle();
    expect(find.text('Hola, Bruno'), findsNothing);
    expect(find.text(guestGreeting), findsOneWidget);
  });

  testWidgets('Inicio conserva el saludo neutral si falta el perfil', (
    tester,
  ) async {
    final service = FakeAuthService()
      ..user = testAuthUser
      ..fetchProfile = (_) async => null;
    await openHome(tester, service);

    expect(service.profileRequests, [testAuthId]);
    expect(find.text(guestGreeting), findsOneWidget);
  });

  testWidgets('Inicio retira el nombre si falla el perfil de otra cuenta', (
    tester,
  ) async {
    final service = FakeAuthService()
      ..user = testAuthUser
      ..fetchProfile = (id) async {
        if (id == testAuthId) return profileA;
        throw const AuthServiceException(AuthFailure.profile);
      };
    await openHome(tester, service);
    expect(find.text('Hola, Andrea'), findsOneWidget);

    service.emit(userB);
    await tester.pumpAndSettle();
    expect(service.profileRequests, [testAuthId, otherAuthId]);
    expect(find.text('Hola, Andrea'), findsNothing);
    expect(find.text(guestGreeting), findsOneWidget);
  });
}
