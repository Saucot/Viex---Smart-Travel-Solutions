import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viex/controllers/auth_controller.dart';
import 'package:viex/controllers/budget_controller.dart';
import 'package:viex/controllers/commercial_catalog_controller.dart';
import 'package:viex/controllers/commercial_experience_controller.dart';
import 'package:viex/controllers/itinerary_controller.dart';
import 'package:viex/main.dart';
import 'package:viex/models/commercial_experience.dart';
import 'package:viex/models/commercial_place.dart';
import 'package:viex/models/user_profile.dart';
import 'package:viex/services/itinerary_service.dart';
import 'package:viex/views/widgets/natural_ui.dart';

import '../fixtures/auth_fixture.dart';
import '../fixtures/commercial_catalog_fixture.dart';
import '../fixtures/commercial_experience_fixture.dart';

CommercialPlace _place(
  int id,
  String name, {
  String? category = 'Cafetería',
  double? latitude = 25.54,
}) => CommercialPlace.fromRows(
  commercialRow(id, name: name, category: category, latitude: latitude),
  [commercialAddress(id)],
)!;

class _ExperienceRig {
  _ExperienceRig({
    required List<CommercialPlace> places,
    List<CommercialExperience> experiences = const [],
    bool authenticated = true,
    this.clock,
  }) : catalogBackend = FakeCommercialCatalog(places),
       experienceBackend = FakeCommercialExperienceService(experiences),
       authBackend = FakeAuthService()
         ..user = authenticated ? testAuthUser : null;

  final DateTime Function()? clock;
  final FakeAuthService authBackend;
  final FakeCommercialCatalog catalogBackend;
  final FakeCommercialExperienceService experienceBackend;

  late final auth = AuthController(authBackend);
  late final catalog = CommercialCatalogController(
    auth,
    catalogBackend,
    clock: clock,
  );
  late final experiences = CommercialExperienceController(
    auth,
    experienceBackend,
    catalog: catalog,
  );
  late final budget = BudgetController();
  late final itineraries = ItineraryController(
    authController: auth,
    budgetController: budget,
    itineraryService: const UnavailableItineraryService(),
  );
  late final router = buildViexRouter(
    authController: auth,
    itineraryController: itineraries,
    budgetController: budget,
    catalog: catalog,
    experiences: experiences,
  );

  Future<void> mount(
    WidgetTester tester,
    String path, {
    bool settle = true,
  }) async {
    addTearDown(() async {
      router.dispose();
      experiences.dispose();
      catalog.dispose();
      itineraries.dispose();
      budget.dispose();
      auth.dispose();
      await authBackend.close();
    });
    await tester.pumpWidget(
      MaterialApp.router(routerConfig: router, theme: naturalTheme()),
    );
    router.go(path);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }
}

