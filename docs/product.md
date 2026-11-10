# VIEX — Definición del producto

Primera versión para revisión del equipo. El estado de implementación se contrastó con la línea integrada en **79a513b**. Consulta el [estado técnico][estado] para conocer los cortes de evidencia, las ramas pendientes y las verificaciones históricas.

## 1. Identidad y propósito

VIEX – Smart Travel Solutions es un proyecto académico de Ingeniería en Sistemas Computacionales. Nace de la dificultad de planear un viaje cuando la información está dispersa y las opciones disponibles no se adaptan al tiempo, los intereses y el presupuesto del viajero. La propuesta también identifica una oportunidad de dar visibilidad a recintos culturales y pequeños comercios locales.

El ámbito inicial es la **Comarca Lagunera**. La propuesta reúne planificación personalizada, exploración cultural y control del presupuesto en una aplicación para viajeros. El portal B2B ofrece a los comercios afiliados un canal para presentar servicios y promociones. Las misiones y recompensas se plantearon para incentivar el descubrimiento de experiencias locales. La propuesta académica describe el problema y el enfoque en las pp. 2–5. La especificación de Sprint 1 desarrolla el propósito y los actores en las pp. 5–7.

## 2. Objetivos y alcance

- **Objetivo académico original.** Construir un asistente turístico con itinerarios adaptativos mediante IA, un portal para comercios, un optimizador de presupuesto y misiones culturales. La propuesta incluye pagos simulados, pruebas de calidad y entrega de un APK.
- **Capacidades previstas.** La línea base académica de Sprint 1 contempla generación y consulta de itinerarios, cartografía y rutas, autenticación, gestión comercial, presupuesto, misiones, recompensas, cupones QR y pagos de prueba. El [índice de requisitos](#5-trazabilidad-de-requisitos) conserva ese alcance histórico.
- **Capacidades integradas.** Mobile incluye acceso por correo, perfil propio, consulta de itinerarios, presupuesto de demostración y simulación autenticada, mapa de actividades, GPS puntual y misiones locales con aislamiento de sesión. Incluye la base técnica de consulta QR. Web integra acceso por Supabase, pantallas comerciales y código para pagos de prueba. La [arquitectura Mobile][arquitectura] explica los recorridos y el [estado técnico][estado] distingue integración, despliegue y validación.
- **Alcance actual del MVP por confirmar.** Android y el APK están confirmados por [D-002] y [D-003]. El equipo aún debe acordar qué requisitos de la línea base se exigirán en la próxima entrega, cuáles se demostrarán parcialmente y cuáles se diferirán. La propuesta y su cronograma son fuentes históricas. El backlog vigente también debe confirmarse con el equipo.
- **Límites y dependencias.** Stripe se planteó en modo de prueba. La consulta QR turística es informativa y el canje comercial queda fuera de Mobile. La generación por IA corresponde al Backend. Los recorridos autenticados dependen de Supabase y sus permisos. La cartografía requiere Mapbox. La validación de una misión en campo requiere un punto de interés (POI) y una política de precisión aprobados. La UI QR y el experimento GPS siguen fuera de la base integrada de este corte. El repositorio no acredita por sí solo despliegues, políticas remotas ni cierre del MVP.

## 3. Actores del sistema

| Actor | Uso previsto en Sprint 1, p. 7 | Acceso sustentado por el código integrado |
| --- | --- | --- |
| Viajero o turista | Indicar preferencias, consultar planes, gestionar su presupuesto y participar en misiones. | Puede explorar la demostración sin cuenta. El acceso a itinerarios propios y a la simulación remota requiere sesión y perfil compatibles. El registro es visual. La consulta QR tiene componentes técnicos integrados y su pantalla está en una rama separada. |
| Comercio afiliado | Administrar perfil, servicios, precios, horarios y promociones, y atender solicitudes de reserva. | Web permite iniciar sesión y acceder a pantallas del portal. El perfil y los cupones son demostrativos. El checkout comprueba sesión y la verificación del pago usa el ID del usuario. Esto deja por acreditar la afiliación y la autorización por comercio en cada operación. |
| Equipo VIEX, administración y QA | Verificar comercios, supervisar políticas y comprobar la calidad del producto. | Las fuentes describen responsabilidades del equipo. No identifiqué un rol de administración del producto o un portal de QA integrado en esta base. |

Referencias del código y las guías de [Mobile][mobile], [portal Web][web], [perfil comercial][perfil-web], [cupones Web][cupones-web] y [verificación de pago][verificar-pago].

## 4. Capacidades y recorridos

| Recorrido | Inicio y resultado esperado | Estado y dependencias |
| --- | --- | --- |
| **Generar un itinerario** | El viajero indica preferencias, fechas y ubicación. El sistema devuelve un plan personalizado en JSON estructurado. | Es el recorrido previsto en la especificación. Hay generación y validación JSON en una referencia Backend separada. Mobile integrado consulta planes existentes. Faltan confirmar el contrato vigente, el entorno y la prueba desde la solicitud hasta el resultado. |
| **Consultar un itinerario existente** | El viajero inicia sesión y elige un plan propio. Puede revisar sus actividades y abrirlo en el mapa. | Implementado en Mobile. Requiere perfil propio, itinerarios compatibles y autorización en Supabase. |
| **Simular presupuesto y revisar el mapa** | El viajero fija un máximo y consulta una propuesta de ajuste. El mapa muestra las actividades y su estado. | Mobile distingue demostración local y simulación autenticada. La simulación integrada excluye transporte y no guarda la propuesta. Mapbox muestra marcadores para coordenadas con procedencia aceptada. La referencia de cámara es independiente de los marcadores. |
| **Completar una misión** | El viajero selecciona una misión, solicita una lectura de ubicación y, si la verificación es satisfactoria, responde el acertijo. | El flujo y el progreso en memoria están implementados. Una misión sin objetivo geográfico mantiene bloqueado el acertijo. Quedan pendientes el contrato de persistencia y la prueba física en un POI aprobado. [D-012] regula el aislamiento entre sesiones. |
| **Consultar la validez de un QR** | El turista escribe o escanea un código y consulta el estado del cupón. | [D-011] confirma ambos métodos. La UI está fuera de la base integrada. La consulta autenticada depende del contenido QR, el contrato temporal y el servicio desplegado. La operación no consume el cupón. |
| **Canjear un cupón** | Un comercio autorizado presenta el código y obtiene el resultado de la operación de canje. | Existe un artefacto Backend en una rama separada. Faltan el recorrido comercial confirmado, el contrato vigente y la validación conjunta de autorización y consumo. |
| **Operar el portal comercial** | El comercio inicia sesión y administra su oferta. El pago de prueba permite ensayar el checkout y comprobar su resultado. | Hay pantallas comerciales y rutas de pago. La gestión persistente de oferta y reservas, el aislamiento por comercio y la operación desplegada requieren comprobación separada. |

Consulta la [arquitectura][arquitectura], el [estado técnico][estado], la [guía Web][web] y la [guía de Stripe y Vercel][stripe-guia].

## 5. Trazabilidad de requisitos

**S1** significa *Cierre de Sprint 1*, especificación v1.0 del 25 de septiembre de 2026, con aprobaciones registradas. Los 19 requisitos de la tabla corresponden a la línea base académica. La columna de vigencia recoge lo confirmado o pendiente para el alcance actual. Los criterios atribuidos a S1 son históricos y no equivalen automáticamente a criterios de aceptación actuales aprobados. Los pendientes requieren acuerdo o evidencia adicional. El guion indica que no se identificó una decisión específica aplicable. Las referencias Backend citadas corresponden a commits disponibles en Git, fuera de la base integrada.

| ID y fuente | Requisito original resumido | Vigencia actual y decisión aplicable | Implementación y evidencia | Criterio de aceptación |
| --- | --- | --- | --- | --- |
| REQ-1 · S1 p. 8 | Generar itinerarios con Gemini a partir de gustos, fechas y ubicación. S1 cita Gemini 2.5 Flash. | Generación y modelo de IA vigentes por confirmar. [D-006] aplica al manejo de secretos. | La función Backend (a4331f3) declara el modelo gemini-3.5-flash-lite. Mobile integrado [lee itinerarios][itinerarios] y no inicia esa generación. | Según S1, generar un plan a partir de los datos del viajero. Pendientes el contrato, el modelo acordado y la prueba de extremo a extremo. |
| REQ-2 · S1 p. 8 | Recibir y procesar la respuesta de IA como JSON estructurado. | Contrato actual por confirmar · —. | En a4331f3 hay un validador Backend y pruebas versionadas. El [modelo Mobile][modelo-itinerario] consume itinerarios almacenados. | Según S1, procesar JSON estructurado. Pendientes el esquema vigente y los casos de aceptación entre Backend y cliente. |
| REQ-3 · S1 p. 9 | Guardar en caché en Supabase los itinerarios populares de la región para reducir latencia y consumo de IA. | Vigencia por confirmar · —. | No se localizó una caché de itinerarios en la línea integrada. [Estado técnico][estado]. | Según S1, reducir latencia y consumo. Pendientes el diseño y una forma acordada de medirlos. |
| REQ-4 · S1 p. 9 | Mostrar en Mapbox los puntos y rutas del itinerario. | Cartografía sustentada en código. Ampliación a rutas pendiente. [D-010] fija la dependencia Mobile. | [Mapa Mobile][mapa] con actividades y marcadores condicionados a coordenadas aceptadas. Rutas del itinerario fuera del alcance implementado. | Según S1, mostrar puntos y rutas. La guía Mobile documenta el caso de las actividades sin coordenadas aceptadas. |
| REQ-5 · S1 p. 9 | Permitir registro e inicio de sesión del viajero mediante Supabase Auth. | Inicio de sesión implementado. Alcance vigente del alta por confirmar · [D-006]. | [Login y perfil][auth] integrados. [Registro][registro] visual, sin alta. | Según S1, registro y acceso mediante Auth. Pendiente validar el alta y el acceso con perfil propio en el entorno acordado. |
| REQ-6 · S1 p. 9 | Consultar y visualizar itinerarios generados desde Mobile. | Consulta de planes propios implementada. Alcance de aceptación por confirmar · —. | [Servicio de itinerarios][itinerarios], selección y [mapa][mapa] integrados. | Según S1, consultar y visualizar el plan. La guía Mobile describe la comprobación con cuenta, itinerario propio compatible y mapa. |
| REQ-7 · S1 p. 9 | Registrar y administrar perfil, responsable, contacto, ubicación, servicios, precios, horarios, fotos, presencia web, medios de pago y promociones del comercio. | Alcance de gestión comercial por confirmar · —. | [Perfil][perfil-web] visual y [cupones][cupones-web] en memoria. | Según S1, registrar y administrar los datos comerciales. Pendientes la persistencia y la autorización por comercio. |
| REQ-8 · S1 p. 9 | Navegar desde login y dashboard a perfil, servicios y su edición, promociones, reservas o solicitudes, y estadísticas. | Recorrido comercial vigente por confirmar · —. | [Portal Web][web] con login, dashboard, perfil y cupones, además de pagos de prueba. El recorrido original está incompleto. | Según S1, recorrer la navegación comercial descrita. Pendiente confirmar qué pasos son obligatorios en la entrega. |
| REQ-9 · S1 p. 9 | Desplegar el portal Next.js/Tailwind en Vercel y autenticar usuarios y comercios con Supabase Auth. | Alcance de autenticación y entorno de aceptación por confirmar · [D-006]. | [Portal][web] en la línea integrada. El cierre de Sprint 7 reporta un despliegue. El estado del entorno y la autorización comercial requieren evidencia separada. | Según S1, portal desplegado y autenticado. Pendiente verificar la versión servida y el acceso de los actores previstos. |
| REQ-10 · S1 p. 10 | Fijar un presupuesto total y repartirlo automáticamente entre hospedaje, comida y entradas. | Simulación implementada. Alcance del reparto por categorías por confirmar · —. | [Optimizador Mobile][presupuesto] con demostración y ajuste remoto de actividades. El reparto original por categorías no se acredita con esa simulación. | Según S1, distribuir el total entre categorías. Pendiente decidir si el reajuste de actividades satisface el requisito o cubre una parte. |
| REQ-11 · S1 p. 10 | Alertar sobre cambios de precio y reajustar la agenda cuando existan ahorros por promociones. | Vigencia por confirmar · —. | [Simulación bajo demanda][presupuesto] integrada. No se localizaron alertas de precio ni reajustes disparados por promociones. | Según S1, alertar y reajustar ante esas condiciones. Pendientes las fuentes de precios y promociones y la regla de activación. |
| REQ-12 · S1 p. 10 | Generar misiones, acertijos y retos fotográficos geolocalizados en puntos turísticos. | Aislamiento local confirmado por [D-012]. Generación, retos fotográficos y política de POI pendientes. | [Misiones][misiones] locales con GPS puntual, proximidad y acertijo. La prueba física en un POI real sigue pendiente. | Según S1, retos ligados a puntos turísticos. Para el flujo actual, falta comprobar en campo las reglas de ubicación aprobadas. |
| REQ-13 · S1 p. 10 | Otorgar medallas y cupones al completar una misión. | Vigencia y reglas de entrega por confirmar · —. | [Finalización local][finalizacion] sin emisión de recompensas. | Según S1, otorgar la recompensa al completar. Pendientes elegibilidad, emisión y persistencia. |
| REQ-14 · S1 p. 10 | Permitir validar cupones QR en comercios afiliados. | La entrada QR turística está confirmada por [D-011]. El recorrido comercial y el contrato quedan por confirmar. | [Servicio de consulta][qr] integrado sin UI en la base. Validación y canje Backend versionados fuera de la línea integrada (750dc91). | Según S1, validar el cupón en comercios participantes. Para consulta y canje, faltan casos remotos autorizados y evidencia separada de consumo cuando corresponda. |
| REQ-15 · S1 p. 10 | Simular pagos con Stripe Test Mode sin transacciones reales. | Límite de modo prueba definido en S1 · [D-006] para secretos. | Checkout y [verificación][verificar-pago] integrados. La [guía][stripe-guia] atribuye al webhook un rechazo explícito de eventos reales que no aparece en el [handler][webhook]. | Según S1, simular el pago sin transacciones reales. Pendientes reconciliar esa discrepancia y acreditar el flujo en el entorno de prueba. |
| REQ-16 · S1 p. 10 | Superar pruebas unitarias, de navegación y de carga de datos locales en Supabase antes de cada cierre. | Aplicación del criterio al próximo cierre por confirmar · —. | [Harness Mobile][harness] y [evidencia histórica][estado]. El PASS de una suite local no acredita la carga de datos ni los otros frentes. | Según S1, superar las tres comprobaciones. Registrar SHA, entorno, escenario y resultado para el incremento. |
| REQ-17 · S1 p. 10 | Poblar la base de prueba con al menos 15 lugares y comercios reales de la Comarca Lagunera. | Vigencia y catálogo por confirmar · —. | Hay datos de demostración en Mobile y un archivo seed en una referencia Backend (a4331f3). No se acredita la carga de 15 registros reales con esas fuentes. | Según S1, al menos 15 registros reales. Pendientes catálogo autorizado y evidencia de carga en el entorno objetivo. |
| REQ-18 · S1 p. 10 | Contar con avisos de privacidad conformes a la LFPDPPP para datos personales e itinerarios. | Aviso y alcance de revisión pendientes · [D-006] trata secretos. | No se localizó un aviso versionado en la base integrada. [D-005] permite mantener material académico fuera del repositorio. | Según S1, contar con el aviso aplicable. Pendientes la fuente aprobada, su disponibilidad y la evidencia de revisión. |
| REQ-19 · S1 p. 11 | Generar un APK Flutter funcional para instalar y probar en teléfonos. | Android y entregable APK confirmados por [D-002] y [D-003]. | [Guía de APK debug][apk] y compilaciones históricas documentadas. Identidad Android definitiva y firma de distribución pendientes. | Según S1, instalar y ejecutar en un teléfono. Identificar el APK de entrega y acreditar el arranque y los recorridos acordados. |

## 6. Evolución y preguntas abiertas

La dirección original combina planificación asistida por IA, reajuste del gasto, exploración cultural y colaboración con comercios locales. Contempla caché de itinerarios, rutas, recompensas, operación B2B, cupones y pagos de prueba. La persistencia de misiones y la política de POI surgieron como pendientes técnicos posteriores. La inclusión de estas capacidades en una fuente histórica no fija prioridad ni fecha de entrega.

- **Para José y el equipo.** ¿Cuál es el objetivo vigente del MVP y dónde se consulta el backlog ordenado? ¿Qué requisitos de S1 se aceptarán en la próxima entrega, con qué evidencia y cuáles se difieren?
- **Para Cardiel.** ¿Qué versión y contrato rigen generación, JSON y presupuesto? ¿Qué formato QR, zona horaria, reglas de autorización y operaciones se comprobarán? ¿Qué falta definir para persistir misiones y cargar el catálogo real?
- **Para Saúl, Paola y José.** ¿Cuáles son los recorridos Mobile de la entrega y qué condiciones deben cumplirse para aprobar la UI QR y la proximidad en un POI? ¿Qué capacidades requieren solo una demostración local?
- **Para Salma y Cardiel.** ¿Qué operaciones están habilitadas para cada comercio y cómo se verificará su aislamiento? ¿Qué versión Web y qué entorno de pagos respaldan la próxima demostración?
- **Para José y el equipo.** ¿Dónde se conserva la versión aprobada del aviso de privacidad y qué APK se utilizará para la aceptación?

### Fuentes académicas externas

- *Evidencia de Propuesta de Proyecto*, 18 de septiembre de 2026, pp. 2–6. Problema, objetivos, historias y planificación original.
- *Cierre de Sprint 1*, 25 de septiembre de 2026, versión 1.0, pp. 4–14. Aprobaciones, alcance, actores, REQ-1 a REQ-19, reglas de negocio e interfaces.
- *Cierre de Sprint 7*, pp. 5–8 y 10. Resultados reportados por los frentes y límites de la validación.

Los documentos académicos completos se conservan fuera de Git conforme a [D-005]. El repositorio contiene los resúmenes técnicos y las referencias necesarias para orientar el desarrollo.

[estado]: development/current-state.md
[arquitectura]: development/architecture.md
[mobile]: ../Mobile/README.md
[web]: ../Web/README.md
[stripe-guia]: ../Web/GUIA_STRIPE_VERCEL.md
[harness]: ../scripts/README.md
[apk]: ../Mobile/README.md#apk-debug-para-instalar-en-android
[itinerarios]: ../Mobile/lib/services/itinerary_service.dart
[modelo-itinerario]: ../Mobile/lib/models/user_itinerary.dart
[mapa]: ../Mobile/lib/controllers/itinerary_map_controller.dart
[auth]: ../Mobile/lib/services/supabase_auth_service.dart
[registro]: ../Mobile/lib/views/sign_up_view.dart
[presupuesto]: ../Mobile/lib/services/budget_optimizer_service.dart
[misiones]: ../Mobile/lib/controllers/mission_controller.dart
[finalizacion]: ../Mobile/lib/views/mission_completed_view.dart
[qr]: ../Mobile/lib/services/coupon_qr_service.dart
[perfil-web]: ../Web/app/dashboard/perfil/page.js
[cupones-web]: ../Web/app/dashboard/cupones/page.js
[verificar-pago]: ../Web/app/api/checkout/verify/route.js
[webhook]: ../Web/app/api/stripe/webhook/route.js
[D-002]: development/decisions.md#d-002--plataforma-objetivo-actual
[D-003]: development/decisions.md#d-003--entregable-android
[D-005]: development/decisions.md#d-005--alcance-del-repositorio-de-desarrollo
[D-006]: development/decisions.md#d-006--manejo-de-secretos
[D-010]: development/decisions.md#d-010--versión-compatible-de-mapbox-para-mobile
[D-011]: development/decisions.md#d-011--métodos-de-entrada-qr-para-turistas
[D-012]: development/decisions.md#d-012--aislamiento-local-del-progreso-entre-sesiones
