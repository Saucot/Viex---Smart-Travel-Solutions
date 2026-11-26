# Arquitectura de VIEX Mobile

Consulta la [arquitectura del sistema](system-architecture.md) para conocer las relaciones entre Mobile, Web y los servicios de VIEX.

## Organización del repositorio

```text
<repo-root>/
├── Mobile/
├── Web/
├── docs/
└── scripts/
```

`<repo-root>` representa la raíz del checkout. `Mobile/` contiene la aplicación Flutter para Android, `Web/` el código del portal B2B, `docs/` la documentación técnica y `scripts/` las herramientas de desarrollo. Este documento describe el frontend Flutter y sus límites con los servicios que consume.

## Estructura académica de Mobile

```text
Mobile/lib/
├── models/
├── views/
├── controllers/
├── services/
└── main.dart
```

Conservamos esta organización según D-001. Las carpetas describen responsabilidades técnicas dentro del módulo. Cualquier reorganización de las capas requiere justificar el problema, explicar las consecuencias y obtener aprobación del equipo.

| Ubicación | Responsabilidad actual | Ejemplos |
| --- | --- | --- |
| `models/` | Representa y valida los datos que utilizan los flujos, incluidos contratos JSON, datos de demostración y resultados de una operación. | [Itinerario](../../Mobile/lib/models/user_itinerary.dart), [simulación](../../Mobile/lib/models/budget_simulation.dart), [misión](../../Mobile/lib/models/tourist_mission.dart), [resultado QR](../../Mobile/lib/models/coupon_validation.dart) |
| `views/` | Construye las pantallas y sus widgets, recibe acciones y presenta estados de los controladores. | [Presupuesto](../../Mobile/lib/views/budget_view.dart), [ubicación de misión](../../Mobile/lib/views/mission_location_view.dart), [mapa](../../Mobile/lib/views/map_view.dart) |
| `controllers/` | Coordina las acciones, el estado de sesión, selección y progreso, y descarta resultados que ya no corresponden al contexto activo. | [Auth](../../Mobile/lib/controllers/auth_controller.dart), [presupuesto](../../Mobile/lib/controllers/budget_controller.dart), [misiones](../../Mobile/lib/controllers/mission_controller.dart) |
| `services/` | Encapsula operaciones de Supabase Auth, lecturas de datos, solicitudes HTTP, acceso al dispositivo y verificación de proximidad. | [Auth](../../Mobile/lib/services/supabase_auth_service.dart), [itinerarios](../../Mobile/lib/services/itinerary_service.dart), [GPS](../../Mobile/lib/services/device_location_service.dart), [proximidad](../../Mobile/lib/services/gps_mission_location_verifier.dart) |
| `main.dart` | Lee la configuración pública, inicializa Mapbox y Auth, crea y comparte dependencias y registra las rutas de `go_router`. | [Composición y navegación](../../Mobile/lib/main.dart) |

## Flujos funcionales

### Sesión, perfil e itinerarios

El controlador de Auth coordina el login por correo y contraseña y obtiene el perfil propio mediante `usuarios.auth_id`. La lectura de itinerarios filtra `itinerarios.usuario_id` con el ID interno de ese perfil. El ID de Auth identifica la sesión y el ID del perfil se usa para la relación de propiedad del itinerario. El cliente usa una sesión autorizada y el acceso remoto depende de los permisos del proyecto.

En `feat/mobile-user-registration`, el registro usa Supabase Auth y la creación de perfil depende del trigger del proyecto. Con una sesión válida, Flutter carga el perfil y vuelve a la sección desde la que se abrió el flujo, o a Inicio. Con usuario y sin sesión, muestra la confirmación de correo pendiente. [Servicio Auth](../../Mobile/lib/services/supabase_auth_service.dart)

