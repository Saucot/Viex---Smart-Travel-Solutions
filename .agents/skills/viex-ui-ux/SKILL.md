---
name: viex-ui-ux
description: >-
  Applies and reviews the VIEX Natural visual system, tourist-first UX, accessibility
  (Semantics, 150% text scaling, touch targets), and explicit UI state handling across
  Mobile/lib/views/. Activate when building, refining, or auditing Flutter screens and widgets.
---

# VIEX UI/UX — Identidad visual VIEX Natural y experiencia turística

## Cuándo activar

- Al diseñar, construir, ajustar o revisar pantallas y widgets dentro de `Mobile/lib/views/`.
- Al validar coherencia con la identidad visual VIEX Natural, accesibilidad en Android o claridad entre datos reales y datos de demostración.

## Procedimiento especializado

1. **Reutilizar el sistema de diseño existente antes de crear estilos nuevos:**
   - Paleta institucional: `ViexPalette` en `Mobile/lib/views/widgets/viex_ui.dart` (`blue`, `blueDeep`, `cyan`, `sky`, `sand`, `ivory`, `ink`, `muted`, `success`, `error`, `warning`).
   - Tema y contenedores: `naturalTheme()`, `NaturalScaffold`, `NaturalSection`, `NaturalCard`, `NaturalMapCard`, `AccountAvatar` en `Mobile/lib/views/widgets/natural_ui.dart`.
   - Navegación base: `ViexBottomNav` (`/inicio`, `/explorar`, `/itinerarios`, `/misiones`) y navegación post-auth en `auth_navigation.dart`.
   - Patrones de dominio: `natural_travel.dart` (agenda/viajes), `commercial_catalog_view.dart` (`CommercialRow`, `CommercialCatalogFeedback`, `CommercialDetailView`), `mission_ui.dart`.
2. **Garantizar todos los estados de interfaz requeridos:**
   - **Carga:** indicadores claros con `semanticsLabel` cuando aplique, evitando botones duplicables mientras una operación está en curso.
   - **Error recuperable:** mensaje comprensible en español sin jerga de SDK, conservando datos previos válidos cuando corresponda y ofreciendo acción de reintento.
   - **Ausencia de datos / sin resultados:** estado vacío explícito y orientador para el turista (distinguiendo catálogo vacío de filtro sin coincidencias).
   - **Modo invitado / demostración:** etiquetar explícitamente los datos ficticios ("Demostración", "Catálogo de demostración") y nunca mezclarlos como si fueran comercios o itinerarios reales.
3. **Verificar accesibilidad y ergonomía móvil Android:**
   - Objetivos táctiles mínimos >= 48 dp (o 44–48 dp en controles secundarios ya estandarizados), evitando `RenderFlex` overflows en pantallas estrechas y con `TextScaler.linear(1.5)`.
   - `Semantics` en progreso circular, estados dinámicos (`liveRegion: true` en resultados/carga como en `CouponQrView`), y `ExcludeSemantics` en iconos puramente decorativos.
   - Copy turístico claro, en español, veraz respecto a lo que la app realmente hace (p. ej. "distancia aproximada en línea recta", "simulación no guardada", "ubicación no disponible").
4. **Verificar pruebas de UI:** revisar o añadir pruebas de widget en `Mobile/test/views/` cubriendo escalado al 150%, navegación de retorno y visibilidad de estados clave.

## Fuentes relevantes

- `Mobile/lib/views/widgets/viex_ui.dart`
- `Mobile/lib/views/widgets/natural_ui.dart`
- `Mobile/lib/views/widgets/natural_travel.dart`
- `Mobile/test/views/viex_natural_test.dart` y `Mobile/test/views/commercial_catalog_flow_test.dart`

## Restricciones

- No rediseñar la identidad visual existente ni introducir librerías de UI de terceros sin aprobación.
- No inventar fotografías, precios, calificaciones, horarios ni descripciones de comercios reales de la Comarca Lagunera.
- No usar texto engañoso que haga creer al turista que una simulación fue guardada o que una distancia aproximada verifica llegada a un POI.

## Criterios de aceptación

- Uso consistente de `ViexPalette` y componentes de `views/widgets/`.
- Cero desbordamientos reportados a texto 150% y estados de carga/error/vacío/demo cubiertos.
- En modo revisión (solo lectura), las propuestas citan archivo y línea concretos sin editar archivos.
