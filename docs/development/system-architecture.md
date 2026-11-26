# Arquitectura del sistema VIEX

VIEX ayuda a viajeros a planear experiencias en la Comarca Lagunera y contempla un portal para comercios afiliados. Esta vista describe cómo se relacionan sus componentes. El [producto y sus requisitos](../product.md) definen la línea base académica, la [arquitectura Mobile](architecture.md) explica las capas de Flutter y el [estado técnico](current-state.md) registra las verificaciones con fecha.

Corte de código en `main` **3ae1c12**. La evidencia de despliegue se trata por separado de la integración del código.

## Contexto del sistema

El **viajero** usa Flutter para explorar la demostración, acceder a planes propios, simular un presupuesto y participar en misiones. El **comercio afiliado** es el actor previsto del portal B2B. El código Web permite iniciar sesión y navegar el portal. El perfil y los cupones de demostración carecen de persistencia comercial. El equipo VIEX administra y verifica el proyecto según la definición del producto.

Supabase presta identidad y acceso a datos. Mapbox proporciona cartografía y Android suministra la ubicación puntual del teléfono. Gemini interviene en la generación de itinerarios desde el Backend versionado en rama. Stripe interviene en la simulación de pagos del servidor Web. Vercel es el alojamiento documentado para el portal. Su versión servida y la configuración de los servicios remotos quedan fuera de este corte.

### Leyenda de evidencia

