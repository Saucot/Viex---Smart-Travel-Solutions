# Verificación y aceptación de VIEX

Esta guía reúne los procedimientos y la evidencia que se puede usar para revisar un incremento. La referencia de código es `main` en **44e9c7d**, merge de P3-E. Consulta la [definición del producto][producto] para el alcance académico, la [arquitectura del sistema][arquitectura] para los límites entre componentes y el [estado técnico][estado] para los resultados fechados. Esta guía documenta cómo verificarlos y registrarlos.

## Estados y criterios de aceptación

| Estado | Evidencia que lo sustenta |
| --- | --- |
| Implementado en código | Archivos y comportamiento identificables en un SHA. Puede corresponder a una rama de trabajo. |
| Integrado en `main` | El cambio forma parte de la ascendencia o del árbol integrado y se identifica su merge. |
| Prueba automatizada aprobada | La ejecución registra el caso o suite, versión, entorno y resultado. Si usa dobles, acredita el comportamiento bajo ese montaje. |
| Prueba física o de integración | El registro identifica qué componentes se conectaron y si se usó emulador o dispositivo físico. Una integración con dobles y una prueba en hardware aportan evidencias distintas. |
| Verificado con servicios remotos | Un escenario se ejecutó contra un entorno identificado, con las versiones, datos de prueba y permisos pertinentes. |
| Aceptado por el equipo | La evidencia satisface un criterio vigente y existe una decisión de aceptación registrada con el alcance revisado. |

Los estados de evidencia pueden coexistir. La integración, una suite verde y un resultado remoto aislado tienen alcances distintos. La revisión de un PR sigue [D-009][d009] y las [reglas de contribución][contribucion]. La aceptación funcional requiere identificar qué comportamiento se acordó y qué evidencia lo acredita.

- **Confirmado.** Android y el entregable APK ([D-002][d002], [D-003][d003]); custodia de secretos ([D-006][d006]); línea base de Mapbox ([D-010][d010]); entrada turística QR manual y por cámara ([D-011][d011]); aislamiento local de misiones ([D-012][d012]).
- **Histórico.** Las condiciones de la especificación académica de Sprint 1 se conservan en el [índice de requisitos][requisitos]. Su inclusión en la línea base no confirma su aplicación al próximo incremento.
- **Propuesto o pendiente.** Los escenarios de esta guía requieren validación del equipo. Los contratos, entornos y criterios sin decisión se registran como pendientes de confirmación.

## Estrategia por frente

Los comandos indicados son los procedimientos versionados. Esta actualización documental no los ejecutó.

