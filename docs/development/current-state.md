# Estado actual de VIEX

## Propósito

Este documento resume el estado técnico verificable del repositorio VIEX. Su función es distinguir con claridad lo que existe, lo que está preparado para uso futuro, lo que forma parte del alcance planificado y lo que todavía requiere una decisión.

Es una referencia técnica viva, no un roadmap, backlog, cronograma, manual de instalación ni historial de cambios. El estado de implementación se basa principalmente en los archivos actuales del repositorio y en consultas reproducibles.

Corte documental: **2026-11-07**. Contrastamos `main` en `36a3244`, merge del PR #24 de la actualización documental P0, con el código Mobile, las ramas publicadas de QR y GPS y la evidencia histórica.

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
| GPS y misiones | **VERIFICADO / PENDIENTE DE DEFINIR** | Lectura puntual, proximidad y flujo local implementados. Falta POI aprobado y prueba física; no hay persistencia del progreso. |
| QR de Sprint 7 | **VERIFICADO / PREPARADO** | Modelo, servicio, controlador, dependencia de cámara y coordinación de capturas integrados; interfaz manual y cámara publicada fuera de `main`. |
| Aislamiento de misiones | **VERIFICADO** | S7-02A limpia progreso entre identidades y conserva renovaciones válidas del mismo usuario; no completa S7-02. |
| Portal Web B2B | **CÓDIGO INTEGRADO** | `Web/` está en `main` desde el PR #14. Pagos, autorización y despliegue quedan fuera de esta revisión. |
| Backend Supabase | **NO INTEGRADO EN MAIN** | La base revisada no contiene un árbol `supabase/`. Los servicios cliente y los reportes de despliegue se evalúan por separado. |
| Entorno técnico de referencia | **VERIFICADO ANTERIORMENTE** | Flutter 3.47.5, Dart 3.13.4 y SDK Android 36; no actualizamos herramientas en esta revisión documental. |
| Estado Git | **VERIFICADO** | `main` remota contiene los PR #18–22 y las actualizaciones documentales #23 y #24. D-009 sigue vigente. |
| Verificación disponible | **REPORTADO** | S7-02A reportó análisis sin incidencias y 773/773 pruebas el 2026-11-05. Siguen pendientes la prueba de proximidad en un POI real y la validación QR remota. |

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

