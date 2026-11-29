---
name: viex-flutter-feature
description: >-
  Guides the design and implementation of features or fixes in VIEX Mobile (Flutter/Dart)
  while preserving academic architecture D-001, session isolation D-012/D-013, VIEX Natural UI,
  and automated test coverage with fakes. Activate when implementing approved changes in Mobile/lib/.
---

# VIEX Flutter Feature — Desarrollo e implementación en `Mobile/`

## Cuándo activar

- Al implementar una funcionalidad nueva aprobada o corregir un defecto en `Mobile/lib/`.
- Al añadir o modificar modelos, servicios, controladores, vistas o rutas en `Mobile/lib/main.dart`.

## Procedimiento especializado

1. **Inspección previa y reutilización:**
   - Leer los archivos afectados y sus suites existentes en `Mobile/test/` antes de editar.
   - Comprobar si ya existe un controlador, servicio, modelo o widget reutilizable en:
     - `Mobile/lib/controllers/` (`AuthController`, `ItineraryController`, `BudgetController`, `CommercialCatalogController`, `MissionController`, `GpsController`, `CouponQrController`)
     - `Mobile/lib/views/widgets/` (`viex_ui.dart`, `natural_ui.dart`, `natural_travel.dart`, `auth_navigation.dart`, `mission_ui.dart`)
     - `Mobile/test/fixtures/`
2. **Planificación antes de cambios sustanciales:** presentar al usuario los archivos a tocar, dependencias de contrato Backend/UI y plan de pruebas antes de realizar ediciones amplias.
3. **Implementación por capas (D-001):**
   - `models/`: tipos inmutables, validación defensiva de JSON/UUID/números finitos y degradación segura ante campos opcionales ausentes.
   - `services/`: interfaces abstractas (`abstract interface class`) con implementación `Unavailable*` o inyectable para pruebas, proyecciones explícitas de columnas, timeouts acotados y excepciones con mensajes locales seguros (sin JWT ni cuerpos HTTP crudos).
   - `controllers/`: `ChangeNotifier` observando `AuthController` (`sessionRevision` / `AuthUser.id`), limpiando estado al cambiar/cerrar sesión (D-012) e invalidando respuestas asíncronas tardías con contador de versión (`_version` / `_requestVersion`).
   - `views/`: `ListenableBuilder`, manejo explícito de estados de carga, error recuperable, vacío y modo invitado/demo; liberar listeners, `Timer`, `TextEditingController` y `RouteObserver` en `dispose()`.
   - `main.dart`: conectar dependencias en `_MyAppState`, disponerlas en `dispose()` y exponer parámetros opcionales inyectables en `buildViexRouter` / `MyApp` para pruebas de flujo.
4. **Pruebas unitarias y de widget:**
   - Reutilizar los fakes/fixtures de `Mobile/test/fixtures/` y cubrir: flujo feliz, errores de red/autorización, respuestas tardías fuera de orden, cambio/cierre de sesión y escalado de texto al 150% cuando haya UI nueva.
5. **Verificación obligatoria antes de entregar:** ejecutar `flutter analyze --no-pub`, `flutter test --no-pub` y `git diff --check`.

## Fuentes relevantes

- `Mobile/lib/main.dart` y `Mobile/pubspec.yaml`
- `Mobile/AGENTS.md` y `docs/development/architecture.md`
- `Mobile/lib/controllers/commercial_catalog_controller.dart` e `itinerary_controller.dart` (patrones de referencia para sesión y concurrencia)
- `Mobile/test/fixtures/`

## Restricciones

- No cambiar la estructura D-001 ni introducir patrones externos (BLoC, Riverpod, Clean Architecture) sin aprobación.
- No agregar dependencias en `Mobile/pubspec.yaml` ni actualizar SDK/Gradle sin justificación y aprobación (D-007, D-010).
- No inventar tablas, columnas, comercios, coordenadas, precios ni respuestas Backend.
- No debilitar pruebas existentes para lograr una suite verde.

## Criterios de aceptación

- Cambios mínimos y acotados al objetivo aprobado.
- `flutter analyze --no-pub` sin incidencias, `flutter test --no-pub` en verde y `git diff --check` limpio.
- Separación explícita entre lo validado con dobles y la validación física/remota pendiente.

## Formato de entrega

Cumplir los entregables de `AGENTS.md`: diagnóstico, cambios realizados, decisiones técnicas, archivos afectados, pruebas ejecutadas, resultados reales, riesgos/limitaciones y validación manual pendiente.