| Marca | Significado |
| --- | --- |
| **I** | Código integrado en `main`. Una flecha puede acreditar el cliente o el handler disponible, aunque la otra parte se verifique por separado. |
| **R** | Artefacto versionado fuera de `main`. Se identifica su referencia en el texto. |
| **P** | Capacidad prevista o validación pendiente. Se explica en el texto cuando aún no hay una relación operativa que dibujar. |
| **O** | Operación remota verificada para una versión, un entorno y un escenario concretos. El [estado técnico](current-state.md#evidencia-de-ejecución-histórica) conserva las ejecuciones históricas reportadas. Los diagramas de este corte no asignan esta marca a ningún servicio. |

### Diagrama de contexto

```mermaid
flowchart LR
    traveler["Viajero"]
    merchant["Comercio afiliado"]
    viex["VIEX"]
    supabase["Supabase"]
    gemini["Gemini"]
    mapbox["Mapbox"]
    android["Ubicación de Android"]
    stripe["Stripe Test Mode"]

    traveler -->|"I · usa la app"| viex
    merchant -->|"I · portal integrado / P · afiliación y autorización por verificar"| viex
    viex -->|"I · sesión y datos"| supabase
    viex -.->|"R · generación desde Backend"| gemini
    viex -->|"I · cartografía"| mapbox
    viex -->|"I · ubicación puntual"| android
    viex -->|"I · pagos de prueba"| stripe
```

## Contenedores y límites de confianza

| Componente | Responsabilidad e interfaces |
| --- | --- |
| **App Flutter en Android** | Compone Auth, navegación, itinerarios, presupuesto, mapa y misiones. Usa el SDK de Supabase para Auth y la API de datos, HTTPS con token para la simulación, el SDK de Mapbox para cartografía y Geolocator para la lectura puntual. La selección del itinerario, la propuesta de presupuesto y el progreso de misiones se mantienen en memoria. La rama de registro añade restauración local de la sesión Auth según [D-013](decisions.md#d-013--restauración-local-de-la-sesión-auth). [Composición Mobile](../../Mobile/lib/main.dart) · [Configuración de sesión](../../Mobile/lib/services/supabase_auth_config.dart) |
| **Portal B2B y servidor Next.js** | El navegador inicia sesión en Supabase y llama a rutas del servidor Web. El servidor valida el token para checkout y verificación, y maneja el webhook de Stripe en una ruta separada. El dashboard y los formularios comerciales incluyen datos de demostración. [Guía Web](../../Web/README.md) · [Validación servidora de sesión](../../Web/lib/auth-server.js) |
| **Supabase Auth y PostgreSQL** | Auth emite y verifica sesiones. Los clientes acceden a PostgreSQL mediante la API de datos. Mobile consume perfiles e itinerarios. Los cambios de esquema y las políticas versionadas para esas tablas se consultan en las referencias Backend. |
| **Edge Functions de VIEX** | Las ramas de Backend contienen generación, optimización y operaciones QR. Las funciones inspeccionadas validan el token y comprueban propiedad o afiliación según la operación. El acceso privilegiado a datos ocurre desde la función. El árbol integrado carece de `supabase/`. |
| **Gemini, Mapbox, Android y Stripe** | La función de generación invoca Gemini del lado servidor. Flutter obtiene cartografía de Mapbox y ubicación de Android mediante interfaces separadas. Next.js usa la API de Stripe para sesiones de prueba y recibe sus eventos mediante webhook. |

Flutter, el APK y el navegador solo pueden incluir configuración pública destinada al cliente. Las operaciones autenticadas usan el token de la sesión activa. Las credenciales privadas de Gemini, el acceso privilegiado de Supabase y las claves de Stripe y del webhook deben permanecer en los servidores correspondientes, conforme a [D-006](decisions.md#d-006--manejo-de-secretos). La ubicación del teléfono se usa para la comprobación local de misiones. Las coordenadas mostradas en el itinerario provienen de sus datos.

### Diagrama de contenedores

Las flechas hacia PostgreSQL representan acceso mediante la API de datos de Supabase. El límite VIEX representa una agrupación lógica de componentes. Supabase administra la infraestructura de PostgreSQL. La configuración desplegada debe confirmar si Flutter y Web usan la misma instancia.

```mermaid
flowchart LR
    subgraph viex["VIEX · agrupación lógica"]
        mobile["App Flutter"]
        webClient["Portal B2B en navegador"]
        webServer["Servidor Next.js"]
        functions["Edge Functions de VIEX · R"]
        postgres[("PostgreSQL · gestionado por Supabase")]
    end
    auth["Supabase Auth"]
    gemini["Gemini"]
    mapbox["Mapbox"]
    android["Ubicación de Android"]
    stripe["Stripe Test Mode"]

    mobile -->|"I · login"| auth
    mobile -->|"I · lee perfil e itinerarios"| postgres
    mobile -->|"I · clientes de presupuesto y consulta QR"| functions
    mobile -->|"I · solicita cartografía"| mapbox
    mobile -->|"I · solicita ubicación puntual"| android
    webClient -->|"I · login"| auth
    webClient -->|"I · rutas de pago"| webServer
    webServer -->|"I · valida token"| auth
    webServer <-->|"I · pagos y webhook"| stripe
    webServer -->|"I · intenta guardar historial"| postgres
    functions -.->|"R · lee o escribe según operación"| postgres
    functions -.->|"R · genera itinerario"| gemini
```

## Identidad y propiedad de datos

- **Viajero e itinerario.** Supabase Auth identifica la cuenta. Mobile busca `usuarios.auth_id` con ese ID y usa el `usuarios.id` interno para filtrar `itinerarios.usuario_id`. El filtro expresa la consulta del cliente. La autorización efectiva depende de las políticas y permisos aplicados en el servidor. P03 versiona reglas de acceso y limita la escritura directa de itinerarios, pero su presencia en una rama no acredita el estado de RLS desplegado. [Perfil propio](../../Mobile/lib/services/supabase_auth_service.dart) · [Itinerarios propios](../../Mobile/lib/services/itinerary_service.dart) · [Backend P03](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/a4331f335f007ba38daa544ef27f362e33e96317)
- **Comercio y cupón.** En la referencia Backend QR, `comercios.auth_id` vincula la cuenta al comercio, `cupones.comercio_id` identifica al comercio propietario y cada canje se asocia a un cupón y un usuario. El canje comprueba comercio activo y propiedad del cupón. Esa lógica vive en la rama Backend. [Backend QR](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/750dc9130ac8b18b70ab22b058137b8276ab94d9)
- **Cuenta y pago.** La sesión de checkout se asocia al ID Auth del solicitante. La ruta de verificación coteja ese ID con la sesión de Stripe. Queda por acreditar cómo se traduce esa identidad a un comercio autorizado cuando se persiste un pago. [Checkout](../../Web/app/api/checkout/route.js) · [Verificación](../../Web/app/api/checkout/verify/route.js)

## Flujos principales

| Flujo | Estado y evidencia |
| --- | --- |
| **Sesión, perfil e itinerario propio** | **I.** Flutter autentica por correo, carga el perfil propio y consulta itinerarios compatibles. Conserva una demostración sin sesión. El formulario de registro no crea cuentas. La lectura remota requiere Auth, perfil y permisos del entorno. [Auth](../../Mobile/lib/services/supabase_auth_service.dart) · [Registro](../../Mobile/lib/views/sign_up_view.dart) · [Itinerarios](../../Mobile/lib/services/itinerary_service.dart) |
| **Generación de itinerarios con IA** | **R / P.** La función de a4331f3 recibe el ID de un itinerario existente, comprueba su propietario, solicita a Gemini un plan, valida el JSON y actualiza el registro. Flutter integrado consulta planes existentes. Quedan por confirmar el inicio de la generación desde el cliente, el contrato y la versión desplegada. [Código Backend de generación](https://github.com/Saucot/Viex---Smart-Travel-Solutions/blob/a4331f335f007ba38daa544ef27f362e33e96317/supabase/functions/generar-itinerarios/index.ts) |
| **Optimización presupuestaria** | **I / R.** La demostración calcula en local. Con sesión y un itinerario propio, Flutter solicita una simulación HTTP en el proyecto Supabase configurado para el optimizador. La propuesta ajusta actividades, excluye transporte y queda en memoria. La función está versionada en 4e1f6bf. Se reportó una ejecución Android con Supabase real durante Sprint 5 para un itinerario específico. [Cliente](../../Mobile/lib/services/budget_optimizer_service.dart) · [Backend](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/4e1f6bff26cf14c7860cdb570e106c40bb67e833) · [Evidencia histórica](current-state.md#evidencia-de-ejecución-histórica) |
| **Actividades en Mapbox** | **I.** El mapa combina el itinerario y, cuando corresponde a la misma selección, el resultado de la simulación. Dibuja marcadores para coordenadas con procedencia aceptada. En su ausencia conserva las actividades en la lista y usa una referencia de cámara cuando está disponible. La ampliación a rutas queda pendiente. [Controlador del mapa](../../Mobile/lib/controllers/itinerary_map_controller.dart) · [Vista del mapa](../../Mobile/lib/views/map_view.dart) |
| **Misiones y GPS** | **I / P.** La ubicación se solicita en primer plano. El verificador compara permiso, antigüedad, precisión horizontal y distancia antes de habilitar el acertijo. El PR #27 integró el ajuste de adquisición para permiso aproximado y conservó la configuración de permiso preciso. El progreso se aísla por sesión según D-012. Quedan pendientes el contrato de persistencia y la comprobación en un POI aprobado. [Servicio GPS](../../Mobile/lib/services/device_location_service.dart) · [Verificador](../../Mobile/lib/services/gps_mission_location_verifier.dart) · [D-012](decisions.md#d-012--aislamiento-local-del-progreso-entre-sesiones) |
| **Consulta turística de QR** | **I / R / P.** `main` incluye captura, controlador y cliente de consulta autenticada. El Backend QR está versionado fuera de `main` en 750dc91. La pantalla de cámara y entrada manual sigue pendiente de integración en a1478c2. La consulta devuelve el estado del cupón sin consumirlo. Falta verificar el contenido QR, el formato temporal y el flujo contra el servicio desplegado. [Cliente QR](../../Mobile/lib/services/coupon_qr_service.dart) · [UI en rama](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/a1478c21508fd72817625c2a4f9c7bc4ff5256d0) · [D-011](decisions.md#d-011--métodos-de-entrada-qr-para-turistas) |
| **Canje comercial de QR** | **R / P.** La función de rama valida comercio, cupón y usuario, e intenta registrar el canje. El esquema de rama impide repetirlo para el mismo par de cupón y usuario. El portal integrado carece de un recorrido conectado a esa operación. Falta acreditar contrato, autorización y consumo en el entorno acordado. [Backend de canje](https://github.com/Saucot/Viex---Smart-Travel-Solutions/blob/750dc9130ac8b18b70ab22b058137b8276ab94d9/supabase/functions/canjear-cupon-qr/index.ts) |
| **Checkout, verificación y webhook de Stripe** | **I / P.** Checkout valida sesión y crea un pago de prueba. Tras el retorno del navegador, la verificación consulta a Stripe y comprueba el propietario de la sesión. En paralelo al recorrido del navegador, el webhook verifica la firma del evento e intenta escribir el historial en Supabase. Quedan por acreditar la operación desplegada y el resultado de esa escritura. [Checkout](../../Web/app/api/checkout/route.js) · [Verificación](../../Web/app/api/checkout/verify/route.js) · [Webhook](../../Web/app/api/stripe/webhook/route.js) |

## Riesgos y límites de la evidencia

- **Autenticación y autorización comercial.** El middleware del dashboard comprueba la presencia de una cookie. El layout comprueba la sesión en el navegador y las rutas de pago verifican el token en el servidor. La autorización por comercio debe acreditarse para cada operación. [Middleware](../../Web/middleware.js) · [Layout](../../Web/app/dashboard/layout.js) · [Auth servidor](../../Web/lib/auth-server.js)
- **Backend y despliegue.** La generación y las reglas P03 (a4331f3), el optimizador (4e1f6bf) y el Backend QR (750dc91) están fuera de `main`. Un cliente integrado, una migración versionada o un reporte de despliegue requieren evidencia adicional para atribuir una versión o política a un entorno. [Integraciones y funcionalidades](current-state.md#integraciones-y-funcionalidades)
- **Misiones y GPS.** La política D-012 regula estado local. El contrato de persistencia, los datos del POI y la prueba en campo siguen pendientes. Una lectura puntual exitosa acredita adquisición bajo las condiciones del intento. La cancelación nativa durante la inicialización del proveedor fusionado requiere evidencia específica. [Pendientes de definir](current-state.md#pendientes-de-definir) · [Sonda GPS](../../Mobile/test/manual/gps_android_probe.dart)
- **Consulta y canje QR.** Una consulta válida informa sobre el cupón. El canje requiere una operación autorizada y un registro de consumo propios. La UI turística y las funciones versionadas en rama no acreditan la operación comercial desplegada. [Consulta QR en Mobile](architecture.md#consulta-qr) · [Backend QR](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/750dc9130ac8b18b70ab22b058137b8276ab94d9)
- **Identificadores y modo de Stripe.** Checkout asigna el ID Auth a `client_reference_id`. El webhook interpreta ese campo como `comercio_id` sin resolver la afiliación. Puede responder correctamente a nivel HTTP aunque falle la inserción. Además, el handler verifica la firma y carece de la comprobación explícita de `livemode` que describe la guía. Son diferencias observadas en código, sin una reproducción remota en este corte. [Checkout](../../Web/app/api/checkout/route.js) · [Webhook](../../Web/app/api/stripe/webhook/route.js) · [Guía Stripe](../../Web/GUIA_STRIPE_VERCEL.md)