| Frente | Pruebas, procedimiento y ubicación | Entorno y alcance de la evidencia |
| --- | --- | --- |
| **Mobile automatizado** | Desde `Mobile/`, la [guía Mobile][mobile-pruebas] documenta `flutter pub get`, `flutter analyze` y `flutter test`. Desde la raíz, el [harness][harness] combina esos pasos con el APK debug. Los [tests Mobile][mobile-tests] cubren modelos, controladores, servicios, widgets y navegación. | Usa el entorno Flutter de la [guía de preparación][windows]. Los dobles de Auth, HTTP, cámara y ubicación verifican respuestas, permisos simulados, reintentos y aislamiento. Los recorridos con dobles carecen de evidencia de servicios remotos o hardware real. |
| **Android físico y servicios remotos** | La [guía de comprobaciones Android][android] separa la demostración local de los recorridos autenticados. La [sonda GPS][gps-sonda] se ejecuta desde `Mobile/` con `flutter run -d "<ID_ANDROID>" -t test/manual/gps_android_probe.dart`. | Identifica Android, dispositivo o emulador y permisos. La sonda aísla GPS de Mapbox y Supabase. Para probar la app completa, usa su configuración pública de Mapbox y, cuando corresponda, Supabase y cuentas de prueba autorizadas. Un resultado acredita el dispositivo, cuenta, servicio y escenario registrados. |
| **APK** | Desde `Mobile/`, la [guía de APK][apk] documenta `flutter build apk --debug` y los perfiles para ejecutar el artefacto. El [harness][harness] verifica la compilación. | Usa el SDK Android y la configuración pública correspondiente al perfil. Registra el APK, su SHA de origen y la instalación y el arranque en el dispositivo. Compilar el APK sin configuración de Mapbox acredita la construcción. El punto de entrada exige esa configuración para arrancar. |
| **Web** | Desde `Web/`, `npm test` usa [Vitest][vitest] según [el manifiesto][web-package]. Los [tests Web][web-tests] cubren checkout, verificación, parámetros, claves de prueba y webhook con dobles. También existe un [árbol de pruebas anidado][web-tests-anidados]. La [guía Stripe y Vercel][stripe] documenta compilación y comprobaciones interactivas. | Usa el Node indicado en el manifiesto (`>=20.9.0`). Las pruebas controladas verifican el código bajo el montaje de Vitest. La comprobación interactiva requiere proyecto y sesión de prueba de Supabase, Stripe Test Mode y configuración del webhook cuando corresponda. La [guía Web][web] menciona Node 18 y una plantilla de entorno ausente en el árbol integrado. Confirma la configuración con el frente Web antes de usarla como procedimiento de aceptación. |
| **Backend** | En la referencia Backend correspondiente, el [workflow de validación][backend-ci] ejecuta `deno test --node-modules-dir=auto --allow-env --allow-net supabase/functions/generar-itinerarios/validation_test.ts`. El [PR #16][pr16] añade casos de persistencia del generador con dobles. | El workflow usa Deno 2.x y resuelve dependencias. Prueba el archivo del generador; la revisión de QR, RLS y despliegue requiere evidencia separada. Para operaciones remotas se necesita un entorno autorizado con funciones, migraciones, datos de prueba y permisos identificados. Consulta [los límites de arquitectura][arquitectura] y el [estado técnico][estado]. |

## Trazabilidad de requisitos

Cada ID enlaza al índice de [producto][requisitos], donde se localiza la fila original de Sprint 1. La tabla relaciona esa fila con los procedimientos y la evidencia. En la columna de criterio vigente, «por confirmar» indica que no se identificó una aceptación funcional aprobada para el alcance correspondiente.

| Requisito | Pruebas o procedimiento y alcance de la evidencia | Decisión o criterio vigente confirmado | Aceptación o verificación pendiente |
| --- | --- | --- | --- |
| [REQ-1][requisitos] | [Suite Backend][backend-tests] del generador en rama y [CI #16][ci16]. Cubre forma y persistencia simulada. Mobile integrado consulta planes existentes. | [D-006][d006] aplica a secretos. Criterio de generación por confirmar. | Modelo y contrato vigentes, inicio desde el cliente y recorrido real con Gemini y Supabase. |
| [REQ-2][requisitos] | [Validadores Backend][backend-tests] en rama y [modelos Mobile][mobile-modelos] para datos almacenados. Evidencia automatizada con casos válidos e inválidos. | Contrato vigente por confirmar. | Compatibilidad entre productor y consumidor en la versión desplegada. |
| [REQ-3][requisitos] | Sin evidencia suficiente de caché integrada, prueba o medición del efecto. | Vigencia y criterio por confirmar. | Confirmar alcance, diseño y forma de medir latencia y consumo. |
| [REQ-4][requisitos] | [Widgets del mapa][mapa-test] y observación histórica en emulador. Los marcadores dependen de coordenadas admitidas; las rutas siguen pendientes. | [D-010][d010] fija la dependencia Mapbox para Mobile. | Datos con procedencia aceptada y alcance de rutas para la entrega. |
| [REQ-5][requisitos] | [Pruebas de Auth][auth-test] y [vista de login][login-test] con dobles. Uso histórico de cuenta real en Sprint 5. El alta Mobile es visual. | [D-006][d006] aplica a secretos. Alcance de alta por confirmar. | Registro efectivo, creación del perfil y acceso en el entorno objetivo. |
| [REQ-6][requisitos] | [Pruebas de itinerarios][itinerarios-test], selección y mapa con dobles. Hay uso autenticado histórico en Android. | Criterio de aceptación por confirmar. | Recorrido con itinerario propio y denegación cruzada con cuentas distintas. |
| [REQ-7][requisitos] | Perfil de demostración y cupones en memoria en Web. Sin evidencia suficiente de gestión persistente. | Operaciones y criterios por confirmar. | Definir operaciones, persistencia y propiedad por comercio. |
| [REQ-8][requisitos] | Portal parcial, comprobaciones HTTP históricas y [pruebas Web][web-tests] de parámetros de pago. | Recorrido exigible por confirmar. | Confirmar pasos de entrega y verificar navegación con una sesión autorizada. |
| [REQ-9][requisitos] | Portal integrado, controles de sesión simulados y despliegue histórico reportado. La [guía Web de despliegue][stripe] describe el procedimiento. | [D-006][d006] aplica a secretos. Entorno de aceptación por confirmar. | Versión servida, acceso de los actores previstos y autorización comercial. |
| [REQ-10][requisitos] | [Pruebas del optimizador][presupuesto-test] con HTTP simulado y [caso real histórico del Sprint 5][evidencia]. El cliente reajusta actividades. | Aceptación del reparto por categorías por confirmar. | Confirmar alcance del reajuste y reproducir la simulación real en el entorno acordado. |
| [REQ-11][requisitos] | Hay simulación bajo demanda. Sin evidencia suficiente de alertas o reajuste disparado por promociones. | Vigencia y criterio por confirmar. | Fuente de precios y promociones, y condición que inicia el reajuste. |
| [REQ-12][requisitos] | [Pruebas de proximidad][proximidad-test] con datos sintéticos, [widgets de misiones][misiones-test] y A/B físico de adquisición del [PR #27][pr27]. | [D-012][d012] confirma aislamiento local. La política de POI está pendiente. | POI aprobado, prueba en campo y alcance de generación y retos fotográficos. |
| [REQ-13][requisitos] | Los [widgets de misiones][misiones-test] cubren finalización local. Sin evidencia suficiente de emisión de recompensas. | Elegibilidad y criterio por confirmar. | Acordar emisión, persistencia y alcance de la recompensa. |
| [REQ-14][requisitos] | [Servicio QR][qr-test] probado con HTTP simulado. [UI QR][qr-ui] en rama con dobles y cámara física parcial reportada. Backend de consulta y canje en [PR #15][pr15] y [PR #17][pr17]. | [D-011][d011] confirma cámara y entrada manual para el turista. Canje comercial pendiente. | Confirmar contrato QR y obtener evidencia separada de consulta autenticada y canje autorizado. |
| [REQ-15][requisitos] | [Tests Web][web-tests] de checkout, verificación y webhook con dobles. La auditoría histórica y el [handler integrado][webhook] se refieren a versiones distintas. | Test Mode es la condición histórica de S1. [D-006][d006] aplica a secretos. | Acreditar firma, modo, propietario y persistencia con la versión Web de prueba. |
| [REQ-16][requisitos] | [Harness Mobile][harness], Vitest y [CI Backend en rama][backend-ci]. Las suites tienen resultados de cortes diferentes. | [D-009][d009] y [contribución][contribucion] rigen revisión y evidencia pertinente al cambio. | Confirmar controles del próximo cierre, incluida la carga de datos prevista en S1. |
| [REQ-17][requisitos] | Datos demo y [seed Backend en rama][backend-seed]. Sin evidencia suficiente de carga que cumpla S1. | Catálogo y criterio por confirmar. | Acreditar procedencia y carga del catálogo autorizado en el entorno objetivo. |
| [REQ-18][requisitos] | [D-006][d006] y [sonda GPS][gps-sonda] respaldan controles técnicos concretos. Sin evidencia suficiente del aviso aplicable. | D-006 confirma custodia de secretos. Aviso y revisión por confirmar. | Localizar el aviso aprobado y su evidencia de revisión y disponibilidad. |
| [REQ-19][requisitos] | [Compilaciones debug históricas][evidencia] y prueba física de la sonda. La [guía de APK][apk] documenta la compilación por perfil. | [D-002][d002] y [D-003][d003] confirman Android y APK. | Identificar el artefacto de entrega, instalarlo y comprobar arranque y recorridos acordados. |

## Registro mínimo de evidencia

Usa una entrada por escenario y ejecución. Conserva el resultado técnico y la decisión de aceptación como campos separados. El [estado técnico][estado] mantiene los resultados fechados y sus enlaces. Esta plantilla define cómo registrarlos.

| Campo | Qué registrar |
| --- | --- |
| Requisito o escenario | ID y criterio aplicable, con su fuente y estado de aprobación. |
| Versión o artefacto | SHA y rama o PR. Para APK, identificador o huella del artefacto y SHA de origen. |
| Fecha | Fecha de ejecución y zona horaria cuando afecte la interpretación. |
| Entorno y dispositivo | Local, CI o remoto, versión de servicios, Android o navegador y modelo de dispositivo cuando aplique. |
| Tipo de prueba | Unitaria, widget, integración con dobles, manual, física, remota o verificación de compilación. Indicar qué dependencias fueron simuladas. |
| Datos de prueba | Identificadores ficticios o referencias a datos autorizados. Omitir credenciales, JWT, coordenadas personales y otros datos identificables. |
| Resultado observado | Qué ocurrió y si cumplió el criterio del escenario. Distinguir PASS, FAIL, no ejecutado o inconcluso. |
| Limitaciones | Qué condiciones, componentes, dispositivos o resultados quedan fuera. |
| Evidencia | Enlace al log, PR o reporte con acceso adecuado. |
| Ejecución y revisión | Persona o rol que ejecutó y quien revisó. |
| Estado de aceptación | Pendiente, aceptado o rechazado, con referencia al acuerdo cuando exista. |

## Escenarios prioritarios pendientes de aprobación

Los escenarios siguientes proponen qué evidencia reunir. Los responsables mencionados corresponden a los frentes identificados en [producto][producto] y [estado técnico][pendientes]. Cuando no hay una asignación de aceptación explícita, queda por confirmar con el equipo.

| Escenario | Evidencia por reunir y coordinación |
| --- | --- |
| **Registro, perfil e itinerarios propios** | Recorrido de alta, acceso, perfil propio y lectura de un plan compatible. Saúl para Mobile y Cardiel para Auth y datos. José debe confirmar el alcance de entrega con el equipo. |
| **Aislamiento entre cuentas y RLS** | Dos cuentas de prueba con datos distintos. Registrar accesos propios y denegaciones cruzadas en el entorno identificado. Cardiel para las políticas Backend y Saúl para el recorrido Mobile, con QA de José. |
| **Autorización entre comercios** | Comprobar operaciones propias y denegación cruzada con comercios de prueba distintos. Salma y Cardiel deben confirmar qué vincula una cuenta con un comercio y qué operaciones se revisan. |
| **Generación de itinerarios y JSON** | Identificar contrato, modelo, versión desplegada y recorrido desde la solicitud hasta la lectura del plan. Cardiel confirma Backend y Saúl contrasta el consumo Mobile. |
| **Simulación presupuestaria real** | Cuenta e itinerario de prueba, solicitud y respuesta reconciliables y estados en la vista. Saúl y Cardiel verifican sus frentes. El equipo debe confirmar el alcance del reparto por categorías. |
| **Consulta QR y canje comercial** | Dos registros de evidencia. Para consulta, probar cámara y entrada manual con sesión y cupones autorizados. Para canje, verificar propiedad, autorización y consumo en el entorno acordado. Cardiel confirma el contrato, Saúl ejecuta la consulta y José coordina QA. El responsable de la prueba comercial debe confirmarse con el frente Web. |
| **Stripe Test Mode y webhook** | Verificar por separado sesión de pago, modo, firma, propietario y resultado de la escritura del webhook. Salma y Cardiel deben conciliar identificadores y confirmar entorno y permisos. |
| **GPS puntual, cancelación y POI** | Separar adquisición, cancelación efectiva durante el arranque del proveedor y proximidad en campo. Para la cancelación, observar que el intento cancelado no deja una solicitud nativa activa. José aprueba POI y política; Saúl prepara y ejecuta con QA. |
| **Persistencia y restauración de misiones** | Verificar guardado, restauración e aislamiento de propietarios una vez definido el contrato. Cardiel confirma el contrato, Saúl la integración y José las reglas de aceptación. |
| **APK de entrega** | Identificar el APK, instalarlo, arrancarlo y ejecutar los recorridos acordados en Android. Saúl prepara el artefacto; el equipo confirma la versión y evidencia exigidas. |
| **Privacidad y datos personales** | Localizar el aviso aplicable, los datos tratados y la evidencia de revisión. José y el equipo deben confirmar la fuente aprobada y el responsable de revisión. |
| **Accesibilidad de recorridos principales** | Proponer recorridos de lectura, navegación y uso con texto ampliado y tecnologías de asistencia. Consultar a Paola y Saúl para diseño y ejecución. El alcance y el responsable de aceptación quedan por confirmar. |

## Límites de la evidencia histórica

- El [PR #27][pr27] reportó **775/775** pruebas y análisis PASS para `e3e48e0`. El A/B con permiso aproximado acredita adquisición puntual en el Galaxy S22 con Android 16 probado. La cancelación durante la inicialización nativa y la proximidad en un POI real requieren evidencias propias.
- Las pruebas de UI QR de `a1478c2` corresponden a [esa rama][qr-ui]. Los checks Backend de QR ejecutan la suite de generación según el [workflow][backend-ci]. El cierre de Sprint 6 reportó comprobaciones remotas de estados, autorización, concurrencia y RLS para el Backend de `1fb3d2f`. Falta verificar el entorno vigente y acreditar por separado consulta y canje.
- La auditoría Web histórica compiló y ejecutó casos controlados para [`d4648ad`][web-historico]. Los hallazgos de inspección en el [webhook actual][webhook] incluyen una comprobación de modo ausente y la interpretación de un ID de Auth como ID de comercio. Falta ejecutar la comprobación en el HEAD actual.
- Un APK debug compilado acredita la construcción para ese SHA. El APK de entrega exige identificar el artefacto y comprobar instalación y arranque con el perfil acordado.
- Un HTTP 200 por sí solo acredita una respuesta HTTP. El [webhook][webhook] puede devolverlo tras un error de inserción y las [pruebas del cliente QR][qr-test] distinguen el estado comercial de la respuesta de transporte. La evidencia de persistencia o canje debe verificar su resultado.

[producto]: ../product.md
[requisitos]: ../product.md#5-trazabilidad-de-requisitos
[arquitectura]: ../development/system-architecture.md
[estado]: ../development/current-state.md
[evidencia]: ../development/current-state.md#evidencia-de-ejecución-histórica
[pendientes]: ../development/current-state.md#pendientes-de-definir
[contribucion]: ../../CONTRIBUTING.md#cuándo-una-tarea-está-terminada
[windows]: ../development/setup-windows.md
[d002]: ../development/decisions.md#d-002--plataforma-objetivo-actual
[d003]: ../development/decisions.md#d-003--entregable-android
[d006]: ../development/decisions.md#d-006--manejo-de-secretos
[d009]: ../development/decisions.md#d-009--flujo-git-colaborativo
[d010]: ../development/decisions.md#d-010--versión-compatible-de-mapbox-para-mobile
[d011]: ../development/decisions.md#d-011--métodos-de-entrada-qr-para-turistas
[d012]: ../development/decisions.md#d-012--aislamiento-local-del-progreso-entre-sesiones
[mobile-pruebas]: ../../Mobile/README.md#verificación
[android]: ../../Mobile/README.md#comprobaciones-manuales-en-android
[apk]: ../../Mobile/README.md#apk-debug-para-instalar-en-android
[harness]: ../../scripts/README.md
[mobile-tests]: ../../Mobile/test/
[mobile-modelos]: ../../Mobile/test/models/
[gps-sonda]: ../../Mobile/test/manual/gps_android_probe.dart
[mapa-test]: ../../Mobile/test/views/itinerary_map_view_test.dart
[auth-test]: ../../Mobile/test/services/supabase_auth_service_test.dart
[login-test]: ../../Mobile/test/views/sign_in_view_test.dart
[itinerarios-test]: ../../Mobile/test/services/itinerary_service_test.dart
[presupuesto-test]: ../../Mobile/test/services/budget_optimizer_service_test.dart
[proximidad-test]: ../../Mobile/test/services/gps_mission_location_verifier_test.dart
[misiones-test]: ../../Mobile/test/views/mission_flow_test.dart
[qr-test]: ../../Mobile/test/services/coupon_qr_service_test.dart
[web]: ../../Web/README.md
[web-package]: ../../Web/package.json
[web-tests]: ../../Web/tests/
[web-tests-anidados]: ../../Web/Web/tests/
[vitest]: ../../Web/vitest.config.mjs
[stripe]: ../../Web/GUIA_STRIPE_VERCEL.md
[webhook]: ../../Web/app/api/stripe/webhook/route.js
[web-historico]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/d4648adde1f07745b85c0c23ad5aa3399f2beb72
[qr-ui]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/a1478c21508fd72817625c2a4f9c7bc4ff5256d0
[backend-ci]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/blob/750dc9130ac8b18b70ab22b058137b8276ab94d9/.github/workflows/supabase-validation.yml
[backend-tests]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/blob/893fa8c112687a3ee9fd833e4016148ff3f0807c/supabase/functions/generar-itinerarios/validation_test.ts
[backend-seed]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/blob/a4331f335f007ba38daa544ef27f362e33e96317/supabase/seed.sql
[ci16]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/actions/runs/41675692226
[pr15]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/15
[pr16]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/16
[pr17]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/17
[pr27]: https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/27