José Ángel Lira Hernández confirmó entrada QR manual y por cámara, y la política de sesiones de S7-02A. La interfaz Flutter sigue el diseño de Paola Yamilete Mesta Marín y está publicada en una rama independiente, pendiente de integración en `main`. Estas aprobaciones no equivalen a aprobar un formato QR, un contrato de persistencia o un despliegue Backend. Los criterios se registran en [D-011](decisions.md#d-011--métodos-de-entrada-qr-para-turistas) y [D-012](decisions.md#d-012--aislamiento-local-del-progreso-entre-sesiones).

### Trabajo publicado fuera de main

| Trabajo | Rama publicada y commit | Alcance y verificación pendiente |
| --- | --- | --- |
| Interfaz QR | `feature/mobile-qr-ui-s7-01c3a`, [`a1478c2`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/a1478c21508fd72817625c2a4f9c7bc4ff5256d0) | Integra cámara y código manual en una vista dentro de la rama. Se reportaron pruebas físicas parciales de cámara en un Samsung Galaxy S22. Pendientes su integración en `main`, la validación completa del flujo y la comprobación remota de cupones. |
| GPS aproximado | `feature/mobile-approximate-location-experiment-s7`, [`e3e48e0`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/e3e48e0f5d276367d53173354af8fe9a1969a5e0) | Evalúa `LocationAccuracy.medium` y `forceLocationManager: false` para permiso aproximado. La base integrada conserva `LocationAccuracy.high` y `forceLocationManager: true` en la adquisición Android. Falta comprobar el resultado experimental en el teléfono. |

Los dos commits se comprobaron en el remoto y quedan fuera de la ascendencia de `main`. Las pruebas de cada rama conservan su propio alcance.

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
| GPS y proximidad | **VERIFICADO EN CÓDIGO / PRUEBA EN POI PENDIENTE** | Verificación bajo demanda; acepta `distancia + precisión <= radio`, rechaza `distancia - precisión > radio` y distingue incertidumbre. La política por POI debe aprobarse. |
| Misiones y acertijos | **VERIFICADO LOCALMENTE** | Selección, ubicación, acertijo y finalización; demostraciones y progreso en memoria, con aislamiento S7-02A. |
| Persistencia de misiones | **PENDIENTE DE DEFINIR** | S7-02A no guarda ni restaura progreso. Falta contrato Backend de Cardiel y autorización verificable por propietario. |
| Validación QR | **VERIFICADO EN CÓDIGO** | Consume `validar-cupon-qr`; distingue `valido`, `invalido`, `expirado`, `inactivo` y `ya_utilizado`. HTTP 200 no equivale por sí solo a cupón válido. No realiza canje. |
| Entrada manual y cámara QR | **CONFIRMADO / UI FUERA DE MAIN** | José aprobó ambos métodos. `main` contiene la coordinación de capturas sin interpretación de URLs, JSON o prefijos. La conexión visual está en la rama de interfaz. |
| Backend QR | **NO INTEGRADO / DESPLIEGUE NO REVALIDADO** | [PR #15](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/15) y [PR #17](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/17) son referencias del corte anterior. La inspección actual de Git no acredita su estado en GitHub, migraciones aplicadas ni funciones desplegadas. |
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

Consultamos el remoto en modo lectura el **2026-11-07**. `main` remota, `origin/main` en el repositorio inspeccionado y `main` local apuntaban a [`36a3244`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/36a324463059579de9c9a9d2d5773f1daad23e9f). Las tres referencias se comprueban por separado en cada corte.

| Elemento | Evidencia |
| --- | --- |
| Flutter integrado | PR #9 del Sprint 5, PR #10–13 del Sprint 6 y PR #18–22 del Sprint 7 en el historial de `main`. |
| Documentación | PR #23 (`6581fce`) registró el avance del Sprint 7. El [PR #24](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/24) integró P0 en `36a3244`. |
| Portal Web | PR #14 (`0a30cb0`) integrado y árbol `Web/` presente. |
| Remoto oficial | `origin` apunta al repositorio GitHub de VIEX. |
| Política vigente | D-009 establece ramas temporales, Pull Request hacia `main` y al menos una aprobación de otro integrante. El historial Git acredita merges. La aprobación se comprueba en la revisión del PR. |

La [guía Git](git-workflow.md) explica cómo distinguir una rama local, su referencia de seguimiento y el worktree que la tiene activa.

## Documentación disponible

Los siguientes documentos existen actualmente:

- [README principal](../../README.md): alcance general de Mobile y Web y orientación a las guías técnicas.
- [README de Mobile](../../Mobile/README.md): perfiles de ejecución y APK debug, módulos y verificaciones. P0 actualizó esta guía, el README principal, arquitectura y preparación en Windows.
- [Guía de contribución](../../CONTRIBUTING.md): restricciones confirmadas y prácticas de colaboración.
- [Preparación del entorno en Windows](setup-windows.md): configuración didáctica del entorno Flutter/Android.
- [Flujo de trabajo con Git y GitHub](git-workflow.md): explicación de la política Git confirmada.
- [Arquitectura](architecture.md): organización actual y restricciones arquitectónicas confirmadas.
- [Decisiones técnicas](decisions.md): decisiones confirmadas, propuestas y pendientes de definición.
- [Scripts de desarrollo](../../scripts/README.md): uso y alcance de las herramientas locales de verificación.
- `docs/development/current-state.md`: este documento de estado técnico.

La herramienta `scripts/verify-mobile.ps1` proporciona el harness local de verificación de Mobile; no es un documento ni constituye CI/CD.

La documentación académica completa, evidencias de sprint, minutas y materiales administrativos se conservan fuera del repositorio de desarrollo.

## Verificación actual

### Estado del código actual

Inspeccionamos los modelos, servicios y controladores QR, `MissionController`, Auth y su composición en `main.dart`, además de las dependencias. La evidencia de los PR permite confirmar integración; no ejecutamos Flutter ni pruebas Backend en esta actualización documental.

### Evidencia de ejecución histórica

Los resultados siguientes fueron **reportados durante cada incremento**, con pruebas locales y dobles de Auth, HTTP, cámara o ubicación. Son evidencia previa, no ejecuciones nuevas ni resultados de CI de esta actualización.

| Incremento y fecha del reporte | Verificación automatizada reportada | Fuente y alcance |
| --- | --- | --- |
| S7-01A, 2026-11-04 | Análisis PASS; **668/668** pruebas, incluidas **68 QR**. | [PR #18](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/18). Modelo/servicio con HTTP simulado; llamada QR autenticada remota pendiente. |
| S7-01B, 2026-11-04 | Análisis PASS; **702/702**, incluidas **34 nuevas**. | [PR #19](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/19). Estados y aislamiento del controlador; sin UI. |
| S7-01C.1, 2026-11-04 | Resolución de dependencias, análisis, **702/702**, APK debug y manifiesto combinado: PASS. | [PR #20](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/20). Compatibilidad del plugin; no prueba física de cámara. |
| S7-01C.2, 2026-11-04 | Análisis PASS; **743/743**, incluidas **41 nuevas**. | [PR #21](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/21). Capturas y cancelaciones con dobles de cámara. |
| S7-02A, 2026-11-05 | Análisis PASS; **773/773**, incluidas **30 nuevas**. Whitespace PASS. | [PR #22](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/22). Antes: 10 fallos esperados y 6 controles; después: 16/16 escenarios y 14/14 pruebas adicionales. |

En la consulta del 2026-11-05, los PR móviles revisados no mostraban checks de CI en `statusCheckRollup`. Los reportes locales acreditan las ejecuciones indicadas. La compilación APK de S7-01C.1 corresponde a ese incremento.

Conservamos como evidencia histórica el PASS de análisis, siete pruebas y APK de la base Mapbox, y la observación manual de cartografía y puntos técnicos A/B del **2026-10-09** en emulador Android 16 / API 36. Esos puntos se retiraron después; esa prueba no representa el mapa actual ni una visita física.

Saúl reportó en Sprint 5 una ejecución Android con Supabase real del optimizador: siete actividades, seis conservadas, una retirada y cero coordenadas verificadas. Este resultado no valida remotamente QR, persistencia de misiones o RLS/P03, ni se repitió en esta revisión.

El corte del 2026-11-05 registró **GPS físico NOT RUN** en el intento de preparación de la sonda aislada, porque `flutter devices` y ADB no detectaron un Android. En un reporte posterior del responsable Flutter, la sonda en un Galaxy S22 con Android 16 obtuvo lectura con permiso preciso (precisión horizontal estimada de 11.3 m) y un error controlado con permiso denegado. Con permiso aproximado, dos intentos terminaron en timeout. Es evidencia reportada de lectura aislada. Siguen pendientes la comprobación física del experimento GPS y la prueba de proximidad en un POI aprobado.

El responsable de Flutter reportó pruebas físicas parciales de cámara QR en un Samsung Galaxy S22. La evidencia se limita a esa comprobación parcial en el dispositivo. La validación del flujo QR de extremo a extremo, incluida la consulta autenticada de cupones contra el servicio desplegado, sigue pendiente.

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

| Pendiente o bloqueo | Responsable / coordinación | Condición para avanzar |
| --- | --- | --- |
| Interfaz QR manual y cámara | Saúl, con diseño de Paola y revisión de José | Revisar la rama publicada `a1478c2`, comprobar cámara y entrada manual y tramitar su integración mediante D-009. |
| Contenido del QR y fecha de expiración | Diego Cardiel | Confirmar formato exacto, interpretación permitida y formato temporal/zona horaria. No inferir URLs, JSON o prefijos. |
| Validación completa del flujo QR y comprobación remota de cupones | Cardiel y Saúl; QA de José | Completar la validación en Android a partir de las pruebas parciales reportadas y comprobar la consulta autenticada con cuenta y cupón de prueba autorizados. El estado del despliegue se comprueba por separado de los PR #15 y #17. |
| Persistencia S7-02 | Cardiel para contrato Backend; Saúl para integración; José para reglas de aceptación | Versionar identificadores, operaciones, estados, errores y autorización por propietario. S7-02A no completa este entregable. |
| POI y política de proximidad S7-03 | José aprueba; Saúl prepara y ejecuta, con QA | Coordenadas verificadas, radio, precisión máxima y antigüedad aprobados. Las misiones actuales no tienen objetivo geográfico. |
| Prueba física GPS y proximidad | Saúl, con coordinación de QA de José | Reproducir el caso de permiso aproximado antes y después del experimento. Para proximidad, ejecutar el protocolo en un POI aprobado con Android autorizado y un APK identificable. |
| Backend y operación Web | Cardiel y Salma, según el frente | Confirmar por separado la integración y el despliegue del Backend y la operación de Web. |
| Identidad y firma Android definitivas | Equipo | Resolver `com.example.viex` y firma release; la configuración actual sigue usando firma debug. |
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