Future<void> _scrollAndTap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      220,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await Scrollable.ensureVisible(tester.element(target), alignment: .35);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'CommercialDetailView muestra carga, experiencias gratuitas y MXN, error recuperable, estado vacío y pérdida de elegibilidad',
    (tester) async {
      final cafe = _place(1, 'Café Laguna');
      final freeExp = experienceFixture(
        1,
        comercio: 1,
        title: 'Degustación abierta',
        description: 'Prueba gratuita de café de origen lagunero.',
        cost: 0,
      );
      final paidExp = experienceFixture(
        2,
        comercio: 1,
        title: 'Taller de espresso',
        description: 'Sesión práctica de extracción con barista.',
        cost: 225.5,
      );

      final pendingDetail = Completer<List<CommercialExperience>>();
      final rig = _ExperienceRig(places: [cafe], experiences: [freeExp, paidExp]);
      rig.experienceBackend.handler = (comercioId) {
        if (comercioId == cafe.id) return pendingDetail.future;
        return Future.value([freeExp, paidExp]);
      };

      await rig.mount(tester, '/comercio/${cafe.id}', settle: false);
      await tester.pump();

      // Estado de carga sin mostrar falso vacío.
      expect(find.text('Experiencias'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        find.text('Este establecimiento aún no tiene experiencias publicadas.'),
        findsNothing,
      );

      // Completar consulta con experiencia gratuita y de pago en MXN.
      rig.experienceBackend.handler = null;
      pendingDetail.complete([freeExp, paidExp]);
      await tester.pumpAndSettle();

      expect(find.text('Degustación abierta'), findsOneWidget);
      expect(
        find.text('Prueba gratuita de café de origen lagunero.'),
        findsOneWidget,
      );
      expect(find.text('Costo estimado: Gratuito'), findsOneWidget);

      expect(find.text('Taller de espresso'), findsOneWidget);
      expect(
        find.text('Sesión práctica de extracción con barista.'),
        findsOneWidget,
      );
      expect(find.text('Costo estimado: \$225.50 MXN'), findsOneWidget);

      // Error recuperable con botón Reintentar.
      rig.experienceBackend.handler = (_) async =>
          throw StateError('falla de red simulada');
      await rig.experiences.loadForPlace(cafe.id, force: true);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No se pudo conectar para consultar las experiencias'),
        findsOneWidget,
      );
      expect(find.text('Reintentar'), findsOneWidget);

      // Reintentar con lista vacía muestra estado vacío explícito.
      rig.experienceBackend.handler = null;
      rig.experienceBackend.experiences = const [];
      await _scrollAndTap(tester, find.text('Reintentar'));
      expect(
        find.text('Este establecimiento aún no tiene experiencias publicadas.'),
        findsOneWidget,
      );

      // Al perder elegibilidad el comercio, desaparece toda la ficha y sus experiencias.
      rig.experienceBackend.experiences = [freeExp];
      await rig.experiences.loadForPlace(cafe.id, force: true);
      await tester.pumpAndSettle();
      expect(find.text('Degustación abierta'), findsOneWidget);

      rig.catalogBackend.places = const [];
      await rig.catalog.revalidate(force: true);
      await tester.pumpAndSettle();
      expect(find.text('Café Laguna'), findsNothing);
      expect(find.text('Degustación abierta'), findsNothing);
      expect(
        find.text('El establecimiento no está disponible en esta sesión.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Explorar asocia experiencias con su comercio, navega a la ficha, filtra, maneja estados y respeta pérdida de elegibilidad y sesión',
    (tester) async {
      final cafe = _place(1, 'Café Centro', category: 'Cafetería');
      final museo = _place(2, 'Museo del Desierto', category: 'Museo');
      final expCafe = experienceFixture(
        1,
        comercio: 1,
        title: 'Cata de tostado',
        description: 'Aromas y métodos artesanales.',
        cost: 0,
      );
      final expMuseo = experienceFixture(
        2,
        comercio: 2,
        title: 'Recorrido nocturno',
        description: 'Visita guiada por salas históricas.',
        cost: 180,
      );
      final expOrphan = experienceFixture(
        3,
        comercio: 99,
        title: 'Experiencia sin comercio elegible',
        description: 'No debe mostrarse si el comercio no está en el catálogo.',
        cost: 90,
      );

      final rig = _ExperienceRig(
        places: [cafe, museo],
        experiences: [expCafe, expMuseo, expOrphan],
      );
      await rig.mount(tester, '/explorar');

      await tester.scrollUntilVisible(
        find.text('Recorrido nocturno'),
        220,
        scrollable: find.byType(Scrollable).first,
      );

      // Asociación comercial visible y exclusión de experiencia huérfana.
      expect(find.text('Experiencias'), findsOneWidget);
      expect(find.text('2 experiencias'), findsOneWidget);
      expect(find.text('Cata de tostado'), findsOneWidget);
      expect(find.text('Café Centro · Cafetería'), findsOneWidget);
      expect(find.text('Costo estimado: Gratuito'), findsOneWidget);
      expect(find.text('Recorrido nocturno'), findsOneWidget);
      expect(find.text('Museo del Desierto · Museo'), findsOneWidget);
      expect(find.text('Costo estimado: \$180.00 MXN'), findsOneWidget);
      expect(find.text('Experiencia sin comercio elegible'), findsNothing);
      expect(find.text('Catálogo de demostración'), findsNothing);

      // Tocar una experiencia en Explorar abre la ficha de su establecimiento asociado.
      await _scrollAndTap(tester, find.text('Recorrido nocturno'));
      expect(find.text('Establecimiento'), findsOneWidget);
      expect(find.text('Museo del Desierto'), findsOneWidget);
      expect(find.text('Recorrido nocturno'), findsOneWidget);
      expect(find.text('Costo estimado: \$180.00 MXN'), findsOneWidget);

      // Volver a Explorar y filtrar por texto de experiencia.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      tester
          .state<ScrollableState>(
            find
                .byWidgetPredicate(
                  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .first,
          )
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'tostado');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Cata de tostado'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1 de 2 experiencias'), findsOneWidget);
      expect(find.text('Cata de tostado'), findsOneWidget);
      expect(find.text('Recorrido nocturno'), findsNothing);

      tester
          .state<ScrollableState>(
            find
                .byWidgetPredicate(
                  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .first,
          )
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      // Pérdida de elegibilidad de Museo retira inmediatamente su experiencia de Explorar.
      rig.catalogBackend.places = [cafe];
      rig.experienceBackend.experiences = [expCafe, expMuseo];
      await rig.catalog.revalidate(force: true);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Cata de tostado'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1 experiencia'), findsOneWidget);
      expect(find.text('Cata de tostado'), findsOneWidget);
      expect(find.text('Recorrido nocturno'), findsNothing);

      // Sin experiencias publicadas muestra mensaje vacío explícito (nunca demo).
      rig.experienceBackend.experiences = const [];
      await rig.experiences.refresh(force: true);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Todavía no hay experiencias comerciales publicadas.'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Todavía no hay experiencias comerciales publicadas.'),
        findsOneWidget,
      );
      expect(find.text('Catálogo de demostración'), findsNothing);

      // Error en consulta de experiencias y recuperación con Reintentar.
      rig.experienceBackend.handler = (_) async =>
          throw StateError('falla simulada');
      await rig.experiences.refresh(force: true);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No se pudo conectar con el catálogo de experiencias'),
        findsOneWidget,
      );
      rig.experienceBackend.handler = null;
      rig.experienceBackend.experiences = [expCafe];
      await _scrollAndTap(tester, find.text('Reintentar'));
      expect(find.text('Cata de tostado'), findsOneWidget);

      // Cerrar sesión limpia experiencias autenticadas y regresa al catálogo de demostración.
      await rig.auth.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Cata de tostado'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Catálogo de demostración'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Catálogo de demostración'), findsOneWidget);
    },
  );

  testWidgets(
    'cambio rápido de establecimiento y cambio de cuenta descartan resultados tardíos en CommercialDetailView',
    (tester) async {
      final placeA = _place(1, 'Establecimiento A');
      final placeB = _place(2, 'Establecimiento B');
      final expA = experienceFixture(1, comercio: 1, title: 'Experiencia A');
      final expB = experienceFixture(2, comercio: 2, title: 'Experiencia B');
      final slowA = Completer<List<CommercialExperience>>();

      final rig = _ExperienceRig(places: [placeA, placeB], experiences: [expB]);
      rig.experienceBackend.handler = (comercioId) {
        if (comercioId == placeA.id) return slowA.future;
        return Future.value([expB]);
      };

      await rig.mount(tester, '/comercio/${placeA.id}', settle: false);
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Navegar a establecimiento B antes de que responda A.
      rig.router.go('/comercio/${placeB.id}');
      await tester.pumpAndSettle();
      expect(find.text('Experiencia B'), findsOneWidget);

      slowA.complete([expA]);
      await tester.pumpAndSettle();
      expect(find.text('Experiencia A'), findsNothing);
      expect(find.text('Experiencia B'), findsOneWidget);

      // Cambio de cuenta con respuesta pendiente de cuenta anterior.
      final slowOldAccount = Completer<List<CommercialExperience>>();
      rig.experienceBackend.handler = (_) => slowOldAccount.future;
      unawaited(rig.experiences.loadForPlace(placeB.id, force: true));
      await tester.pump();

      final expOtherAccount = experienceFixture(
        3,
        comercio: 2,
        title: 'Experiencia Nueva Cuenta',
        cost: 0,
      );
      rig.experienceBackend.handler = (_) async => [expOtherAccount];
      rig.authBackend.emit(
        const AuthUser(id: otherAuthId, email: 'other@example.invalid'),
      );
      await tester.pumpAndSettle();
      slowOldAccount.complete([expB]);
      await tester.pumpAndSettle();

      expect(find.text('Experiencia B'), findsNothing);
      expect(find.text('Experiencia Nueva Cuenta'), findsOneWidget);
    },
  );

  testWidgets(
    'accesibilidad a 150% en pantalla compacta 320x640 sin desbordamientos en Explorar y ficha',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final place = _place(
        1,
        'Establecimiento Cultural y Gastronómico de la Comarca Lagunera',
        category: 'Gastronomía regional',
      );
      final rig = _ExperienceRig(
        places: [place],
        experiences: [
          experienceFixture(
            1,
            comercio: 1,
            title: 'Recorrido gastronómico y cultural de temporada en Torreón',
            description:
                'Experiencia guiada con explicación histórica y degustación local.',
            cost: 1250.5,
          ),
          experienceFixture(
            2,
            comercio: 1,
            title: 'Charla abierta de arquitectura lagunera',
            description: 'Actividad gratuita de entrada libre para visitantes.',
            cost: 0,
          ),
        ],
      );

      await rig.mount(tester, '/explorar');
      await tester.scrollUntilVisible(
        find.text('Costo estimado: \$1250.50 MXN'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);

      await _scrollAndTap(
        tester,
        find.text('Recorrido gastronómico y cultural de temporada en Torreón'),
      );
      await tester.scrollUntilVisible(
        find.text('Costo estimado: \$1250.50 MXN'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Costo estimado: \$1250.50 MXN'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Costo estimado: Gratuito'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Costo estimado: Gratuito'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'H-02 y H-04: volver a CommercialDetailView recarga precio/título sin cambiar activeComercioId y Explorar incorpora comercio nuevo',
    (tester) async {
      var now = DateTime.utc(2026, 12, 1, 12);
      final place1 = _place(1, 'Café Laguna');
      final place2New = _place(2, 'Galería Lagunera', category: 'Museo');
      final expInitial = experienceFixture(
        1,
        comercio: 1,
        title: 'Cata clásica',
        cost: 150,
      );
      final expUpdated = experienceFixture(
        1,
        comercio: 1,
        title: 'Cata reserva especial',
        cost: 290,
      );
      final expPlace2 = experienceFixture(
        2,
        comercio: 2,
        title: 'Noche de museo nuevo',
        cost: 120,
      );

      final rig = _ExperienceRig(
        places: [place1],
        experiences: [expInitial],
        clock: () => now,
      );

      await rig.mount(tester, '/explorar');
      await tester.scrollUntilVisible(
        find.text('Cata clásica'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Cata clásica'), findsOneWidget);
      expect(find.text('Costo estimado: \$150.00 MXN'), findsOneWidget);

      await _scrollAndTap(tester, find.text('Cata clásica'));
      expect(rig.experiences.activeComercioId, place1.id);
      expect(find.text('Costo estimado: \$150.00 MXN'), findsOneWidget);

      // Push a una pantalla secundaria y regreso (didPopNext) con el mismo activeComercioId:
      // B2B actualizó título y costo estimado.
      rig.experienceBackend.experiences = [expUpdated];
      rig.router.push('/perfil');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(rig.experiences.activeComercioId, place1.id);
      await tester.scrollUntilVisible(
        find.text('Cata reserva especial'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Cata reserva especial'), findsOneWidget);
      expect(find.text('Costo estimado: \$290.00 MXN'), findsOneWidget);

      // Al volver a Explorar también se refleja el precio actualizado en la lista global.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Cata reserva especial'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Cata reserva especial'), findsOneWidget);
      expect(find.text('Costo estimado: \$290.00 MXN'), findsOneWidget);

      // B2B incorpora comercio 2 con experiencia nueva; Actualizar experiencias refresca catálogo antes de filtrar.
      rig.catalogBackend.places = [place1, place2New];
      rig.experienceBackend.experiences = [expUpdated, expPlace2];
      await _scrollAndTap(tester, find.byTooltip('Actualizar experiencias'));
      await tester.scrollUntilVisible(
        find.text('Noche de museo nuevo'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Noche de museo nuevo'), findsOneWidget);

      // Tras >= 30s, volver a Explorar desde otra pantalla revalida catálogo automáticamente.
      final place3New = _place(3, 'Bazar Regional', category: 'Artesanías');
      final expPlace3 = experienceFixture(
        3,
        comercio: 3,
        title: 'Recorrido artesanal nuevo',
        cost: 0,
      );
      rig.catalogBackend.places = [place1, place2New, place3New];
      rig.experienceBackend.experiences = [expUpdated, expPlace2, expPlace3];
      rig.router.push('/comercio/${place1.id}');
      await tester.pumpAndSettle();
      now = now.add(const Duration(seconds: 35));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Recorrido artesanal nuevo'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Recorrido artesanal nuevo'), findsOneWidget);
    },
  );
}
