# Estado actual de VIEX

## Propósito

Este documento resume el estado técnico verificable del repositorio VIEX. Su función es distinguir con claridad lo que existe, lo que está preparado para uso futuro, lo que forma parte del alcance planificado y lo que todavía requiere una decisión.

Es una referencia técnica viva, no un roadmap, backlog, cronograma, manual de instalación ni historial de cambios. El estado de implementación se basa principalmente en los archivos actuales del repositorio y en consultas reproducibles.

Corte documental vigente del **2026-11-29** sobre el árbol de trabajo local de `feat/mobile-itinerary-geocoding` (`HEAD 8119974`, más cambios locales pendientes de consolidación de Fases 04, 04.1 y 04.2 en `Mobile/`) y referencias remotas inspeccionadas en solo lectura (`origin/main` en `c41300e` del `2026-11-26` y ramas de `supabase/`). Las secciones históricas del corte del **2026-11-09** (`main` en `06e245a`) se conservan debajo debidamente fechadas para trazabilidad; ante cualquier divergencia prevalecen el código actual y la actualización vigente del 2026-11-29.

## Consolidación técnica y de producto del 2026-11-29

### Estado real de Flutter (`Mobile/` en `feat/mobile-itinerary-geocoding`)

- **Base integrada en `HEAD 8119974` (rama `feat/mobile-itinerary-geocoding` / `origin/integration/mobile-ux`):**
  - Autenticación Supabase Auth con registro real de turistas (`SignUpView` + trigger de perfil) y restauración local de sesión bajo [D-013](decisions.md#d-013--restauración-local-de-la-sesión-auth).
  - Creación de borradores de itinerarios (INSERT de 7 columnas P03), invocación autenticada de `generar-itinerarios`, recuperación de borradores pendientes, consulta de agenda por día, mapa original y simulación de presupuesto sin modificar el viaje persistido (sin transporte, conforme a [D-017](decisions.md#d-017--generación-de-itinerarios-con-gemini-y-alcance-del-presupuesto)).
  - Interfaz de consulta de cupones (`/cupones/consultar`, con cámara `mobile_scanner` y entrada manual) conectada únicamente a `validar-cupon-qr` como consulta informativa (sin asignación ni canje).
- **Cambios locales pendientes de consolidación Git (Fases 04, 04.1 y 04.2 en `Mobile/`):**
  - **Implementado en código:** catálogo comercial conectado a `public.comercios` (`activo = true`, proyección pública sin columnas financieras) y `public.domicilios` (`ubicacion_confirmada = true`, priorizando domicilios confirmados no ambiguos), con `CommercialCatalogService`, `CommercialCatalogController`, `CommercialPlace`, ficha `/comercio/:id` y mapa comercial Mapbox (`/mapa?vista=general`). En Fase 04.2 se incorporaron la jerarquía accionable de `Inicio` (planificación inteligente, precarga controlada de viajes, selección determinista de 3 comercios y misiones compactas sin contar demo como progreso real), el catálogo único en `Explorar` (chips de categoría, búsqueda en descripción sin acentos, orden alfabético y por distancia bajo demanda con ampliación progresiva y comercios sin ubicación al final, desambiguación de homónimos, ocultamiento de `Experiencias` vacías en sesiones autenticadas y reubicación de `Consultar cupón` como herramienta secundaria), iconografía ampliada por categoría, escala métrica (`m`/`km`) en `CommercialMapView` y `MapView`, pines tipo gota con estado seleccionado, botón flotante `Mi ubicación` bajo demanda (primer plano, caducidad de 2 min) y panel inferior adaptativo.
  - **Funcionalidades demostrativas (claramente etiquetadas):** experiencias estáticas Figma (`demoExperiences`) visibles únicamente en modo invitado sin autenticación; misiones y acertijos locales en memoria (`MissionController`, con aislamiento [D-012](decisions.md#d-012--aislamiento-local-del-progreso-entre-sesiones)) que ya no se contabilizan como progreso real en cuentas autenticadas.
  - **Pendiente de integración Backend/B2B:** visibilidad comercial condicionada a afiliación mensual vigente en servidor (hoy `Mobile/` solo filtra `activo = true`), catálogo real de experiencias comerciales, flujo completo de recompensas con proximidad GPS remota + acertijo opcional + emisión y presentación de `token_canje` individual ([D-016](decisions.md#d-016--cupones-opcionales-acertijos-comerciales-proximidad-gps-y-canje-por-token-individual)), y contextualización de Gemini con comercios afiliados y experiencias publicadas ([D-017](decisions.md#d-017--generación-de-itinerarios-con-gemini-y-alcance-del-presupuesto)).
  - **Validación automatizada previa reportada (no reejecutada en esta edición documental):** la última ejecución reportada sobre Fase 04.2 obtuvo `flutter analyze --no-pub` sin incidencias, `git diff --check` limpio y **1008 pruebas aprobadas** con `flutter test --no-pub` utilizando dobles/mocks de Auth, HTTP/PostgREST, GPS y SDK de Mapbox. Esta cifra corresponde a esa ejecución previa y no representa una corrida nueva durante esta actualización documental ni sustituye validación física ni remota.
  - **Validación física y estado de aceptación:** tras Fase 04.1 se reportaron pruebas físicas en Android observando comercios reales en Inicio y Explorar, marcadores por categoría en Mapbox y ordenamiento GPS con precisión informada de 32 m. **La Fase 04.2 permanece pendiente de aceptación física en Android** (escala métrica en dispositivo, interacción entre controles flotantes y compás nativo de Mapbox, pines PNG y `Mi ubicación` en calle real, precarga de itinerarios contra Supabase y revisión TalkBack / texto 150 % en pantalla compacta).

### Evidencia remota de Supabase proporcionada por el responsable (Auditoría SQL C43–C49)

> **Distinción de fuente:** Los resultados siguientes fueron **proporcionados directamente por el responsable de Flutter** a partir de su auditoría SQL remota (`C43–C49`) sobre el entorno de Supabase. **No corresponden a consultas ejecutadas directamente sobre los archivos del repositorio** (donde dichas tablas y RPC aún no están versionadas en `main`).

- Se observaron **23 comercios activos**: **4** con estado `Pagado` y **19** con estado `Pendiente`.
- El estado `Pagado` **no acredita por sí mismo** una afiliación mensual vigente.
- No se identificó un campo explícito de expiración de afiliación en las tablas inspeccionadas.
- Existen en el entorno remoto las tablas `comercios`, `domicilios`, `historial_pagos`, `acertijos`, `cupones`, `usuarios_cupones` y `canjes_cupones`.
- **No se identificó una tabla de experiencias** en la auditoría.
- Existen en el entorno remoto las RPC `consultar_acertijo`, `obtener_cupon`, `mis_cupones`, `canjear_cupon`, `estadisticas_cupones_comercio` y `puede_gestionar_cupones`.
- `usuarios_cupones` contiene `token_canje` individual.
- Existen restricciones de unicidad para adquisiciones, tokens y canjes.
- `obtener_cupon` permite acertijos opcionales, lo cual coincide con las reglas de negocio vigentes ([D-016](decisions.md#d-016--cupones-opcionales-acertijos-comerciales-proximidad-gps-y-canje-por-token-individual)).
- Las RPC inspeccionadas **no acreditan la proximidad GPS**.
- Los permisos sobre campos financieros y las políticas de `domicilios` requieren revisión.
- El catálogo móvil actual utiliza `comercios.activo` como filtro, sin acreditar vigencia mensual.

### Contrastación directa sobre el repositorio (solo lectura)

- **`origin/main` (`c41300e`, 2026-11-26):** contiene el portal B2B `Web/` con `Resumen`, `Perfil del negocio` (`comercios` + `POST /api/domicilios`), `Pagos (prueba)` (pagos únicos en Stripe Test Mode vía `/api/create-payment-intent`, `/api/checkout` y webhook `/api/stripe/webhook` que actualiza `estado_pago`, `monto_adeudo` y `ultimo_pago` sin modificar `activo`) y `Cupones` (`acertijos`, `cupones` con `acertijo_id`, `rpc("estadisticas_cupones_comercio")` y `rpc("canjear_cupon")`). No contiene módulo de experiencias ni árbol `supabase/`.
- **Ramas Backend fuera de `main`:** `origin/feature/versionar-supabase` (`a3290dd`) solo versiona `comercios`, `itinerarios` y `usuarios` (`comercios.activo DEFAULT true` y RLS `USING (activo IS TRUE)`); `origin/fix/sprint10-gemini-reintentos` (`5e89169`) no consulta `comercios` ni `domicilios` en `generar-itinerarios`; `origin/fix/qr-contract-errors` (`750dc91`) y `origin/feature/sprint7-backend-misiones` (`64f8c8a`) presentan contratos divergentes respecto a las RPC observadas en C43–C49 y `origin/main:Web/`.

### Contradicciones resueltas respecto a secciones históricas inferiores

Las secciones fechadas en el corte del **2026-11-09** (`06e245a`) se conservan abajo como registro histórico. Respecto al estado real del **2026-11-29**, quedan superadas las siguientes afirmaciones históricas:
1. El registro de usuarios (`SignUpView`) ya no es únicamente visual: está implementado con Supabase Auth y restauración de sesión ([D-013](decisions.md#d-013--restauración-local-de-la-sesión-auth)).
2. La interfaz QR manual y por cámara (`mobile_scanner`) ya no está únicamente en la rama `feature/mobile-qr-ui-s7-01c3a`: está integrada en `Mobile/` (`/cupones/consultar`), aunque su rol definitivo se alinea ahora con [D-016](decisions.md#d-016--cupones-opcionales-acertijos-comerciales-proximidad-gps-y-canje-por-token-individual).
3. El portal Web B2B evolucionó en `origin/main` (`c41300e`) más allá del PR #14 histórico (domicilios confirmados, pagos únicos Stripe y gestión de acertijos/cupones), pero sigue pendiente el versionado del esquema SQL en `main` y los pendientes técnicos listados al final de este documento.

---

## Referencia histórica del corte 2026-11-09 (`main` en `06e245a`)

Corte documental anterior del **2026-11-09** sobre `main` en `06e245a`. Contrastamos el historial de integración con el código, las referencias QR y la evidencia reportada. Las pruebas y comprobaciones remotas citadas conservan el alcance de su ejecución original.

## Actualización Mobile del 2026-11-25

- **Reportado por el usuario:** en Android, con Confirm email temporalmente desactivado en el entorno académico, C19 acreditó la creación de la cuenta Auth y su perfil por trigger, con nombres y apellidos. La cuenta quedó confirmada automáticamente y `confirmation_sent_at` quedó nulo. El resultado acredita la creación de cuenta y perfil, y no verifica la propiedad del correo ni la navegación después del alta.
- **Implementado en rama:** `feat/mobile-user-registration` parte de `2ba7903`. El alta con sesión vuelve a una sección previa o a Inicio después de cargar el perfil. El alta sin sesión presenta la confirmación pendiente. El SDK restaura la sesión bajo [D-013](decisions.md#d-013--restauración-local-de-la-sesión-auth). La versión de rama todavía requiere validación física del acceso directo, reinicio y cierre de sesión. [Auth en Flutter](../../Mobile/lib/services/supabase_auth_service.dart)
- **Verificado localmente:** análisis sin incidencias y 883 pruebas aprobadas. La suite usa respuestas HTTP y preferencias simuladas para probar el alta, la restauración con el SDK fijado, la renovación y el borrado en un reinicio. [Pruebas de restauración](../../Mobile/test/services/supabase_session_restore_test.dart) · [Pruebas de registro](../../Mobile/test/views/sign_up_view_test.dart)

## Creación de itinerarios en Mobile

- **Integrado en `integration/mobile-ux` por el PR #61, merge `4ef3f1b`:** el formulario autenticado crea un borrador mediante el INSERT de siete columnas autorizado por P03, invoca `generar-itinerarios` con el UUID devuelto y verifica el contenido persistido antes de seleccionar el viaje. La lista permite reabrir borradores y consultar generaciones pendientes. [Flujo Mobile](../../Mobile/README.md#creación-y-recuperación-de-itinerarios)
- **Confirmado por el usuario en el entorno objetivo:** las consultas C21–C27 acreditaron el INSERT por columna, el SELECT de `authenticated` y la ausencia de UPDATE y DELETE para ese rol. La función desplegada exige Bearer y conserva su configuración JWT.
- **Verificado localmente:** `flutter analyze --no-pub` sin incidencias y 924 pruebas aprobadas con `flutter test --no-pub`, frente a 883 en `9fe2d44`. Las pruebas nuevas usan HTTP simulado y dobles para los permisos del payload, la reconciliación, el aislamiento y la navegación. No se ejecutó el flujo con servicios remotos.
- **Generación comprobada por el usuario en Android:** una prueba de dos días quedó guardada con cuatro actividades, 150 MXN de costo estimado y sin coordenadas. La recuperación tras pérdida de conexión y reinicio, y el aislamiento entre cuentas con datos remotos quedan pendientes. Un registro atascado en `generando` requiere intervención de Backend. La generación no acredita disponibilidad, tarifas ni ubicaciones de experiencias comerciales.

## Experiencia de consulta de itinerarios

- **Implementado en `feat/mobile-itinerary-experience` desde `4ef3f1b`:** Mis viajes y la acción de alta aparecen primero. El resumen integra el presupuesto original. La agenda permite seleccionar un día y desplegar detalles. Mapa original y simulador se abren con el UUID del viaje. Se mantiene el generador integrado por el PR #61. [Experiencia Mobile](../../Mobile/README.md#mis-viajes-agenda-y-simulación)
- **Validación del rediseño:** análisis sin incidencias y 947 pruebas automatizadas, frente a 924 en la base. Las pruebas usan fixtures y respuestas simuladas para comprobar jerarquía, selección, recuperación, agenda histórica, navegación, presupuesto y aislamiento. Queda pendiente reproducir el recorrido del rediseño en Android con la cuenta de prueba y el viaje ya guardado.
- **Auditoría correctiva del rediseño:** el alta sigue disponible tras consultar un borrador guardado. Una operación activa o un INSERT incierto conserva su vía de recuperación. La navegación por UUID respeta cambios posteriores de selección y de sesión. Las lecturas por UUID invalidan listados anteriores. El mapa original separa sus rótulos y su cámara de la comparación. La simulación exige generación confirmada.
- **Verificación correctiva:** análisis sin incidencias y 962 pruebas aprobadas. La prueba con HTTP simulado envió un límite de 100 MXN, recibió una propuesta de 90 MXN sobre un costo original de 150 MXN y comprobó que la agenda, el presupuesto guardado, el UUID y la revisión seguían intactos. Las correcciones quedan pendientes de validación física. [Prueba del presupuesto](../../Mobile/test/views/authenticated_budget_flow_test.dart)

## Cómo interpretar este documento

Se utilizan las siguientes clasificaciones:

| Estado | Significado |
| --- | --- |
| **VERIFICADO** | Existe evidencia directa y actual en el repositorio o en una consulta de lectura ejecutada durante esta revisión. |
| **CONFIRMADO** | Existe una decisión explícita del equipo que debe aplicarse. |
| **PREPARADO** | Existe una estructura o dependencia destinada a un uso posterior, pero la funcionalidad asociada aún no está implementada. |
| **PLANIFICADO** | Forma parte del alcance o propuesta documentada, pero no existe implementación verificable actual en el repositorio. |
| **PENDIENTE DE DEFINIR** | Hace falta una decisión o no existe una definición técnica suficiente. |
| **NO VERIFICADO EN EL REPOSITORIO** | Existe contexto externo o histórico, pero el contenido actual del repositorio no permite confirmar el resultado. |
| **IMPLEMENTADO E INTEGRADO** | El código existe y su merge está confirmado en la base `main` del corte; no implica despliegue remoto o prueba física. |
| **REPORTADO** | Resultado comunicado en un PR o reporte anterior; no se ejecutó nuevamente en esta actualización. |
| **NO INTEGRADO EN MAIN** | El trabajo está en ramas/PR separados y no forma parte de la base integrada inspeccionada. |

Una dependencia instalada no demuestra una integración funcional. Una carpeta existente no demuestra que contenga funcionalidad. La ausencia de evidencia en el repositorio tampoco permite afirmar qué puede existir en documentación o sistemas externos.

## Resumen ejecutivo

| Área | Estado | Evidencia actual |
| --- | --- | --- |
| Proyecto Flutter en `Mobile/` | **VERIFICADO** | Aplicación orientada a Android con arquitectura académica conservada. |
| Aplicación móvil y navegación | **VERIFICADO** | `main.dart` configura Mapbox y Auth e inicia `MyApp` con `go_router`; existen vistas de Inicio, presupuesto, mapa, GPS y misiones. |
| Arquitectura académica | **VERIFICADO** | `models/`, `views/`, `controllers/` y `services/` contienen implementación; ya no son carpetas vacías. |
| Supabase en Mobile | **VERIFICADO** | Login, perfil propio, sesión, consulta de itinerarios y consumo autenticado del optimizador implementados. El registro de usuarios sigue siendo visual. |
| Presupuesto y Mapbox | **VERIFICADO** | Demostración local, simulación remota y relación de actividades con la vista de mapa; sin guardado de propuestas ni rutas GPS. |
| GPS y misiones | **IMPLEMENTADO E INTEGRADO / POI PENDIENTE** | El PR #27 ajustó la adquisición con permiso aproximado. La verificación de proximidad es puntual y el progreso vive en memoria. Sigue pendiente la prueba en un POI aprobado. |
| QR de Sprint 7 | **VERIFICADO / PREPARADO** | Modelo, servicio, controlador, dependencia de cámara y coordinación de capturas integrados; interfaz manual y cámara publicada fuera de `main`. |
| Aislamiento de misiones | **VERIFICADO** | S7-02A limpia progreso entre identidades y conserva renovaciones válidas del mismo usuario; no completa S7-02. |
| Portal Web B2B | **CÓDIGO INTEGRADO** | `Web/` está en `main` desde el PR #14. Pagos, autorización y despliegue quedan fuera de esta revisión. |
| Backend Supabase | **NO INTEGRADO EN MAIN** | La base revisada no contiene un árbol `supabase/`. Los servicios cliente y los reportes de despliegue se evalúan por separado. |
| Entorno técnico de referencia | **VERIFICADO ANTERIORMENTE** | Flutter 3.47.5, Dart 3.13.4 y SDK Android 36; no actualizamos herramientas en esta revisión documental. |
| Estado Git | **VERIFICADO** | `main` local, `origin/main` y la rama publicada coincidieron en `06e245a`. Los PR #27, #28 y #29 están integrados. D-009 sigue vigente. |
| Verificación disponible | **REPORTADO** | El PR #27 registra 775/775 pruebas y una comparación física de adquisición GPS. La prueba de proximidad en un POI real y la validación remota de QR siguen pendientes. |

## Mobile

Durante los Sprints 5 y 6 integramos presupuesto, Auth, itinerarios, Mapbox, GPS puntual y el flujo local de misiones. Saúl Córdova de la Torre es el responsable principal del frontend Flutter; Diego Fernando Cardiel Torres desarrolla Backend e IA. Conservamos la distinción entre ambos frentes y entre código cliente, servicios desplegados y resultados reportados.

- `main.dart` valida la configuración pública de Mapbox, prepara Auth y configura las rutas mediante `buildViexRouter`.
- `AuthController` y `SupabaseAuthService` gestionan login, perfil propio, renovación y logout. `SignUpView` no crea usuarios.
- Los servicios y controladores de itinerarios consultan y seleccionan registros propios; el optimizador presenta una simulación, no una modificación persistida.
- `ItineraryMapController` relaciona itinerario y simulación. Las actividades sin coordenadas aceptadas permanecen en una lista; no inventamos ubicaciones. MAP-01 encuadra Torreón cuando corresponde, sin convertir el centro del mapa en ubicación del dispositivo.
- `GpsController` y `GeolocatorDeviceLocationService` obtienen una muestra solicitada manualmente. `GpsMissionLocationVerifier` aplica proximidad en primer plano; no implementa geofencing continuo ni en segundo plano.
- `MissionController` conserva progreso solo en memoria. Las demostraciones siguen sin objetivo geográfico configurado y no permiten validar una visita real.

### Incrementos integrados del Sprint 7

| Incremento | Estado en `main` | Alcance comprobado | Evidencia Git |
| --- | --- | --- | --- |
| S7-01A | **IMPLEMENTADO E INTEGRADO** | `CouponValidation` y `CouponQrService`: validación HTTP autenticada, cinco estados de negocio y errores técnicos separados. | [PR #18](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/18), merge `ac8355c`, 2026-11-04. |
| S7-01B | **IMPLEMENTADO E INTEGRADO** | `CouponQrController`: carga, resultado, error, reintento y descarte por pérdida/cambio de sesión. | [PR #19](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/19), merge `11d0784`, 2026-11-04. |
| S7-01C.1 | **IMPLEMENTADO E INTEGRADO** | Dependencia exacta `mobile_scanner: 7.5.0` y compatibilidad Android comprobada en compilación local. | [PR #20](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/20), merge `704eba2`, 2026-11-04. |
| S7-01C.2 | **IMPLEMENTADO E INTEGRADO** | `QrCaptureController`: texto QR sin interpretar, control de duplicados, cierre/reinicio y callbacks tardíos. Sin pantalla ni conexión automática de captura al servicio. | [PR #21](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/21), merge `111da6f`, 2026-11-04. |
| S7-02A | **IMPLEMENTADO E INTEGRADO** | Aislamiento local de misiones por `AuthUser.id`, cancelación síncrona y descarte del progreso anónimo al iniciar sesión. | [PR #22](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/22), merge `b59eeae`, 2026-11-05. |
| Adquisición GPS con permiso aproximado | **IMPLEMENTADO E INTEGRADO** | En Android, el permiso aproximado usa `LocationAccuracy.medium` y `forceLocationManager: false`. El permiso preciso conserva `high / true`. Se mantienen el descarte de muestras antiguas, el timeout y la cancelación. | [PR #27](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/27), cambio `e3e48e0`, merge `6627f73`, 2026-11-09. |

José Ángel Lira Hernández confirmó entrada QR manual y por cámara, y la política de sesiones de S7-02A. La interfaz Flutter sigue el diseño de Paola Yamilete Mesta Marín y está publicada en una rama independiente, pendiente de integración en `main`. Estas aprobaciones no equivalen a aprobar un formato QR, un contrato de persistencia o un despliegue Backend. Los criterios se registran en [D-011](decisions.md#d-011--métodos-de-entrada-qr-para-turistas) y [D-012](decisions.md#d-012--aislamiento-local-del-progreso-entre-sesiones).

### Trabajo publicado fuera de main

| Trabajo | Rama publicada y commit | Alcance y verificación pendiente |
| --- | --- | --- |
| Interfaz QR | `feature/mobile-qr-ui-s7-01c3a`, [`a1478c2`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/a1478c21508fd72817625c2a4f9c7bc4ff5256d0) | Integra cámara y código manual en una vista dentro de la rama. Se reportaron pruebas físicas parciales de cámara en un Samsung Galaxy S22. Pendientes su integración en `main`, la validación completa del flujo y la comprobación remota de cupones. |

La referencia publicada de la interfaz QR se comprobó el 2026-11-09 en `a1478c2`. El commit queda fuera de la ascendencia de `main` y su evidencia sigue limitada a esa rama.

## Arquitectura Mobile

La arquitectura académica confirmada es:

```text
lib/
├── models/
├── views/
├── controllers/
├── services/
└── main.dart
```

| Elemento | Estado | Evidencia |
| --- | --- | --- |
| `models/` | **VERIFICADO** | Modelos de perfil, itinerarios, presupuesto/simulación, ubicación, misiones y validación QR. Los modelos provisionales anteriores no sustituyen los contratos específicos. |
| `views/` | **VERIFICADO** | Vistas basadas en Figma, presupuesto, mapa, GPS y misiones; la interfaz QR está fuera de `main`. |
| `controllers/` | **VERIFICADO** | Auth, itinerarios, presupuesto, mapa, GPS, misiones, validación QR y coordinación de capturas. |
| `services/` | **VERIFICADO** | Auth, itinerarios, optimizador HTTP, ubicación, verificación de proximidad y validación QR. Sin servicio de persistencia de misiones. |
| `main.dart` | **VERIFICADO** | Composición de dependencias, rutas y conexión del controlador de misiones con Auth. |

Esta estructura debe conservarse. No existe una decisión confirmada que autorice sustituirla por MVVM, Clean Architecture u otra arquitectura.

## Dependencias actuales

Verificamos las siguientes dependencias directas mediante `pubspec.yaml` y `pubspec.lock`, sin modificarlos:

| Dependencia | Versión resuelta | Estado | Uso verificable actual |
| --- | --- | --- | --- |
| Flutter SDK | SDK | **VERIFICADO** | Base del módulo móvil. |
| `cupertino_icons` | 1.0.9 | **VERIFICADO** | Dependencia de iconos; su presencia no demuestra una funcionalidad. |
| `go_router` | 18.0.1 | **VERIFICADO** | Navegación y protección del flujo local de misiones. |
| `http` | 1.6.0 | **VERIFICADO** | Servicios de optimización y validación QR, con clientes simulados en pruebas. |
| `mapbox_maps_flutter` | 2.26.0 | **VERIFICADO** | Vista de mapa; versión fijada según D-010. |
| `supabase_flutter` | 2.18.3 | **VERIFICADO** | Sesión, perfil y consulta de itinerarios. |
| `geolocator` | 14.1.2 | **VERIFICADO** | Ubicación puntual y cálculo de distancia. |
| `mobile_scanner` | 7.5.0 | **VERIFICADO / UI PENDIENTE** | Utilizado por el coordinador de capturas; la cámara aún no está conectada a una interfaz en `main`. |
| `flutter_test` | SDK | **VERIFICADO** | Pruebas de modelos, servicios, controladores y widgets. |
| `flutter_lints` | 6.0.0 | **VERIFICADO** | Análisis estático. |

No incorporamos paquetes nuevos para la actualización documental ni inferimos una función operativa solo por una dependencia instalada.

## Integraciones y funcionalidades

| Elemento | Estado | Evidencia disponible |
| --- | --- | --- |
| Supabase Auth y perfil | **VERIFICADO EN CÓDIGO** | Cliente inicializado con configuración pública, sesión vigente y perfil propio; no implica que registro o persistencia de misiones estén implementados. |
| Itinerarios propios | **VERIFICADO EN CÓDIGO** | Consulta y selección conforme al perfil autenticado, con descarte de respuestas antiguas. |
| Optimizador | **VERIFICADO EN CÓDIGO / EJECUCIÓN REPORTADA** | Simulación autenticada; el reporte Android de Sprint 5 obtuvo costo original de $610 MXN, ajustado de $360 y ahorro de $250 con presupuesto de $500. No incluye transporte ni guardado de la propuesta. |
| Gemini | **CONSUMO INDIRECTO / DESPLIEGUE NO REVALIDADO** | El frontend consume resultados Backend; no contiene una integración directa ni claves privadas de Gemini. |
| Mapbox e itinerario | **VERIFICADO EN CÓDIGO** | Actividades originales/conservadas/retiradas y encuadre MAP-01. Los puntos técnicos A/B ya no representan el mapa actual. Sin rutas GPS ni geocodificación automática. |
| GPS y proximidad | **VERIFICADO EN CÓDIGO / PRUEBA EN POI PENDIENTE** | El ajuste del PR #27 afecta la adquisición con permiso aproximado. El verificador conserva la política bajo demanda. Acepta `distancia + precisión <= radio`, rechaza `distancia - precisión > radio` y distingue incertidumbre. Una misión que exige permiso preciso sigue bloqueada con acceso aproximado. |
| Misiones y acertijos | **VERIFICADO LOCALMENTE** | Selección, ubicación, acertijo y finalización; demostraciones y progreso en memoria, con aislamiento S7-02A. |
| Persistencia de misiones | **PENDIENTE DE DEFINIR** | S7-02A no guarda ni restaura progreso. Falta contrato Backend de Cardiel y autorización verificable por propietario. |
| Validación QR | **VERIFICADO EN CÓDIGO** | El cliente HTTP está preparado para consultar `validar-cupon-qr`. Distingue `valido`, `invalido`, `expirado`, `inactivo` y `ya_utilizado`. HTTP 200 no equivale por sí solo a cupón válido. La consulta no consume el cupón. |
| Entrada manual y cámara QR | **CONFIRMADO / UI FUERA DE MAIN** | José aprobó ambos métodos. `main` contiene la coordinación de capturas sin interpretación de URLs, JSON o prefijos. La conexión visual está en la rama de interfaz. |
| Backend QR | **NO INTEGRADO / DESPLIEGUE NO REVALIDADO** | Los [PR #15](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/15) y [#17](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/17) seguían abiertos en GitHub el 2026-11-09. La consulta de PR no acredita migraciones aplicadas ni funciones desplegadas. |
| Portal B2B y Stripe | **CÓDIGO EN MAIN / OPERACIÓN NO AUDITADA** | El [PR #14](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/14) se integró en `0a30cb0` el 2026-11-06. El árbol `Web/` existe en la base inspeccionada. La operación de pagos y Vercel quedan fuera del corte. |

Los contratos Backend propuestos o publicados por Cardiel se revisan por separado de las decisiones aprobadas por José. El servicio QR refleja el contrato de consumo comunicado para Flutter; el contenido exacto del QR y el formato temporal siguen por confirmar. No hay suficiente base para registrar un contrato definitivo de persistencia de misiones ni para afirmar su despliegue.

## Entorno técnico de referencia

Conservamos el entorno probado de referencia. Las consultas de herramientas son evidencia anterior de preparación y desarrollo, no una nueva ejecución de Flutter durante esta actualización documental; no afirmamos que sea el único entorno compatible.

| Componente | Versión o uso | Estado de evidencia |
| --- | --- | --- |
| Windows | Windows 11 | Entorno de referencia documentado. |
| Flutter | 3.47.5 stable | **VERIFICADO ANTERIORMENTE** mediante consulta del entorno de desarrollo. |
| Dart | 3.13.4 stable | **VERIFICADO ANTERIORMENTE** mediante consulta del entorno de desarrollo; viene incluido con Flutter. |
| Android SDK | 36 | Línea base Android documentada y utilizada por la configuración Flutter. |
| Android Platform | 36 | Línea base Android documentada. |
| Android Build Tools | 36.0.0 | Línea base Android documentada. |
| Android NDK | 28.2.13676358 | Versión de referencia documentada y proporcionada por Flutter 3.47.5. |
| Git para Windows | 2.55.0.windows.3 | **VERIFICADO ANTERIORMENTE** mediante consulta del entorno de desarrollo; no se presenta como versión mínima. |
| Visual Studio Code | Editor principal | Decisión confirmada del proyecto. |
| Android Studio | Herramientas Android | Utilizado principalmente para SDK, herramientas, emuladores y JDK. |

Visual Studio para Windows Desktop no es un requisito actual y Flutter Desktop para Windows no es un objetivo vigente.

## Estado de Git

El 2026-11-09, `main` local, la referencia `origin/main` y la `main` publicada en GitHub coincidieron en [`06e245a`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/06e245a7905c840e0030740b6f28654123d41ccb). La consulta del remoto fue de solo lectura. El corte anterior del 2026-11-07 correspondía a [`36a3244`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/36a324463059579de9c9a9d2d5773f1daad23e9f).

| Elemento | Evidencia |
| --- | --- |
| Flutter integrado | PR #9 del Sprint 5, PR #10–13 del Sprint 6 y PR #18–22 del Sprint 7. El [PR #27](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/27) integró el ajuste GPS `e3e48e0` en `6627f73`. |
| Documentación previa | PR #23 (`6581fce`) registró el avance del Sprint 7. Los PR #24 (`36a3244`), #25 (`68e4894`) y #26 (`79a513b`) integraron P0, P1 y P2. |
| P3-A · Producto | El [PR #28](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/28) integró `3997995` en `3ae1c12` el 2026-11-09. Añadió [la definición del producto](../product.md) y su línea base de requisitos. |
| P3-C · Arquitectura del sistema | El [PR #29](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/29) integró `e4c72f9` en `06e245a` el 2026-11-09. Añadió [la arquitectura transversal](system-architecture.md) y sus enlaces. |
| Portal Web | PR #14 (`0a30cb0`) integrado y árbol `Web/` presente. |
| Remoto oficial | `origin` apunta al repositorio GitHub de VIEX. |
| Política vigente | D-009 establece ramas temporales, Pull Request hacia `main` y al menos una aprobación de otro integrante. El historial Git acredita merges. La aprobación se comprueba en la revisión del PR. |

La mención de un PR #14 abierto en [decisions.md](decisions.md#pendientes-de-decisión) corresponde a una referencia histórica. El merge `0a30cb0` acredita el código Web integrado. Pagos, autorización y despliegue se comprueban por separado.

La [guía Git](git-workflow.md) explica cómo distinguir una rama local, su referencia de seguimiento y el worktree que la tiene activa.

## Documentación disponible

Los siguientes documentos existen actualmente:

- [README principal](../../README.md): alcance general de Mobile y Web y orientación a las guías técnicas.
- [README de Mobile](../../Mobile/README.md): perfiles de ejecución y APK debug, módulos y verificaciones. P0 actualizó esta guía, el README principal, arquitectura y preparación en Windows.
- [Guía de contribución](../../CONTRIBUTING.md): restricciones confirmadas y prácticas de colaboración.
- [Preparación del entorno en Windows](setup-windows.md): configuración didáctica del entorno Flutter/Android.
- [Flujo de trabajo con Git y GitHub](git-workflow.md): explicación de la política Git confirmada.
- [Producto y alcance](../product.md) recoge propósito, actores y requisitos de la línea base académica.
- [Arquitectura del sistema](system-architecture.md) documenta componentes, interfaces y límites de confianza.
- [Arquitectura Mobile](architecture.md) documenta la estructura académica y las responsabilidades de Flutter.
- [Decisiones técnicas](decisions.md): decisiones confirmadas, propuestas y pendientes de definición.
- [Scripts de desarrollo](../../scripts/README.md): uso y alcance de las herramientas locales de verificación.
- `docs/development/current-state.md`: este documento de estado técnico.

La herramienta `scripts/verify-mobile.ps1` proporciona el harness local de verificación de Mobile; no es un documento ni constituye CI/CD.

La documentación académica completa, evidencias de sprint, minutas y materiales administrativos se conservan fuera del repositorio de desarrollo.

## Verificación actual

### Estado del código actual

Contrastamos el código Mobile de ubicación, misiones y QR, las rutas y los árboles de los merges #27–29. La revisión P3-E fue documental. No ejecutamos pruebas automatizadas, pruebas físicas, compilaciones ni llamadas a servicios desplegados.

### Evidencia de ejecución histórica

#### Pruebas automatizadas reportadas

Los resultados siguientes corresponden a los incrementos indicados. Incluyen pruebas locales con dobles de Auth, HTTP, cámara o ubicación. Se registran como reportes históricos, separados de las comprobaciones físicas y remotas.

| Incremento y fecha del reporte | Verificación automatizada reportada | Fuente y alcance |
| --- | --- | --- |
| S7-01A, 2026-11-04 | Análisis PASS; **668/668** pruebas, incluidas **68 QR**. | [PR #18](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/18). Modelo/servicio con HTTP simulado; llamada QR autenticada remota pendiente. |
| S7-01B, 2026-11-04 | Análisis PASS; **702/702**, incluidas **34 nuevas**. | [PR #19](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/19). Estados y aislamiento del controlador; sin UI. |
| S7-01C.1, 2026-11-04 | Resolución de dependencias, análisis, **702/702**, APK debug y manifiesto combinado: PASS. | [PR #20](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/20). Compatibilidad del plugin; no prueba física de cámara. |
| S7-01C.2, 2026-11-04 | Análisis PASS; **743/743**, incluidas **41 nuevas**. | [PR #21](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/21). Capturas y cancelaciones con dobles de cámara. |
| S7-02A, 2026-11-05 | Análisis PASS; **773/773**, incluidas **30 nuevas**. Whitespace PASS. | [PR #22](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/22). Antes: 10 fallos esperados y 6 controles; después: 16/16 escenarios y 14/14 pruebas adicionales. |
| Ajuste GPS aproximado, `e3e48e0` | Análisis PASS y **775/775** pruebas PASS. | [Reporte del PR #27](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/27). La suite cubre selección de ajustes, descarte de muestras antiguas y bloqueo de una misión que exige permiso preciso. |

En la consulta del 2026-11-05, los PR móviles revisados no mostraban checks de CI en `statusCheckRollup`. Los reportes locales acreditan las ejecuciones indicadas. La compilación APK de S7-01C.1 corresponde a ese incremento.

Conservamos como evidencia histórica el PASS de análisis, siete pruebas y APK de la base Mapbox de octubre.

#### Pruebas físicas y manuales reportadas

La observación manual del **2026-10-09** verificó cartografía y marcadores técnicos A/B de Mapbox en un emulador Android 16 / API 36. Esos puntos se retiraron después y la prueba queda asociada al mapa de ese corte.

El corte del 2026-11-05 registró **GPS físico NOT RUN** porque `flutter devices` y ADB no detectaron un Android. En un reporte posterior de la sonda base en Galaxy S22 con Android 16, el permiso preciso produjo una lectura con precisión horizontal estimada de 11.3 m, el permiso denegado produjo un error controlado y dos intentos con permiso aproximado terminaron en timeout.

El [PR #27](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/27) reporta una comparación alternada en Galaxy S22 con Android 16 para `e3e48e0`. Con permiso aproximado, `high / true` produjo tres timeouts y `medium / false` obtuvo tres lecturas aceptadas. El control preciso obtuvo una lectura y el denegado devolvió `deniedForever` con cero muestras. El resultado corresponde a adquisición puntual en ese teléfono y a la combinación de ambos parámetros.

El responsable de Flutter reportó pruebas físicas parciales de cámara QR en un Samsung Galaxy S22. Siguen pendientes el flujo completo de Android y la consulta autenticada de cupones contra el servicio desplegado.

#### Validación remota reportada

Saúl reportó en Sprint 5 una simulación Android con Supabase real. El caso incluyó siete actividades, seis conservadas, una retirada y cero coordenadas verificadas. Siguen pendientes la consulta remota QR, la persistencia de misiones y la comprobación de migraciones y políticas RLS/P03. La operación de pagos Web y Vercel se verifica por separado.

## Decisiones confirmadas

- La arquitectura académica de Mobile utiliza `models/`, `views/`, `controllers/`, `services/` y `main.dart`.
- El desarrollo principal está orientado a Android.
- El entregable contempla un APK Android.
- Visual Studio Code es el editor principal.
- Android Studio se utiliza principalmente para herramientas, SDK, emuladores y JDK de Android.
- El repositorio se utiliza exclusivamente para desarrollo; la documentación académica completa se conserva fuera.
- No deben introducirse secretos privados en el repositorio ni incrustarse dentro del APK.
- Las dependencias o integraciones deben incorporarse solo cuando exista necesidad y correspondan al alcance aprobado.
- `mapbox_maps_flutter` permanece fijado temporalmente en 2.26.0 para el entorno actual; cualquier actualización requiere una nueva verificación de compatibilidad.
- `main` es la rama integrada y el desarrollo ordinario se realiza en ramas temporales por tarea.
- Los prefijos de rama obligatorios son `feature/`, `fix/`, `docs/`, `test/` y `chore/`; no existen ramas personales permanentes.
- Todo cambio destinado a `main` se integra mediante Pull Request con al menos una aprobación de otro integrante.
- Las ramas integradas se eliminan después de comprobar que `main` contiene el cambio y que no queda trabajo pendiente.
- José confirmó ingreso QR manual y mediante cámara; el diseño y el contrato de contenido se resuelven por separado (D-011).
- José aprobó limpiar progreso entre identidades, conservar renovaciones válidas, mantener demostraciones anónimas y no transferir su progreso al login; la restauración Supabase permanece pendiente (D-012).
- Restauración local de sesión Auth en preferencias privadas de Android con renovación válida y perfil propio al arranque (D-013).
- Alcance inicial en Comarca Lagunera, aplicación móvil 100 % gratuita, monetización exclusiva mediante afiliaciones comerciales mensuales con renovación por pago manual en B2B (sin cobros recurrentes automáticos), Stripe exclusivamente en B2B, sin pagos turísticos ni reservas pagadas desde Flutter y visibilidad comercial condicionada a afiliación vigente (D-014).
- Cada comercio administra su información, domicilio y experiencia turística y puede publicar experiencias sin ofrecer cupones; prohibido inventar establecimientos, experiencias, coordenadas o recompensas (D-015).
- Cupones y acertijos opcionales redactados por el comercio, proximidad GPS obligatoria para obtener un cupón o desbloquear su acertijo, resolución correcta previa cuando hay acertijo, entrega de token individual al turista y validación/registro de canje por el comercio (D-016).
- Generación de itinerarios con Gemini a partir de comercios afiliados y experiencias publicadas sin inventar contenido; presupuesto limitado a consumo, alimentación, entradas y experiencias sin transporte y solo como estimación externa (D-017).

## Política Git confirmada

El flujo colaborativo confirmado es:

```text
main
  ↑
Pull Request + mínimo 1 aprobación
  ↑
feature/*  fix/*  docs/*  test/*  chore/*
  ↑
rama temporal por tarea
```

No se realiza desarrollo ordinario directamente sobre `main`, no se mantienen ramas personales permanentes y los cinco prefijos indicados son obligatorios.

## Pendientes de definir

### Pendientes técnicos consolidados (corte 2026-11-29)

| Pendiente técnico | Coordinación | Motivo / estado verificable |
| --- | --- | --- |
| Cálculo de vigencia mensual | Backend (Cardiel), B2B (Salma) y Mobile (Saúl) | C43–C49: no existe campo explícito de expiración y `estado_pago = 'Pagado'` no acredita por sí mismo afiliación mensual vigente. |
| Renovaciones anticipadas | Backend y B2B | Falta definir el criterio de extensión de periodo cuando un comercio realiza un pago manual antes del vencimiento. |
| Elegibilidad comercial desde Backend | Backend (Cardiel) | El catálogo móvil actual filtra `comercios.activo = true`, sin acreditar vigencia mensual; se requiere regla autoritativa en servidor sin lógica financiera en Flutter. |
| Contrato de experiencias comerciales | Backend (Cardiel), B2B (Salma) y Mobile (Saúl) | No se identificó tabla de experiencias en C43–C49 ni módulo en `origin/main:Web/`; Mobile solo tiene `demoExperiences` para invitados. |
| Protección de campos financieros | Backend (Cardiel) y B2B (Salma) | C43–C49 y la auditoría B2B requieren revisar RLS, grants por columna y seguridad de endpoints de pago para proteger campos financieros. |
| Integridad de domicilios | Backend (Cardiel) y B2B (Salma) | C43–C49 señala revisión pendiente de políticas de `domicilios`, además de alinear la propiedad del comercio (`usuario_id` vs `auth_id`). |
| Radio, precisión y caducidad GPS para recompensas | Responsable de producto / QA y Mobile | Falta aprobar valores de radio, precisión máxima y antigüedad máxima de lectura para desbloquear acertijos y obtener cupones (D-016). |
| Validación remota de proximidad | Backend (Cardiel) | C43–C49 acredita que las RPC inspeccionadas (`consultar_acertijo`, `obtener_cupon`, etc.) no validan proximidad GPS en servidor. |
| Disponibilidad y límites de cupones | Backend (Cardiel) y B2B (Salma) | Falta especificar cupos globales, vigencias temporales y condiciones de publicación respecto a la afiliación del comercio. |
| Tratamiento de recompensas obtenidas cuando vence una afiliación | Producto, Backend y B2B | Sin definición sobre vigencia, suspensión o canje de tokens individuales (`usuarios_cupones.token_canje`) ya emitidos si vence la afiliación del comercio. |
| Contextualización de Gemini mediante el catálogo elegible | Backend (Cardiel) y Mobile (Saúl) | `origin/fix/sprint10-gemini-reintentos` (`5e89169`) no consulta `comercios` ni `domicilios`; falta contrato para generar itinerarios desde comercios afiliados y experiencias publicadas (D-017). |

### Pendientes operativos y de entrega vigentes

| Pendiente o bloqueo | Responsable / coordinación | Condición para avanzar |
| --- | --- | --- |
| Aceptación física de Fase 04.2 en Android | Saúl / QA | Verificar en dispositivo físico escala métrica Mapbox, pines, `Mi ubicación`, compás nativo, Explorar unificado, precarga real de viajes en Inicio y accesibilidad al 150 %. |
| Versionado del esquema remoto en `main` | Diego Cardiel y Salma | Consolidar en migraciones versionadas en `main` las tablas, políticas RLS y RPC existentes en el proyecto remoto (C43–C49). |
| Consolidación de contrato QR y recompensas en Mobile | Cardiel, Salma y Saúl | Alinear `/cupones/consultar` (`validar-cupon-qr`), `usuarios_cupones` (`token_canje`) y las RPC `consultar_acertijo` / `obtener_cupon` / `mis_cupones` / `canjear_cupon` bajo D-016. |
| Cancelación temprana del proveedor GPS fusionado | Saúl, con coordinación de QA de José | Obtener evidencia física de cancelación nativa durante la inicialización del proveedor. |
| Identidad y firma Android definitivas | Equipo | Resolver `com.example.viex` y firma release; la configuración integrada actual sigue usando firma debug. |
| Reglas Git adicionales | Equipo | Cualquier requisito nuevo necesita una decisión; D-009 permanece vigente. |

## Riesgos y observaciones

- Un merge móvil no demuestra que las Edge Functions o migraciones remotas coincidan con su contrato. No hemos revalidado despliegues, RLS/P03 ni PostgreSQL en este corte.
- La interfaz QR y su conexión con la validación están en una rama separada. Las pruebas físicas parciales de cámara reportadas quedan como evidencia del dispositivo. Siguen pendientes la validación completa del flujo y la consulta autenticada contra el servicio desplegado. La validación no consume el cupón y el cliente turístico no implementa canje.
- La proximidad es puntual y usa una estimación de incertidumbre; no demuestra presencia absoluta ni ofrece una garantía antifraude. No implementamos seguimiento continuo o en segundo plano.
- El progreso sigue en memoria y se descarta conforme a D-012; no existe restauración desde Supabase ni transferencia automática entre identidades.
- Las coordenadas y radios sintéticos de las pruebas no son datos turísticos aprobados. MAP-01 tampoco proporciona una ubicación de dispositivo o POI.
- Las advertencias Android/Mapbox registradas durante la base de octubre son evidencia histórica; no afirmamos que se hayan reproducido o resuelto mediante esta edición documental.
- P0 documenta los perfiles de arranque y APK debug. Un APK compilado sin `ACCESS_TOKEN` comprueba la construcción, pero `main.dart` detiene su arranque.
- La identidad Android provisional y la firma debug no representan una configuración final de publicación.

Estos límites afectan la aceptación de las funcionalidades pendientes. No damos por terminado Sprint 7 ni S7-02 por su fecha prevista o por una suite local aprobada.

## Criterio de actualización

- Actualizar el estado técnico cuando cambien la implementación, la integración, las limitaciones o las condiciones para avanzar y haya evidencia verificable.
- Al registrar una prueba, conservar fecha, versión o rama, entorno, tipo de verificación, resultado y alcance. Mantener separadas las pruebas automatizadas, las comprobaciones físicas y los reportes históricos.
- Revisar las referencias a ramas cuando se publiquen, cambien de nombre, se integren o dejen de representar el estado documentado.
- Actualizar la guía operativa correspondiente si cambian los procedimientos. Registrar decisiones en [decisions.md](decisions.md) cuando exista una aprobación explícita.

Git conserva el historial de las ediciones. Los resultados fechados siguen asociados a la versión y a la verificación que los produjeron.
