# VIEX Mobile

Aplicación Flutter para viajeros, orientada a Android. Para preparar Windows, Flutter y el SDK, consulta la [guía de instalación](../docs/development/setup-windows.md).

## Alcance de la línea integrada

El corte del 9 de noviembre de 2026 toma como referencia `main` en `06e245a`. La línea integrada incluye inicio de sesión por correo y perfil propio, consulta de itinerarios, simulación de presupuesto y mapa, misiones locales, GPS puntual y la base técnica de consulta QR.

El catálogo de experiencias, el presupuesto de ejemplo y las misiones de demostración usan datos locales. La consulta de itinerarios propios y la simulación remota requieren una cuenta autorizada. Incluso en modo demostración, el arranque de la aplicación requiere configuración pública de Mapbox.

El [PR #27](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/27) integró el ajuste de adquisición con permiso aproximado en `6627f73`. La interfaz QR sigue en `a1478c2`, fuera de `main`. Permanecen pendientes su integración, la comprobación remota de QR, la persistencia de misiones y la validación de proximidad en un punto turístico real con coordenadas y radio aprobados. El [estado técnico](../docs/development/current-state.md) conserva las verificaciones por versión.

## Estructura

```text
Mobile/lib/
├── models/
├── views/
├── controllers/
├── services/
└── main.dart
```

Conservamos la [arquitectura académica](../docs/development/architecture.md). Los modelos representan datos, las vistas presentan el flujo, los controladores coordinan estado y los servicios encapsulan el acceso a fuentes externas. `main.dart` conecta las dependencias y las rutas.

## Ejecución en Android

Abre PowerShell en `Mobile/`. Inicia un emulador desde Android Studio o conecta un dispositivo con depuración USB y autoriza la computadora. Usa el identificador Android de `flutter devices` en lugar de `<ID_ANDROID>`.

```powershell
flutter pub get
flutter devices
```

Sustituye los marcadores de los siguientes comandos únicamente en tu entorno local. El [punto de entrada](lib/main.dart) exige `ACCESS_TOKEN` antes de construir la aplicación.

### Demostración sin sesión

```powershell
flutter run -d "<ID_ANDROID>" "--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO_MAPBOX>"
```

En **Iniciar sesión**, selecciona **Ver demostración sin iniciar sesión**. Puedes explorar el contenido local sin credenciales de Supabase. El mapa utiliza el SDK de Mapbox y la cartografía requiere acceso a ese servicio.

### Inicio de sesión y servicios Supabase

```powershell
flutter run -d "<ID_ANDROID>" "--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO_MAPBOX>" "--dart-define=SUPABASE_URL=<URL_BASE_HTTPS>" "--dart-define=SUPABASE_PUBLISHABLE_KEY=<CLAVE_PUBLICA_SUPABASE>"
```

Para habilitar también el acceso nativo con Google en Android, añade opcionalmente el identificador público del cliente OAuth Web de Google Cloud:

```powershell
flutter run -d "<ID_ANDROID>" "--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO_MAPBOX>" "--dart-define=SUPABASE_URL=<URL_BASE_HTTPS>" "--dart-define=SUPABASE_PUBLISHABLE_KEY=<CLAVE_PUBLICA_SUPABASE>" "--dart-define=GOOGLE_WEB_CLIENT_ID=<CLIENT_ID_WEB_GOOGLE>"
```

La ausencia de `GOOGLE_WEB_CLIENT_ID` no bloquea el arranque ni el inicio de sesión por correo. Usa la URL base HTTPS del proyecto autorizado, sin rutas de API, parámetros ni fragmentos. La [configuración de Auth](lib/services/supabase_auth_config.dart) admite también la clave pública legacy `anon`. Para usarla, sustituye el argumento de clave publicable por `"--dart-define=SUPABASE_ANON_KEY=<CLAVE_PUBLICA_ANON>"`. Si se suministran ambas, tiene prioridad `SUPABASE_PUBLISHABLE_KEY`. Para habilitar el optimizador, el origen de la URL debe coincidir con el proyecto de su [servicio HTTP](lib/services/budget_optimizer_service.dart).

Inicia sesión desde la aplicación con una cuenta autorizada que tenga perfil propio. Si Auth acepta la cuenta pero falta el perfil, Flutter informa ese estado y ofrece un reintento. En la rama de registro, el SDK restaura la sesión local y la valida con Supabase antes de mostrar el perfil. Cerrar sesión elimina la sesión guardada. Las claves públicas de cliente y el token público de Mapbox pueden extraerse del APK. Mantén fuera del APK y de Git las contraseñas, el JWT de sesión, las claves `service_role` y cualquier otra credencial privada. [Decisión de restauración](../docs/development/decisions.md#d-013--restauración-local-de-la-sesión-auth)

## Módulos

| Módulo | Comportamiento implementado | Código de referencia |
| --- | --- | --- |
| Auth y perfil | Inicio de sesión por correo y contraseña, renovación y cierre de sesión. El perfil se busca por `usuarios.auth_id`. El formulario de registro sigue siendo un prototipo y la app no crea perfiles. | [Controlador](lib/controllers/auth_controller.dart), [servicio Auth](lib/services/supabase_auth_service.dart) |
| Navegación | `go_router` conecta bienvenida, acceso, inicio, exploración, presupuesto, mapa, GPS y misiones. Las rutas de misiones aplican las condiciones del controlador antes de abrir ubicación, acertijo o finalización. | [Router](lib/main.dart), [Inicio](lib/views/home_view.dart) |
| Itinerarios | Mis itinerarios consulta y selecciona los viajes del perfil propio. La rama de generación añade el alta de borradores, la solicitud al generador y la recuperación del resultado guardado. Presupuesto y Mapa reutilizan la selección compatible. | [Controlador](lib/controllers/itinerary_controller.dart), [servicio](lib/services/itinerary_service.dart), [modelo](lib/models/user_itinerary.dart) |
| Mapbox | Muestra las actividades del itinerario seleccionado y, cuando corresponde, su estado original, conservado o retirado en la propuesta. Una ubicación sin coordenadas de procedencia aceptada aparece en la lista sin marcador. El cliente integrado no aprueba coordenadas automáticamente. | [Controlador del mapa](lib/controllers/itinerary_map_controller.dart), [vista](lib/views/map_view.dart) |
| Presupuesto | La demostración calcula importes con actividades ficticias. Con sesión e itinerario compatible, el cliente solicita una simulación y muestra costo original, ajustado, ahorro y actividades. La propuesta puede descartarse y este flujo no ofrece guardado ni reajuste de transporte. | [Vista](lib/views/budget_view.dart), [controlador](lib/controllers/budget_controller.dart), [servicio](lib/services/budget_optimizer_service.dart) |
| Misiones | Catálogo local, verificación geográfica bajo demanda, acertijo y finalización condicionada. Las misiones de demostración sin configuración geográfica mantienen el acertijo bloqueado. El progreso vive en memoria y queda aislado por identidad según D-012. | [Modelo](lib/models/tourist_mission.dart), [controlador](lib/controllers/mission_controller.dart), [catálogo](lib/views/mission_list_view.dart) |
| GPS y proximidad | Lectura manual en primer plano. En Android, el permiso aproximado usa `LocationAccuracy.medium` y `forceLocationManager: false`. El permiso preciso conserva `high / true`. El servicio controla permisos, servicio desactivado, antigüedad, precisión y timeout. El verificador usa la distancia y la incertidumbre para decidir si puede desbloquear el acertijo. | [Controlador GPS](lib/controllers/gps_controller.dart), [servicio de ubicación](lib/services/device_location_service.dart), [verificador](lib/services/gps_mission_location_verifier.dart) |
| Consulta QR | Modelo, cliente HTTP autenticado, controlador de validación y coordinador de captura. Distingue `valido`, `invalido`, `expirado`, `inactivo` y `ya_utilizado` de errores técnicos. El coordinador entrega texto sin interpretarlo. No hay pantalla ni ruta QR en la línea integrada y el canje comercial queda fuera de Mobile. | [Modelo](lib/models/coupon_validation.dart), [servicio](lib/services/coupon_qr_service.dart), [controlador](lib/controllers/coupon_qr_controller.dart), [captura](lib/controllers/qr_capture_controller.dart) |

### Creación y recuperación de itinerarios

En la rama `feat/mobile-itinerary-generation`, **Mis itinerarios → Crear itinerario** permite revisar nombre, destino, fechas civiles, presupuesto en MXN e intereses. En modo invitado, la revisión sigue mostrando muestras locales. Con un perfil autenticado, el cliente inserta exclusivamente `usuario_id`, `nombre`, `destino`, `fecha_inicio`, `fecha_fin`, `presupuesto` y `preferencias` conforme a P03. Usa el ID interno de `public.usuarios` resuelto por la sesión, y PostgreSQL devuelve el UUID con estado inicial `planeado`. El cliente invoca `generar-itinerarios` con ese UUID y el access token del usuario. La app confirma el éxito al volver a leer la fila propia con estado `generado` y contenido compatible. La agenda, el costo estimado y el límite de presupuesto se leen del viaje confirmado. Simular el presupuesto sigue siendo una acción aparte. [Servicio](lib/services/itinerary_service.dart) · [Controlador](lib/controllers/itinerary_controller.dart)

**Abrir borrador** recupera un viaje `planeado` con su UUID. Para un viaje `generando`, la app ofrece consultar su estado. Si se pierde la respuesta de un INSERT, la app busca posibles coincidencias entre los viajes propios y deja la elección al usuario. El esquema carece de una clave de idempotencia para acreditar una coincidencia. Un timeout de generación tras 120 s de espera local no confirma que el servidor haya terminado. La app vuelve a leer el viaje y conserva la incertidumbre mientras falte evidencia. Al cambiar de cuenta se descartan los resultados locales pendientes. Reiniciar Android recupera el estado persistido al consultar la lista.

Un estado `generando` que persiste requiere revisión de Backend. El cliente carece de permisos de edición y no ofrece regeneración de viajes confirmados. Las propuestas de Gemini y sus costos son estimaciones. El mapa conserva la ubicación pendiente para actividades sin procedencia aprobada. El usuario confirmó una generación persistida con una cuenta de prueba. La recuperación tras reinicio y la revisión física de la nueva experiencia siguen pendientes.

### Mis viajes, agenda y simulación

**Mis viajes** abre la sección. Consulta los viajes al entrar con un perfil confirmado y ofrece **Crear itinerario** en la misma cabecera. Cuando solo hay un viaje, muestra su resumen automáticamente. Para una lista extensa, **Ver todos los viajes** abre un selector que no desplaza el resumen. La actualización conserva el UUID elegido si continúa en la respuesta. Ante un error conserva los datos de la cuenta actual y ofrece reintentar. Cerrar sesión elimina la selección. Tras reiniciar Android, la lista se recupera de Supabase y la selección anterior no se restaura.

El resumen usa el presupuesto guardado y el costo estimado original. Si existe un total válido en el JSON generado, se muestra ese valor. Si falta, se utiliza la suma solo cuando el detalle permite calcular un total completo. **Simular ajuste** abre el optimizador con el UUID seleccionado y separa su importe de la demostración. **Ver mapa** abre las actividades originales y conserva las reglas de procedencia de coordenadas. El mapa al que se accede desde la simulación puede mostrar la comparación temporal.

La agenda presenta un día a la vez. Los detalles muestran descripción, dirección sugerida y disponibilidad de ubicación a partir de los datos recibidos. Los bloques históricos legibles se conservan aunque falten costos o la numeración sea irregular. Cuando un día no corresponde inequívocamente a una fecha, la fecha se omite. Los viajes `planeado` y `generando` ofrecen recuperar el borrador o consultar el estado del mismo UUID. [Selección compartida](lib/controllers/itinerary_controller.dart) · [Agenda](lib/views/widgets/natural_travel.dart)

**Crear itinerario** sigue disponible después de consultar un borrador guardado. Durante una operación activa o mientras se reconcilia un INSERT incierto, **Continuar solicitud** abre su estado sin reenviar la escritura. Los registros históricos con un estado desconocido pueden mostrar su agenda legible. La simulación exige un estado `generado` y contenido compatible.

MAP-01 encuadra primero los marcadores admitidos. Si faltan y el destino identifica Torreón, Coahuila, usa la referencia urbana de [GeoNames](https://www.geonames.org/3981254/torreon.html) para la cámara. Otros destinos usan una vista regional. La referencia no se añade a las actividades. El flujo no calcula rutas ni geocodifica direcciones.

La consulta de itinerarios no pagina. El listado queda sujeto al límite de filas del servidor. Ante un primer HTTP 401 de la simulación, el controlador intenta renovar el token y reintenta una vez si obtiene uno vigente. Un segundo 401 se informa sin cerrar por sí solo una sesión que Auth aún considera válida.

El mapa compara la propuesta con la instantánea local del itinerario consultado. Una asociación ambigua o inconsistente deja las actividades en su estado original. La instantánea no acredita una revisión del servidor ni permite detectar cambios remotos que la respuesta no incluye. Consulta el [modelo de itinerario](lib/models/user_itinerary.dart) y el [controlador del mapa](lib/controllers/itinerary_map_controller.dart) para revisar cómo se interpreta el contenido generado.

### Catálogo comercial y mapa general

En `feat/mobile-itinerary-geocoding` (Fases 04, 04.1 y 04.2), **Inicio** prioriza la planificación inteligente (`Crear itinerario` / `Continuar solicitud` respetando `requiresCreationRecovery`), ejecuta una recuperación controlada de itinerarios propios al confirmar sesión (sin sobrescribir selecciones explícitas ni duplicar consultas con `Mis itinerarios`), compacta las misiones demostrativas sin contarlas como progreso real y muestra en **Descubre lugares** hasta tres establecimientos seleccionados de forma determinista por diversidad de categorías reconocidas, ubicación registrada/utilizable y completitud de datos (con desempate estable por nombre y UUID, sin eliminar homónimos con distinto UUID). La consulta comercial requiere sesión con perfil confirmado; el modo invitado conserva las experiencias etiquetadas como demostración y no consulta las tablas del catálogo.

**Explorar** presenta un catálogo unificado (**Establecimientos**) sobre el mismo estado en memoria, con búsqueda sin distinción de acentos por nombre, categoría, descripción y dirección pública, chips horizontales de categorías con iconografía comercial, filtro modal, limpieza de filtros, actualización manual y conmutador de ordenamiento **Alfabético** / **Por distancia**. La vista oculta la sección vacía de experiencias cuando el catálogo comercial está disponible y mantiene **Consultar cupón** como herramienta secundaria.

[El servicio](lib/services/commercial_catalog_service.dart) solicita únicamente columnas públicas de `comercios` (`id`, `nombre`, `categoria`, `descripcion`, `latitud`, `longitud` y `activo`) y `domicilios` confirmados (`id`, `comercio_id`, `codigo_postal`, `colonia`, `municipio`, `estado`, `calle`, `numero_exterior`, `latitud`, `longitud` y `ubicacion_confirmada`), sin consultar campos financieros ni el texto libre `comercios.direccion` (que puede incluir número interior copiado por B2B). Las consultas paginadas leen en lote los domicilios confirmados de cada página.

[La resolución de ubicación](lib/models/commercial_place.dart) prioriza el punto de un domicilio confirmado no ambiguo y, si no existe, considera el par numérico existente en `comercios`; dos puntos confirmados distintos dejan el comercio consultable sin marcador ni distancia. Para distinguir establecimientos con el mismo nombre y distinto UUID, la interfaz muestra su referencia de domicilio público (`address` o `municipality`) junto con la [iconografía comercial por categoría](lib/views/commercial_catalog_view.dart).

El [mapa general](lib/views/commercial_map_view.dart) y el [mapa de itinerarios](lib/views/map_view.dart) configuran la barra de escala de Mapbox en unidades métricas (`m`/`km`). El mapa comercial renderiza marcadores tipo gota por categoría con anclaje inferior (`IconAnchor.BOTTOM`), estado visual seleccionado, agrupación de puntos coincidentes con fichas independientes, panel inferior adaptativo, leyenda de diferenciación frente a puntos del mapa base y control flotante **Mi ubicación** bajo demanda con marcador circular diferenciado.

Tanto **Por distancia** / **Ordenar por mi ubicación** en Explorar como **Mi ubicación** en el mapa obtienen una lectura GPS puntual y exclusivamente en primer plano, sin seguimiento continuo ni en segundo plano. El ordenamiento por distancia ya no impone el antiguo límite de cinco resultados: aplica ampliación progresiva (`Ver más establecimientos`) y conserva al final los establecimientos sin coordenadas bajo la etiqueta `Sin ubicación disponible`. La presentación exige lecturas con menos de dos minutos de antigüedad y precisión informada de hasta 1 km (criterios de presentación, no reglas de llegada o desbloqueo); al caducar la lectura, la interfaz revierte visualmente al orden alfabético en Explorar, oculta la distancia en la ficha y retira el marcador de usuario en el mapa. Denegar el permiso conserva disponibles el catálogo y el mapa; la ubicación no se persiste ni se envía al servidor.

Tras la Fase 04.1 se realizó una validación física parcial en Android (comercios reales en Inicio y Explorar, marcadores por categoría en Mapbox y ordenamiento GPS con precisión informada de 32 m); la Fase 04.2 permanece pendiente de aceptación física completa en Android (escala métrica en dispositivo, interacción entre controles flotantes y compás nativo de Mapbox, pines, `Mi ubicación`, precarga de itinerarios y accesibilidad al 150 %). Como limitación conocida, el catálogo móvil filtra `comercios.activo = true`, lo cual **no acredita por sí mismo una afiliación comercial mensual vigente** conforme a [D-014](../docs/development/decisions.md#d-014--modelo-de-negocio-gratuidad-móvil-y-afiliación-comercial-b2b) y la auditoría SQL remota `C43–C49` registrada en [Estado actual](../docs/development/current-state.md). La elegibilidad comercial en servidor, la protección de campos financieros, la integridad de domicilios, el catálogo remoto de experiencias, las recompensas con proximidad GPS remota y la contextualización de Gemini permanecen fuera de esta fase.

## Verificación

Desde `Mobile/`, ejecuta las comprobaciones de desarrollo:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

El comando de compilación sin argumentos comprueba que se puede generar el APK. Para que arranque al instalarlo, usa uno de los perfiles de compilación de la sección siguiente. La versión de Mapbox permanece fijada en `2.26.0` según D-010. Las dependencias resueltas se consultan en [pubspec.lock](pubspec.lock).

Para ejecutar la verificación en una sola secuencia, desde la raíz del checkout, ejecuta el [harness de Mobile](../scripts/README.md). Informa del entorno y ejecuta resolución de dependencias, análisis, pruebas y compilación debug. La ejecución interactiva se verifica aparte.

```powershell
.\scripts\verify-mobile.ps1
```

### APK debug para instalar en Android

Desde `Mobile/`, sustituye los marcadores localmente con la misma configuración pública de los perfiles de ejecución. Los valores se incorporan al APK durante la compilación. Si se omite `ACCESS_TOKEN`, el punto de entrada detiene el arranque.

**Demostración sin sesión**

```powershell
flutter build apk --debug "--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO_MAPBOX>"
```

**Inicio de sesión y servicios Supabase**

```powershell
flutter build apk --debug "--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO_MAPBOX>" "--dart-define=SUPABASE_URL=<URL_BASE_HTTPS>" "--dart-define=SUPABASE_PUBLISHABLE_KEY=<CLAVE_PUBLICA_SUPABASE>" "--dart-define=GOOGLE_WEB_CLIENT_ID=<CLIENT_ID_WEB_GOOGLE>"
```

El parámetro `GOOGLE_WEB_CLIENT_ID` es opcional si solo se probará correo y contraseña. Si el proyecto usa una clave pública legacy, reemplaza el argumento de clave publicable por `"--dart-define=SUPABASE_ANON_KEY=<CLAVE_PUBLICA_ANON>"`. La cuenta inicia sesión desde la aplicación después de instalarla.

Ambos comandos generan `build/app/outputs/flutter-apk/app-debug.apk` y una compilación posterior puede sobrescribir ese archivo. Es un APK de desarrollo con firma debug. La identidad y la firma de distribución siguen pendientes.

### Comprobaciones manuales en Android

- Abre la demostración y revisa navegación, cálculo de presupuesto local y cartografía. Comprueba que una misión sin configuración geográfica mantenga bloqueado su acertijo.
- Con una cuenta autorizada, revisa el perfil, pulsa **Consultar mis itinerarios**, selecciona un itinerario compatible, simula y abre **Ver itinerario en Mapa VIEX**. Si el itinerario de Torreón, Coahuila carece de coordenadas aceptadas, comprueba la referencia urbana, la lista de actividades y la ausencia de marcadores. Revisa que descartar la simulación o editar el presupuesto devuelva las actividades a su estado original. Al cambiar de cuenta o cerrar sesión, comprueba que la selección y los resultados de la sesión anterior se retiren. Registra por separado la evidencia remota, la visual en Android y los resultados de pruebas con dobles.
- Para aislar la lectura de ubicación, ejecuta la [sonda GPS](test/manual/gps_android_probe.dart) desde `Mobile/`. Comprueba permisos, lectura puntual y presentación de precisión y fecha. Registra si se utilizó un emulador o un teléfono físico, sin publicar coordenadas personales. La sonda no inicia Mapbox ni Supabase y no valida el flujo de una misión.

```powershell
flutter run -d "<ID_ANDROID>" -t test/manual/gps_android_probe.dart
```

### Evidencia histórica

- El 9 de octubre de 2026 se verificaron cartografía y marcadores técnicos A/B en un emulador Android 16 / API 36. Esos puntos se retiraron posteriormente.
- Durante Sprint 5, Saúl reportó una simulación autenticada en Android de $610 a $360 MXN con presupuesto de $500 MXN. Para ese itinerario se reportaron siete actividades y cero pares de coordenadas verificados. Esa ejecución acredita el caso reportado, con su cuenta e itinerario, y deja la visualización actual del mapa como comprobación separada.
- El 5 de noviembre de 2026 se registraron análisis sin incidencias y 773 pruebas aprobadas para S7-02A.
- Para `e3e48e0`, el [PR #27](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/27) reportó análisis PASS y 775/775 pruebas aprobadas.
- En un Galaxy S22 con Android 16, la comparación física del PR #27 reportó tres timeouts con la configuración anterior y tres lecturas aceptadas con la nueva, bajo permiso aproximado. Siguen pendientes la comprobación de cancelación nativa durante la inicialización del proveedor fusionado y la prueba de proximidad en un POI aprobado.

El [estado técnico](../docs/development/current-state.md#evidencia-de-ejecución-histórica) separa resultados automatizados, pruebas físicas y comprobaciones remotas.
