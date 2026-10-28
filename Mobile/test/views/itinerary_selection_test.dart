import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/views/budget_view.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

void main() {
  late FakeAuthService authService;
  late AuthController auth;
  late BudgetController budget;
  late FakeItineraryService service;
  late ItineraryController controller;

  setUp(() {
    authService = FakeAuthService();
    auth = AuthController(authService);
    budget = BudgetController();
    service = FakeItineraryService()
      ..fetch = () async => [UserItinerary.fromJson(itineraryFixture())];
    controller = ItineraryController(
      authController: auth,
      budgetController: budget,
      itineraryService: service,
    );
  });
  tearDown(() async {
    controller.dispose();
    budget.dispose();
    auth.dispose();
    await authService.close();
  });

  Future<void> login() =>
      auth.signIn(email: 'test@example.invalid', password: 'test-only');
  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: BudgetView(controller: budget, itineraryController: controller),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> load(WidgetTester tester, {bool settle = true}) async {
    final button = find.byKey(const Key('load-itineraries'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  testWidgets(
    'sin sesión conserva demostración y no permite consultar ni simular',
    (tester) async {
      await mount(tester);
      expect(find.text('Demostración local'), findsOneWidget);
      expect(find.text('Costo total estimado'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('budget-total'))).data,
        r'$55.00 MXN',
      );
      await tester.ensureVisible(find.byKey(const Key('load-itineraries')));
      expect(
        find.text('Inicia sesión para consultar tus itinerarios.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('load-itineraries')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('request-simulation')))
            .onPressed,
        isNull,
      );
      expect(service.calls, 0);
      expect(budget.selectedItineraryId, isNull);
      expect(budget.optimizerService, isNull);
    },
  );

  testWidgets('perfil inexistente ofrece estado explícito sin consulta', (
    tester,
  ) async {
    authService.fetchProfile = (_) async => null;
    await login();
    await mount(tester);
    await tester.ensureVisible(find.byKey(const Key('load-itineraries')));
    expect(
      find.textContaining('No hay un perfil propio disponible'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('load-itineraries')))
          .onPressed,
      isNull,
    );
    expect(service.calls, 0);
  });

  testWidgets('carga y lista vacía sin inventar itinerarios', (tester) async {
    final pending = Completer<List<UserItinerary>>();
    service.fetch = () => pending.future;
    await login();
    await mount(tester);
    await load(tester, settle: false);
    expect(find.text('Consultando tus itinerarios...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('load-itineraries')))
          .onPressed,
      isNull,
    );
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(find.text('No tienes itinerarios disponibles.'), findsOneWidget);
    expect(budget.selectedItineraryId, isNull);
  });

  testWidgets('elige un itinerario propio sin habilitar la simulación real', (
    tester,
  ) async {
    await login();
    await mount(tester);
    await load(tester);
    final choose = find.byKey(const Key('select-itinerary-$ownItineraryId'));
    await tester.ensureVisible(choose);
    await tester.tap(choose);
    await tester.pumpAndSettle();
    expect(find.text('Itinerario propio seleccionado.'), findsOneWidget);
    expect(budget.selectedItineraryId, ownItineraryId);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('request-simulation')))
          .onPressed,
      isNull,
    );
    expect(budget.simulation, isNull);
    expect(budget.optimizerService, isNull);
    await tester.ensureVisible(find.text('Quitar selección'));
    await tester.tap(find.text('Quitar selección'));
    await tester.pumpAndSettle();
    expect(budget.selectedItineraryId, isNull);
  });

  testWidgets('varios itinerarios distinguen contenido listo y no generado', (
    tester,
  ) async {
    service.fetch = () async => [
      UserItinerary.fromJson(itineraryFixture()),
      UserItinerary.fromJson(
        itineraryFixture(
          id: secondItineraryId,
          name: 'Borrador de prueba',
          generated: false,
        ),
      ),
    ];
    await login();
    await mount(tester);
    await load(tester);
    expect(find.text('Viaje de prueba'), findsOneWidget);
    expect(find.text('Borrador de prueba'), findsOneWidget);
    expect(find.textContaining('Sin contenido generado.'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.byKey(const Key('select-itinerary-$secondItineraryId')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(
            find.byKey(const Key('select-itinerary-$ownItineraryId')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('errores permiten reintentar y no muestran datos sensibles', (
    tester,
  ) async {
    service.fetch = () async => throw StateError('test-only-secret');
    await login();
    await mount(tester);
    await load(tester);
    expect(find.byKey(const Key('itinerary-error')), findsOneWidget);
    expect(find.textContaining('test-only-secret'), findsNothing);
    expect(find.text('Viaje de prueba'), findsNothing);
    service.fetch = () async => [UserItinerary.fromJson(itineraryFixture())];
    await load(tester);
    expect(find.byKey(const Key('itinerary-error')), findsNothing);
    expect(find.text('Viaje de prueba'), findsOneWidget);
  });

  testWidgets('logout retira selección y nombres de la cuenta', (tester) async {
    await login();
    await mount(tester);
    await load(tester);
    controller.selectItinerary(ownItineraryId);
    await tester.pumpAndSettle();
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Viaje de prueba'), findsNothing);
    expect(find.byKey(const Key('itinerary-selected')), findsNothing);
    expect(budget.selectedItineraryId, isNull);
    expect(find.text('Demostración local'), findsOneWidget);
  });

  testWidgets('respuesta atrasada no repuebla la vista después de logout', (
    tester,
  ) async {
    final pending = Completer<List<UserItinerary>>();
    service.fetch = () => pending.future;
    await login();
    await mount(tester);
    await load(tester, settle: false);
    await auth.signOut();
    await tester.pumpAndSettle();
    pending.complete([UserItinerary.fromJson(itineraryFixture())]);
    await tester.pumpAndSettle();
    expect(find.text('Viaje de prueba'), findsNothing);
    expect(budget.selectedItineraryId, isNull);
  });

  testWidgets(
    'cambio de usuario elimina inmediatamente la selección presentada',
    (tester) async {
      await login();
      await mount(tester);
      await load(tester);
      controller.selectItinerary(ownItineraryId);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        authService.emit(const AuthUser(id: otherAuthId));
        expect(controller.itineraries, isEmpty);
        expect(budget.selectedItineraryId, isNull);
        // La escucha creada en setUp pertenece a la zona asíncrona real.
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(auth.status, AuthStatus.authenticated, reason: auth.message);
      expect(controller.status, ItineraryStatus.initial);
      expect(find.text('Viaje de prueba'), findsNothing);
      expect(budget.selectedItineraryId, isNull);
      expect(
        find.text('Consulta los itinerarios de tu cuenta para elegir uno.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'presupuesto local se conserva al consultar y seleccionar datos reales',
    (tester) async {
      await login();
      await mount(tester);
      await tester.enterText(find.byType(TextFormField), '90.25');
      await tester.ensureVisible(find.text('Aplicar presupuesto'));
      await tester.tap(find.text('Aplicar presupuesto'));
      await tester.pumpAndSettle();
      await load(tester);
      controller.selectItinerary(ownItineraryId);
      await tester.pumpAndSettle();
      expect(budget.budgetCents, 9025);
      expect(budget.totalEstimatedCents, 5500);
      expect(budget.activities.length, 3);
      expect(find.text('Actividades de demostración'), findsOneWidget);
    },
  );

  testWidgets('main inyecta consulta y selección en la ruta de presupuesto', (
    tester,
  ) async {
    final separateAuth = FakeAuthService()..user = testAuthUser;
    addTearDown(separateAuth.close);
    await tester.pumpWidget(
      MyApp(authService: separateAuth, itineraryService: service),
    );
    final router = GoRouter.of(tester.element(find.byType(WelcomeView)));
    await tester.pumpAndSettle();
    router.go('/presupuesto');
    await tester.pumpAndSettle();
    await load(tester);
    final view = tester.widget<BudgetView>(find.byType(BudgetView));
    expect(view.itineraryController, isNotNull);
    view.itineraryController!.selectItinerary(ownItineraryId);
    await tester.pumpAndSettle();
    expect(view.controller.selectedItineraryId, ownItineraryId);
    expect(view.controller.optimizerService, isNull);
    expect(view.controller.accessTokenProvider, isNull);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('request-simulation')))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
}
