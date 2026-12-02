import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/main.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/views/widgets/natural_travel.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/device_location_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

Finder _tab(String name) => find.widgetWithText(NavigationDestination, name);
final _account = find.byTooltip('Abrir menú de cuenta');
final _down = find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable && widget.axisDirection == AxisDirection.down,
);

Future<GoRouter> _mount(
  WidgetTester tester, {
  Size size = const Size(393, 852),
  double scale = 1,
  FakeAuthService? auth,
  FakeItineraryService? itineraries,
  FakeDeviceLocationService? location,
  DateTime Function()? clock,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  if (auth != null) addTearDown(auth.close);
  await tester.pumpWidget(
    auth == null
        ? const MyApp()
        : itineraries == null
        ? MyApp(authService: auth)
        : MyApp(
            authService: auth,
            itineraryService: itineraries,
            itineraryLocationService: location,
            clock: clock,
          ),
  );
  return GoRouter.of(tester.element(find.byType(WelcomeView)));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'el inicio de sesión desde el menú regresa a la sección de origen',
    (tester) async {
      final service = FakeAuthService();
      final router = await _mount(tester, auth: service);
      router.go('/explorar');
      await tester.pumpAndSettle();
      await _tap(tester, _account);
      await _tap(tester, find.text('Iniciar sesión'));
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'demo@example.invalid',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'test-only-password',
      );
      await _tap(tester, find.widgetWithText(FilledButton, 'Iniciar sesión'));
      expect(service.loginCalls, 1);
      expect(service.profileRequests, [testAuthId]);
      expect(find.widgetWithText(FilledButton, 'Iniciar sesión'), findsNothing);
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/explorar',
      );
      await tester.scrollUntilVisible(
        find.text('Consultar cupón'),
        220,
        scrollable: _down,
      );
      expect(find.text('Consultar cupón'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
    },
  );

  for (final (size, scale) in [
    (const Size(320, 640), 1.3),
    (const Size(320, 640), 1.0),
    (const Size(360, 800), 1.3),
    (const Size(360, 800), 1.0),
    (const Size(393, 852), 1.0),
    (const Size(393, 852), 1.3),
    (const Size(480, 1000), 1.3),
    (const Size(480, 1000), 1.0),
  ]) {
    testWidgets('navegación, menú y formularios a $size · $scale', (
      tester,
    ) async {
      final router = await _mount(tester, size: size, scale: scale);
      expect(tester.takeException(), isNull);
      router.go('/inicio');
      await tester.pumpAndSettle();
      for (final (index, label) in [
        'Inicio',
        'Explorar',
        'Itinerarios',
        'Misiones',
      ].indexed) {
        await _tap(tester, _tab(label));
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          index,
        );
        await _tap(tester, _account);
        expect(find.text('Información de cuenta'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Información de cuenta'), findsNothing);
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          index,
        );
      }

      router.go('/itinerarios/crear');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Revisar preferencias'));
      expect(find.text('Elige la fecha de inicio'), findsOneWidget);
      expect(find.text('Elige al menos un interés'), findsOneWidget);
      expect(find.text('Resumen del viaje'), findsNothing);
      router.go('/registro');
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(FilledButton, 'Crear cuenta'));
      expect(find.text('Las contraseñas deben coincidir'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Personalización abre la brocha y vuelve a la sección anterior', (
    tester,
  ) async {
    final router = await _mount(tester);
    router.go('/explorar');
    await tester.pumpAndSettle();
    await _tap(tester, _account);
    await _tap(tester, find.text('Personalización cromática'));
    expect(find.text('Color del encabezado'), findsOneWidget);
    await _tap(tester, find.byTooltip('Lavanda'));
    await _tap(tester, find.byTooltip('Volver'));
    await tester.scrollUntilVisible(
      find.text('Consultar cupón'),
      220,
      scrollable: _down,
    );
    expect(find.text('Consultar cupón'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
  });

  testWidgets(
    'el menú oculta cuenta anterior al cambiar y permite cerrar sesión',
    (tester) async {
      final service = FakeAuthService()
        ..user = testAuthUser
        ..fetchProfile = (id) async => UserProfile.fromJson(
          profileFixture(authId: id)
            ..['nombre'] = id == testAuthId ? 'Ada Norte' : 'Bruno Sur'
            ..['email'] = id == testAuthId
                ? 'ada@example.invalid'
                : 'bruno@example.invalid',
        );
      final router = await _mount(tester, auth: service);
      router.go('/explorar');
      await tester.pumpAndSettle();
      await _tap(tester, _account);
      expect(find.text('Ada Norte'), findsOneWidget);
      service.emit(const AuthUser(id: otherAuthId));
      await tester.pumpAndSettle();
      expect(find.text('ada@example.invalid'), findsNothing);
      expect(find.text('Bruno Sur'), findsOneWidget);
      await _tap(tester, find.text('Cerrar sesión'));
      expect(service.currentUser, isNull);
      expect(find.text('Bruno Sur'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Consultar cupón'),
        220,
        scrollable: _down,
      );
      expect(find.text('Consultar cupón'), findsOneWidget);
    },
  );

  testWidgets(
    'Explorar conserva la búsqueda y el filtro entre pestañas, QR y detalle',
    (tester) async {
      final router = await _mount(tester);
      router.go('/explorar');
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Filtros'));
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Cultura'));
      await tester.enterText(find.byType(TextField), '   BARRO  ');
      await tester.pumpAndSettle();
      await _tap(tester, _tab('Inicio'));
      await _tap(tester, _tab('Explorar'));
      expect(find.widgetWithText(InputChip, 'Cultura'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Consultar cupón'),
        220,
        scrollable: _down,
      );
      await _tap(tester, find.text('Consultar cupón'));
      expect(find.text('La consulta no está disponible.'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -120,
        scrollable: _down,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        '   BARRO  ',
      );
      await tester.scrollUntilVisible(
        find.text('Clase de Barro Local').hitTestable(),
        120,
        scrollable: _down,
      );
      await tester.pumpAndSettle();
      expect(find.text('Hiking'), findsNothing);
      await _tap(tester, find.text('Clase de Barro Local'));
      expect(find.text('Cultura · Demostración'), findsOneWidget);
      await _tap(tester, find.byTooltip('Volver'));
      expect(find.text('Clase de Barro Local').hitTestable(), findsOneWidget);
      expect(find.text('Hiking'), findsNothing);
    },
  );

  testWidgets(
    'Explorar conserva los controles de búsqueda al cambiar de identidad',
    (tester) async {
      final service = FakeAuthService();
      final router = await _mount(tester, auth: service);
      router.go('/explorar');
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Filtros'));
      await _tap(tester, find.widgetWithText(ChoiceChip, 'Cultura'));
      await tester.enterText(find.byType(TextField), 'Barro');
      await tester.pumpAndSettle();
      await _tap(tester, _tab('Itinerarios'));
      service.emit(testAuthUser);
      await tester.pumpAndSettle();
      await _tap(tester, _tab('Explorar'));

      final search = find.byType(TextField);
      expect(tester.widget<TextField>(search).enabled, isFalse);
      expect(tester.widget<TextField>(search).controller?.text, isEmpty);
      expect(find.byTooltip('Filtros'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) => widget is IconButton && widget.tooltip == 'Filtros',
              ),
            )
            .onPressed,
        isNull,
      );
      expect(find.byType(InputChip), findsNothing);
      expect(
        find.text(
          'La búsqueda y los filtros estarán disponibles con el catálogo.',
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('El catálogo de experiencias aún no está disponible.'),
        130,
        scrollable: _down,
      );
      expect(find.text('Clase de Barro Local'), findsNothing);

      await _tap(tester, _tab('Itinerarios'));
      service.emit(null);
      await tester.pumpAndSettle();
      await _tap(tester, _tab('Explorar'));
      expect(tester.widget<TextField>(search).enabled, isTrue);
      expect(tester.widget<TextField>(search).controller?.text, isEmpty);
      expect(find.byType(InputChip), findsNothing);
    },
  );

  for (final guest in [true, false]) {
    testWidgets(
      'la planificación valida fechas y separa la demostración con servicio indisponible ($guest)',
      (tester) async {
        final service = FakeAuthService();
        if (!guest) service.user = testAuthUser;
        final router = await _mount(tester, auth: service);
        router.go('/itinerarios/crear');
        await tester.pumpAndSettle();
        expect(find.text('Comarca Lagunera'), findsOneWidget);
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'Salida cultural',
        );
        await _tap(tester, find.text('Cultura'));
        await tester.enterText(find.byType(TextFormField).at(1), '350,50');
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final tomorrow = DateTime(today.year, today.month, today.day + 1);
        Future<void> pick(
          String label,
          DateTime date, {
          required DateTime expectedFirstDate,
        }) async {
          await _tap(tester, find.textContaining(label).first);
          final picker = tester.widget<CalendarDatePicker>(
            find.byType(CalendarDatePicker),
          );
          expect(picker.firstDate, expectedFirstDate);
          picker.onDateChanged(date);
          await tester.pumpAndSettle();
          await _tap(tester, find.text('Aceptar'));
        }

        await pick('Finalización', today, expectedFirstDate: today);
        await pick('Inicio', tomorrow, expectedFirstDate: today);
        await _tap(tester, find.text('Revisar preferencias'));
        expect(
          find.textContaining('La fecha final debe ser igual'),
          findsOneWidget,
        );
        await pick('Finalización', tomorrow, expectedFirstDate: tomorrow);
        await _tap(tester, find.text('Revisar preferencias'));
        expect(find.text('Salida cultural'), findsOneWidget);
        expect(find.text('Comarca Lagunera'), findsOneWidget);
        if (guest) {
          expect(find.text('Vista previa de demostración'), findsOneWidget);
          expect(find.text('Clase de Barro Local'), findsOneWidget);
        } else {
          final action = find.widgetWithText(
            FilledButton,
            'Generar itinerario',
          );
          expect(tester.widget<FilledButton>(action).onPressed, isNull);
          expect(find.text('Vista previa de demostración'), findsNothing);
        }
        await _tap(tester, find.text('Editar preferencias'));
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField).at(0))
              .controller
              ?.text,
          'Salida cultural',
        );
        expect(service.loginCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'alta y generación esperan la lectura persistida a 150% de texto',
    (tester) async {
      final auth = FakeAuthService()..user = testAuthUser;
      final location = FakeDeviceLocationService();
      final inserted = Completer<String>();
      final generating = Completer<void>();
      final generated = UserItinerary.fromJson(
        itineraryFixture(name: 'Viaje de prueba'),
      );
      final planned = UserItinerary.fromJson(
        itineraryFixture(generated: false)..['estado'] = 'planeado',
      );
      var current = planned;
      var inserts = 0;
      var invocations = 0;
      final service = FakeItineraryService()
        ..insertDraft = (_, draft) {
          inserts++;
          expect(draft.name, 'Viaje de prueba');
          expect(draft.destination, 'Comarca Lagunera');
          return inserted.future;
        }
        ..findDraft = (_, _) async {
          return current;
        }
        ..invokeGeneration = (_, _, origin) {
          invocations++;
          expect(origin.radiusKm, 5);
          return generating.future;
        };
      final router = await _mount(
        tester,
        size: const Size(360, 760),
        scale: 1.5,
        auth: auth,
        itineraries: service,
        location: location,
        clock: () => DateTime.utc(2026, 10, 28, 12, 0, 10),
      );
      router.go('/itinerarios/crear');
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Viaje de prueba',
      );
      await _tap(tester, find.text('Cultura'));
      await tester.enterText(find.byType(TextFormField).at(1), '350,50');
      for (final label in ['Inicio', 'Finalización']) {
        await _tap(tester, find.widgetWithText(OutlinedButton, label));
        await _tap(tester, find.text('Aceptar'));
      }
      await _tap(tester, find.text('Revisar preferencias'));
      final action = find.widgetWithText(FilledButton, 'Generar itinerario');
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Guardando las preferencias'), findsOneWidget);
      expect(action, findsNothing);
      expect(inserts, 1);
      inserted.complete(ownItineraryId);
      await tester.pump();
      expect(find.text('Preparando tu próxima aventura'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('¡Tu aventura está lista!'), findsNothing);
      expect(invocations, 1);
      current = generated;
      generating.complete();
      await tester.pumpAndSettle();
      expect(find.text('¡Tu aventura está lista!'), findsOneWidget);
      await _tap(tester, find.text('Ver mi itinerario'));
      final travel = find.text('Mis viajes');
      expect(travel.hitTestable(), findsOneWidget);
      final agenda = find.text('Agenda original');
      await tester.scrollUntilVisible(agenda, 120, scrollable: _down);
      expect(agenda, findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Actividad de prueba'),
        100,
        scrollable: _down,
      );
      expect(find.text('Actividad de prueba'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reabre un borrador desde Mis viajes y un resultado tardío no navega',
    (tester) async {
      final auth = FakeAuthService()..user = testAuthUser;
      final location = FakeDeviceLocationService();
      final request = Completer<void>();
      var current = UserItinerary.fromJson(
        itineraryFixture(generated: false)..['estado'] = 'planeado',
      );
      final service = FakeItineraryService()
        ..fetch = () async {
          return [current];
        }
        ..findDraft = (_, _) async {
          return current;
        }
        ..invokeGeneration = (_, id, _) {
          expect(id, ownItineraryId);
          return request.future;
        };
      final router = await _mount(
        tester,
        auth: auth,
        itineraries: service,
        location: location,
        clock: () => DateTime.utc(2026, 10, 28, 12, 0, 10),
      );
      router.go('/itinerarios');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Abrir borrador'),
        100,
        scrollable: _down,
      );
      await _tap(tester, find.text('Abrir borrador'));
      final generate = find.text('Generar desde este borrador');
      await tester.ensureVisible(generate);
      await tester.tap(generate);
      await tester.pump();
      await tester.pump();
      expect(find.text('Preparando tu próxima aventura'), findsOneWidget);
      router.go('/itinerarios');
      await tester.pumpAndSettle();
      final destination = router.routeInformationProvider.value.uri;
      current = UserItinerary.fromJson(itineraryFixture());
      request.complete();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri, destination);
      expect(find.text('¡Tu aventura está lista!'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  test('el contador usa días civiles, conserva fechas ausentes y rechaza fechas inválidas', () {
    final trip = UserItinerary.fromJson(
      itineraryFixture()
        ..['fecha_inicio'] = '2026-11-27'
        ..['fecha_fin'] = '2026-11-31',
    );
    expect(trip.startDate, DateTime(2026, 11, 27));
    expect(trip.endDate, isNull);
    expect(tripCountdown(trip, DateTime(2026, 11, 24, 23, 59)), 'En 3 días');
    expect(tripCountdown(trip, DateTime(2026, 11, 27, 16)), 'Comienza hoy');
    expect(tripCountdown(trip, DateTime(2026, 11, 28)), isNull);
  });
}
