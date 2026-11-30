import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:viex/main.dart';
import 'package:viex/models/device_location.dart';
import 'package:viex/models/itinerary_draft.dart';
import 'package:viex/models/user_itinerary.dart';
import 'package:viex/services/device_location_service.dart';
import 'package:viex/services/itinerary_service.dart';
import 'package:viex/views/welcome_view.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/device_location_fixture.dart';
import '../fixtures/itinerary_fixture.dart';

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<GoRouter> _mount(
  WidgetTester tester, {
  required FakeAuthService auth,
  required FakeItineraryService itineraries,
  required FakeDeviceLocationService location,
  required DateTime now,
  Size size = const Size(360, 760),
  double scale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(auth.close);
  await tester.pumpWidget(
    MyApp(
      authService: auth,
      itineraryService: itineraries,
      itineraryLocationService: location,
      clock: () => now,
    ),
  );
  return GoRouter.of(tester.element(find.byType(WelcomeView)));
}

Future<void> _fillAndReviewForm(
  WidgetTester tester, {
  String name = 'Recorrido lagunero',
  String budget = '600',
  int? selectRadiusKm,
}) async {
  await tester.enterText(find.byType(TextFormField).at(0), name);
  if (selectRadiusKm != null) {
    await _tap(tester, find.byKey(ValueKey('radius-option-$selectRadiusKm')));
  }
  for (final label in ['Inicio', 'Finalización']) {
    await _tap(tester, find.widgetWithText(OutlinedButton, label));
    await _tap(tester, find.text('Aceptar'));
  }
  await _tap(tester, find.text('Cultura'));
  await tester.enterText(find.byType(TextFormField).at(1), budget);
  await _tap(tester, find.text('Revisar preferencias'));
}

void main() {
  final now = DateTime.utc(2026, 11, 30, 12, 0, 20);

  DeviceLocation freshLocation({
    double lat = 25.55,
    double lng = -103.44,
    double? accuracy = 25,
    Duration age = const Duration(seconds: 5),
  }) => DeviceLocation(
    latitude: lat,
    longitude: lng,
    horizontalAccuracy: accuracy,
    timestamp: now.subtract(age),
    accuracyStatus: DeviceLocationAccuracy.precise,
  );

  UserItinerary tripRow(String state, {String id = ownItineraryId}) =>
      UserItinerary.fromJson(
        itineraryFixture(
            id: id,
            name: 'Recorrido lagunero',
            generated: state == 'generado',
          )
          ..['estado'] = state
          ..['destino'] = ItineraryDraft.fixedDestination,
      );

  testWidgets(
    'fija Comarca Lagunera, selecciona radio 10 km y genera a 150% de escala sin desbordes',
    (tester) async {
      final auth = FakeAuthService()..user = testAuthUser;
      final location = FakeDeviceLocationService()..result = freshLocation();
      var current = tripRow('planeado');
      ItineraryDraft? savedDraft;
      final service = FakeItineraryService()
        ..insertDraft = (_, draft) async {
          savedDraft = draft;
          return ownItineraryId;
        }
        ..findDraft = (_, _) async {
          return current;
        }
        ..invokeGeneration = (_, _, _) async {
          current = tripRow('generado');
        };

      final router = await _mount(
        tester,
        auth: auth,
        itineraries: service,
        location: location,
        now: now,
        scale: 1.5,
      );
      router.go('/itinerarios/crear');
      await tester.pumpAndSettle();

      // Solo 2 campos de texto libres (Nombre y Presupuesto); Destino es fijo.
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.byKey(const Key('fixed-destination')), findsOneWidget);
      expect(find.text('Comarca Lagunera'), findsOneWidget);
      expect(
        find.textContaining('No representa distancia por carretera'),
        findsOneWidget,
      );

      // Radio predeterminado es 5 km; existen 2, 5, 10 y 20 km.
      for (final radius in [2, 5, 10, 20]) {
        final chip = tester.widget<ChoiceChip>(
          find.byKey(ValueKey('radius-option-$radius')),
        );
        expect(chip.selected, radius == 5);
      }

      await _fillAndReviewForm(tester, selectRadiusKm: 10);
      expect(find.text('Comarca Lagunera'), findsOneWidget);
      expect(find.textContaining('10 km'), findsOneWidget);

      await _tap(tester, find.widgetWithText(FilledButton, 'Generar itinerario'));
      expect(savedDraft?.destination, 'Comarca Lagunera');
      expect(savedDraft?.radiusKm, 10);
      expect(service.origins.single.radiusKm, 10);
      expect(service.origins.single.latitude, 25.55);
      expect(service.origins.single.longitude, -103.44);
      expect(find.text('¡Tu aventura está lista!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'gestiona permiso bloqueado, GPS desactivado, ubicación obsoleta y precisión insuficiente y permite reintentar',
    (tester) async {
      final auth = FakeAuthService()..user = testAuthUser;
      final location = FakeDeviceLocationService()
        ..error = const DeviceLocationException(
          DeviceLocationFailure.deniedForever,
        );
      var inserts = 0;
      var current = tripRow('planeado');
      final service = FakeItineraryService()
        ..insertDraft = (_, _) async {
          inserts++;
          return ownItineraryId;
        }
        ..findDraft = (_, _) async {
          return current;
        }
        ..invokeGeneration = (_, _, _) async {
          current = tripRow('generado');
        };

      final router = await _mount(
        tester,
        auth: auth,
        itineraries: service,
        location: location,
        now: now,
      );
      router.go('/itinerarios/crear');
      await tester.pumpAndSettle();
      await _fillAndReviewForm(tester);

      // 1) Permiso bloqueado permanentemente -> botón ajustes de la app.
      await _tap(tester, find.widgetWithText(FilledButton, 'Generar itinerario'));
      expect(find.text('Ubicación requerida'), findsOneWidget);
      expect(find.text('Abrir ajustes de la app'), findsOneWidget);
      expect(inserts, 0);
      await _tap(tester, find.text('Abrir ajustes de la app'));
      expect(location.appSettings, 1);

      // 2) GPS desactivado -> botón ajustes de ubicación.
      location.error = const DeviceLocationException(
        DeviceLocationFailure.serviceDisabled,
      );
      await _tap(tester, find.text('Reintentar ubicación y generar'));
      expect(find.text('Abrir ajustes de ubicación'), findsOneWidget);
      expect(inserts, 0);
      await _tap(tester, find.text('Abrir ajustes de ubicación'));
      expect(location.locationSettings, 1);

      // 3) Ubicación obsoleta.
      location
        ..error = null
        ..result = freshLocation(age: itineraryOriginMaxAge);
      await _tap(tester, find.text('Reintentar ubicación y generar'));
      expect(find.textContaining('obsoleta'), findsOneWidget);
      expect(inserts, 0);

      // 4) Precisión insuficiente.
      location.result = freshLocation(accuracy: 1500);
      await _tap(tester, find.text('Reintentar ubicación y generar'));
      expect(find.textContaining('precisión'), findsOneWidget);
      expect(inserts, 0);

      // 5) Lectura válida -> crea borrador una sola vez y genera.
      location.result = freshLocation(accuracy: 20);
      await _tap(tester, find.text('Reintentar ubicación y generar'));
      expect(inserts, 1);
      expect(find.text('¡Tu aventura está lista!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'catálogo vacío ofrece ampliar el radio explícitamente y reutiliza el borrador guardado',
    (tester) async {
      final auth = FakeAuthService()..user = testAuthUser;
      final location = FakeDeviceLocationService()..result = freshLocation();
      var inserts = 0;
      var current = tripRow('planeado');
      final service = FakeItineraryService()
        ..insertDraft = (_, _) async {
          inserts++;
          return ownItineraryId;
        }
        ..findDraft = (_, _) async {
          return current;
        }
        ..invokeGeneration = (_, _, origin) async {
          if (origin.radiusKm == 5) {
            throw const ItineraryServiceException(
              ItineraryFailure.emptyCatalog,
            );
          }
          current = tripRow('generado');
        };

      final router = await _mount(
        tester,
        auth: auth,
        itineraries: service,
        location: location,
        now: now,
      );
      router.go('/itinerarios/crear');
      await tester.pumpAndSettle();
      await _fillAndReviewForm(tester);
      await _tap(tester, find.widgetWithText(FilledButton, 'Generar itinerario'));

      expect(find.text('Sin experiencias cercanas'), findsOneWidget);
      expect(find.byKey(const ValueKey('expand-radius-10')), findsOneWidget);
      expect(find.byKey(const ValueKey('expand-radius-20')), findsOneWidget);
      expect(inserts, 1);
      expect(service.origins.map((o) => o.radiusKm), [5]);

      // El turista amplía explícitamente a 10 km sin duplicar el borrador.
      await _tap(tester, find.byKey(const ValueKey('expand-radius-10')));
      expect(inserts, 1);
      expect(service.origins.map((o) => o.radiusKm), [5, 10]);
      expect(location.reads, 2);
      expect(find.text('¡Tu aventura está lista!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'presupuesto insuficiente permite ajustar el presupuesto en un nuevo viaje conservando preferencias',
    (tester) async {
      final auth = FakeAuthService()..user = testAuthUser;
      final location = FakeDeviceLocationService()..result = freshLocation();
      final current = tripRow('planeado');
      final service = FakeItineraryService()
        ..insertDraft = (_, _) async {
          return ownItineraryId;
        }
        ..findDraft = (_, _) async {
          return current;
        }
        ..invokeGeneration = (_, _, _) async {
          throw const ItineraryServiceException(
            ItineraryFailure.insufficientBudget,
          );
        };

      final router = await _mount(
        tester,
        auth: auth,
        itineraries: service,
        location: location,
        now: now,
      );
      router.go('/itinerarios/crear');
      await tester.pumpAndSettle();
      await _fillAndReviewForm(tester, name: 'Plan económico', budget: '50');
      await _tap(tester, find.widgetWithText(FilledButton, 'Generar itinerario'));

      expect(find.text('Presupuesto insuficiente'), findsOneWidget);
      await _tap(tester, find.text('Ajustar presupuesto en un nuevo viaje'));
      await _tap(tester, find.text('Abrir formulario'));
      expect(find.text('Planifica tu viaje'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(0))
            .controller
            ?.text,
        'Plan económico',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'itinerarios históricos sin experiencia_id/comercio_id conviven con itinerarios comerciales nuevos',
    (tester) async {
      const experienceId = '11111111-1111-4111-8111-111111111111';
      const commerceId = '22222222-2222-4222-8222-222222222222';
      final historical = UserItinerary.fromJson(
        itineraryFixture(id: ownItineraryId, name: 'Viaje histórico')
          ..['destino'] = 'Torreón, Coahuila',
      );
      final commercial = UserItinerary.fromJson(
        itineraryFixture(id: secondItineraryId, name: 'Viaje comercial')
          ..['destino'] = ItineraryDraft.fixedDestination
          ..['itinerario_generado'] = {
            'dias': [
              {
                'dia': 1,
                'actividades': [
                  {
                    'nombre': 'Cata artesanal',
                    'costo_estimado': 180,
                    'protegida': false,
                    'experiencia_id': experienceId,
                    'comercio_id': commerceId,
                    'ubicacion': {
                      'nombre_lugar': 'Café Laguna',
                      'direccion': 'Av. Morelos 100',
                      'latitud': 25.54,
                      'longitud': -103.41,
                    },
                  },
                ],
              },
            ],
          },
      );
      expect(historical.canRequestSimulation, isTrue);
      expect(historical.originalActivities.single.experienceId, isNull);
      expect(commercial.canRequestSimulation, isTrue);
      expect(commercial.originalActivities.single.experienceId, experienceId);
      expect(commercial.originalActivities.single.commerceId, commerceId);

      final auth = FakeAuthService()..user = testAuthUser;
      final location = FakeDeviceLocationService()..result = freshLocation();
      final service = FakeItineraryService()
        ..fetch = () async => [commercial, historical];

      final router = await _mount(
        tester,
        auth: auth,
        itineraries: service,
        location: location,
        now: now,
      );
      router.go('/itinerarios');
      await tester.pumpAndSettle();

      final down = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      );
      expect(find.text('Viaje comercial'), findsOneWidget);
      expect(find.text('Viaje histórico'), findsOneWidget);
      await _tap(tester, find.text('Viaje comercial'));
      await tester.scrollUntilVisible(
        find.text('Cata artesanal'),
        120,
        scrollable: down,
      );
      expect(find.text('Cata artesanal'), findsOneWidget);
      await tester.drag(down, const Offset(0, 500));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('select-itinerary-$ownItineraryId')));
      await tester.scrollUntilVisible(
        find.text('Actividad de prueba'),
        120,
        scrollable: down,
      );
      expect(find.text('Actividad de prueba'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