Según [D-013](decisions.md#d-013--restauración-local-de-la-sesión-auth), Supabase Flutter guarda la sesión en el almacenamiento privado de la aplicación. Al arrancar, VIEX valida la sesión con el servidor mediante la renovación y luego carga el perfil propio. El arranque ofrece reintento ante un fallo recuperable y vuelve a ofrecer acceso cuando la sesión expira o es inválida. Cerrar sesión elimina la sesión local y los controladores limpian los datos de la cuenta. La demostración sigue disponible sin autenticación. Selección, simulación y progreso de misiones permanecen en memoria. [Configuración de Auth](../../Mobile/lib/services/supabase_auth_config.dart) · [Controlador de Auth](../../Mobile/lib/controllers/auth_controller.dart)

### Presupuesto y Mapbox

Presupuesto separa el cálculo de demostración de la simulación autenticada. La selección del itinerario propio alimenta al controlador de presupuesto, que solicita la simulación mediante su servicio HTTP. El controlador del mapa relaciona la simulación con las actividades del itinerario consultado y conserva los originales cuando la asociación es inconsistente. Descartar la propuesta permite volver a los estados originales, sin una operación de guardado.

La vista usa `MapWidget` y muestra anotaciones solo para coordenadas válidas con procedencia aceptada. El cliente integrado no aprueba coordenadas automáticamente. Cuando faltan, mantiene la lista de actividades y aplica la referencia de cámara según el destino. La referencia de cámara no se convierte en un marcador. Se mantiene `mapbox_maps_flutter` fijado en `2.26.0` según D-010. [Servicio de simulación](../../Mobile/lib/services/budget_optimizer_service.dart) · [Controlador del mapa](../../Mobile/lib/controllers/itinerary_map_controller.dart)

### Misiones y ubicación

Las vistas comparten el controlador de misiones. El flujo va de selección a verificación geográfica, acertijo y finalización. El router protege los pasos que requieren verificación satisfactoria o respuesta correcta. La consulta GPS ocurre por solicitud explícita, en primer plano. El verificador comprueba la calidad de la lectura y compara distancia, precisión horizontal y radio configurado. Valida la lectura cuando la distancia más la precisión horizontal es menor o igual al radio. La clasifica fuera de rango cuando la distancia menos la precisión supera el radio, e incierta cuando el margen se cruza con el límite. Una misión sin configuración geográfica mantiene bloqueado el acertijo.

El progreso vive en memoria. D-012 establece que cerrar sesión o cambiar la identidad limpia selección y progreso e invalida consultas pendientes. La renovación válida de la misma cuenta conserva el estado. Se mantienen las demostraciones sin sesión y el progreso anónimo se descarta al iniciar sesión. La persistencia remota y la validación física en un punto turístico real siguen pendientes. [Controlador de misiones](../../Mobile/lib/controllers/mission_controller.dart) · [Verificador de proximidad](../../Mobile/lib/services/gps_mission_location_verifier.dart)

### Consulta QR

El servicio de consulta QR recibe un token de Auth y utiliza la configuración pública de Supabase. El controlador de validación separa estados del cupón de errores técnicos y descarta resultados de un contexto de sesión anterior. El coordinador de cámara administra capturas y entrega el texto QR sin interpretar. D-011 confirma ingreso manual y cámara como métodos de la futura interfaz integrada. En la línea revisada, los componentes aún no están conectados a una pantalla o ruta. La consulta es informativa y el canje comercial queda fuera de la aplicación turística. [Servicio QR](../../Mobile/lib/services/coupon_qr_service.dart) · [Controlador QR](../../Mobile/lib/controllers/coupon_qr_controller.dart) · [Coordinador de captura](../../Mobile/lib/controllers/qr_capture_controller.dart)

## Límites del cliente y documentación

Flutter utiliza el SDK de Mapbox para cartografía y el cliente de Supabase y HTTP para las operaciones descritas. La configuración pública se suministra al arrancar. Las credenciales privilegiadas y las claves privadas deben permanecer fuera del código cliente, del APK y del repositorio. La existencia de un servicio cliente no acredita el despliegue ni el funcionamiento de su contraparte remota.

- [Guía de Mobile](../../Mobile/README.md) para configuración, comandos y pruebas.
- [Preparación en Windows](setup-windows.md) para el entorno Android.
- [Estado de desarrollo](current-state.md) para evidencia fechada y pendientes.
- [Decisiones técnicas](decisions.md) para acuerdos, propuestas y límites.
- [Flujo Git](git-workflow.md) y [guía de contribución](../../CONTRIBUTING.md) para preparar y revisar cambios.
- [Herramientas de desarrollo](../../scripts/README.md) para la verificación local.

Una carpeta raíz nueva corresponde a trabajo existente que necesita versionarse y cuyo propósito está definido. Actualizamos esta guía cuando cambia una responsabilidad, una integración o una restricción arquitectónica respaldada por código o por una decisión del equipo.
