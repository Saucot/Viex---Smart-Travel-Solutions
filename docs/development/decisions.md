# Registro de decisiones técnicas de VIEX

## Propósito

Este documento registra decisiones técnicas confirmadas, propuestas todavía abiertas y temas que requieren una decisión para el desarrollo de VIEX. Su objetivo es evitar que una recomendación, una tecnología contemplada o una posibilidad futura se interpreten como un acuerdo ya adoptado.

No es un backlog, roadmap, cronograma, historial de sprint, minuta ni repositorio de requisitos. El estado verificable del proyecto se mantiene en [Estado actual](current-state.md) y su organización se describe en [Arquitectura](architecture.md).

## Cómo interpretar este registro

| Estado | Significado |
| --- | --- |
| **CONFIRMADA** | Existe evidencia explícita en la documentación vigente de que el criterio debe aplicarse. |
| **PROPUESTA** | Existe una alternativa documentada, pero todavía requiere aprobación formal. |
| **PENDIENTE** | El tema está identificado, pero no hay suficiente base para registrar una decisión. |

D-001 a D-010 conservan `Fecha de registro: 2026-10-08`. Las entradas nuevas indican su propia fecha de registro; no atribuimos retrospectivamente esa fecha a una aprobación cuya fecha histórica no esté acreditada.

Solo atribuimos una aprobación individual cuando existe confirmación explícita. D-011 y D-012 registran las decisiones de José Ángel Lira Hernández comunicadas por Saúl en el contexto de Sprint 7. D-013 a D-017 registran las decisiones confirmadas por el responsable del frente Mobile (Saúl Córdova de la Torre). Las tecnologías incluidas en el alcance general y las propuestas Backend de Cardiel no se consideran, por sí solas, decisiones detalladas aprobadas.

## Decisiones confirmadas

### D-001 — Estructura académica de Mobile

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** El proyecto académico exige una organización base específica para el código Flutter.

**Decisión:** Mobile debe conservar esta estructura:

```text
lib/
├── models/
├── views/
├── controllers/
├── services/
└── main.dart
```

**Consecuencias:** No debe sustituirse unilateralmente por otra organización. Un cambio requiere identificar un problema real, proponer una alternativa, explicar sus consecuencias y esperar aprobación. Las buenas prácticas pueden aplicarse dentro de las carpetas base sin alterar esta restricción.

### D-002 — Plataforma objetivo actual

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** La línea base de Mobile y el entorno de trabajo están orientados actualmente a Android.

**Decisión:** El esfuerzo actual de desarrollo móvil se enfoca en Android.

**Consecuencias:** Las verificaciones de plataforma pertinentes deben priorizar Android. Esta decisión describe el objetivo actual y no establece que Flutter nunca pueda utilizarse con otra plataforma.

### D-003 — Entregable Android

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** La documentación vigente identifica un APK como parte del entregable de Mobile.

**Decisión:** El entregable actual contempla un APK Android.

**Consecuencias:** Los cambios que afecten el empaquetado deberán verificarse para Android cuando corresponda. La identidad definitiva de la aplicación y la firma release siguen pendientes.

### D-004 — Herramientas principales de desarrollo

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** El proyecto cuenta con un entorno de referencia común para el desarrollo móvil.

**Decisión:** Visual Studio Code es el editor principal. Android Studio se utiliza principalmente para gestionar el SDK, el JDK, las herramientas y los emuladores Android.

**Consecuencias:** La documentación de preparación puede centrarse en ese flujo. Android Studio no está prohibido como editor y el entorno de desarrollo no constituye la arquitectura de ejecución del producto.

### D-005 — Alcance del repositorio de desarrollo

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** El código y la documentación técnica necesitan permanecer separados del material de gestión académica.

**Decisión:** El repositorio se utiliza para el desarrollo del software. La documentación académica completa, minutas, evidencias y materiales administrativos se mantienen fuera.

**Consecuencias:** Solo debe incorporarse documentación que ayude a construir, verificar, mantener o colaborar sobre el software. El material académico externo no debe duplicarse automáticamente en el repositorio.

### D-006 — Manejo de secretos

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** Una aplicación cliente y su APK no son lugares adecuados para custodiar secretos privados.

**Decisión:** Los secretos privados, credenciales y material privado de firma no deben incorporarse al repositorio ni incrustarse en Flutter o el APK. Debe distinguirse entre configuración pública permitida para el cliente y secretos que deban permanecer del lado servidor.

**Consecuencias:** Cada contribución debe revisarse para evitar exposición de secretos. El mecanismo futuro para gestionarlos del lado servidor permanece pendiente de definir; esta decisión no implica que ya exista una solución implementada.

### D-007 — Control de cambios de la línea base técnica

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** Actualizar herramientas o dependencias puede afectar compatibilidad, compilación y trabajo compartido.

**Decisión:** Flutter, Dart, Gradle, Android SDK, NDK y las dependencias no deben actualizarse únicamente porque exista una versión nueva. Primero debe existir una necesidad técnica y revisarse el impacto y la compatibilidad.

**Consecuencias:** Las versiones actuales son una línea base, no valores permanentemente inmutables. Cualquier actualización debe estar justificada y verificarse de acuerdo con su alcance.

### D-008 — Repositorio remoto oficial

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** VIEX cuenta con un repositorio remoto oficial configurado en GitHub. La fecha indicada registra esta actualización y no pretende establecer cuándo fue tomada históricamente la decisión.

**Decisión:** El repositorio remoto oficial utiliza el nombre elegido y descriptivo `Viex - Smart Travel Solutions`, el slug técnico `Viex---Smart-Travel-Solutions` y la URL oficial `https://github.com/Saucot/Viex---Smart-Travel-Solutions.git`.

**Consecuencias:** La URL puede utilizarse para clonar y configurar el remoto del proyecto. Esta decisión no establece la visibilidad del repositorio. La política de ramas se registra por separado en D-009.

### D-009 — Flujo Git colaborativo

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** VIEX necesita un flujo común que mantenga `main` como línea integrada, permita aislar tareas, facilite la revisión y evite ramas personales permanentes.

**Decisión:**

- `main` es la rama integrada.
- No se realiza desarrollo ordinario directamente sobre `main`.
- Cada cambio se prepara en una rama temporal.
- No existen ramas personales permanentes.
- Las ramas temporales deben utilizar obligatoriamente uno de estos prefijos: `feature/`, `fix/`, `docs/`, `test/` o `chore/`.
- El sufijo de la rama debe describir brevemente la tarea o el cambio.
- La rama representa una unidad de trabajo, no a la persona que la realiza.
- Todo cambio destinado a `main` debe integrarse mediante Pull Request.
- Cada Pull Request hacia `main` requiere al menos una aprobación de otro integrante.
- Después del merge y de comprobar que no existe trabajo pendiente, la rama temporal debe eliminarse.

**Consecuencias:** Una persona utilizará múltiples ramas durante el proyecto y varias personas podrán colaborar sobre una misma tarea cuando sea necesario. Ningún componente pertenece a una persona mediante una rama. `main` contiene trabajo ya integrado y no se mantienen ramas individuales durante todo el proyecto.

D-009 sustituye íntegramente la propuesta P-001. La convención de mensajes de commit permanece como recomendación o propuesta independiente y no queda confirmada por esta decisión.

### D-010 — Versión compatible de Mapbox para Mobile

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-10-08

**Contexto:** `mapbox_maps_flutter` 3.0.0 fue evaluado con AGP 9.1.0, Gradle 9.3.1 y `android.builtInKotlin=false`. La compilación Android falló porque el plugin intentó utilizar el bloque `kotlin {}` sin aplicar `kotlin-android`. La versión 2.26.0 compiló y su integración base fue verificada manualmente en Android.

**Decisión:** Para el entorno actual de VIEX, `mapbox_maps_flutter` se fija temporalmente y sin operador de rango en la versión 2.26.0. No se modificarán AGP, Gradle o Kotlin únicamente para adoptar Mapbox 3.

**Consecuencias:** Esta selección no declara 2.26.0 como versión permanente. Cualquier actualización futura de Mapbox, Flutter, AGP o Kotlin requiere una nueva verificación de compatibilidad, compilación y ejecución Android. Las advertencias observadas relacionadas con Kotlin clásico y componentes Android de Mapbox deben reevaluarse durante esa revisión.

### D-011 — Métodos de entrada QR para turistas

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-11-05

**Contexto:** José confirmó dos métodos de entrada para la interfaz QR del Sprint 7: código manual y cámara. Registramos la confirmación comunicada por Saúl; no fijamos una fecha histórica de aprobación distinta de la evidencia disponible.

**Decisión:** Admitiremos ingreso manual de código y escaneo por cámara en la futura interfaz turística.

**Consecuencias:** Paola prepara el diseño UI/UX y Saúl realizará la integración Flutter, reutilizando servicio y controlador. El coordinador actual entrega texto intacto; no interpretamos enlaces, JSON o prefijos sin contrato de Cardiel. Los [PR #18](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/18), [#19](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/19), [#20](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/20) y [#21](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/21) incorporaron la base técnica, pero no una interfaz operativa. Esta decisión no confirma el contenido exacto del QR, un despliegue Backend, una validación remota satisfactoria ni el canje comercial desde la app turística.

### D-012 — Aislamiento local del progreso entre sesiones

**Estado:** CONFIRMADA

**Fecha de registro:** 2026-11-05

**Contexto:** José confirmó la política de sesiones el 2026-11-05, según lo comunicado por Saúl. Las pruebas con Auth y GPS simulados habían reproducido progreso y respuestas pendientes de una identidad anterior.

**Decisión:**

- Limpiamos selección, progreso y resultados al cerrar sesión o cambiar de usuario.
- Invalidamos sincrónicamente las operaciones pendientes para impedir que respuestas anteriores modifiquen el contexto actual.
- Conservamos el progreso ante una renovación válida de la sesión del mismo usuario.
- Mantenemos disponibles las demostraciones sin autenticación.
- El progreso anónimo no se transfiere automáticamente al iniciar sesión.
- La persistencia y restauración desde Supabase quedan pendientes del contrato Backend de Cardiel.

**Consecuencias:** Saúl implementó el aislamiento local en S7-02A, integrado mediante [PR #22](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/22), merge `b59eeae`. `MissionController` observa `AuthUser.id`, reutiliza la limpieza/cancelación y libera su listener; no utiliza el ID del perfil ni el JWT como identidad. Las 773 pruebas locales reportadas, incluidas 30 nuevas, no validan persistencia remota, políticas RLS ni una visita física. Esta decisión no aprueba un esquema, una API o un despliegue de persistencia y no completa S7-02.

### D-013 — Restauración local de la sesión Auth

**Estado:** CONFIRMADA POR EL RESPONSABLE DEL FRENTE MOBILE

**Fecha de registro:** 2026-11-25

**Decisión:** El usuario autorizó sustituir la política de sesión exclusivamente en memoria. Supabase Flutter conserva la sesión con su almacenamiento oficial en las preferencias privadas de Android. En cada arranque con credenciales guardadas, la app exige una renovación válida y el perfil propio antes de habilitar el contexto autenticado. Un error temporal permite reintentar. El cierre de sesión espera el borrado local.

**Protección:** Android excluye el archivo de preferencias usado por el SDK de las copias de seguridad y de la transferencia entre dispositivos. Se conserva el aislamiento de Android. El almacenamiento oficial de esta versión no cifra individualmente los tokens. No se guardan contraseñas ni se registran tokens en logs. La configuración pública del cliente sigue regida por D-006. [Configuración de Auth](../../Mobile/lib/services/supabase_auth_config.dart) · [Reglas de extracción Android](../../Mobile/android/app/src/main/res/xml/viex_data_extraction_rules.xml)

**Alcance:** Esta decisión cubre la sesión Auth. El progreso, la selección y las simulaciones siguen sujetos al aislamiento de [D-012](#d-012--aislamiento-local-del-progreso-entre-sesiones). La política del correo se configura por entorno. Confirm email se desactivó temporalmente para pruebas académicas y la confirmación automática de ese entorno no acredita la propiedad del correo.

### D-014 — Modelo de negocio, gratuidad móvil y afiliación comercial B2B

**Estado:** CONFIRMADA POR EL RESPONSABLE DEL FRENTE MOBILE

**Fecha de registro:** 2026-11-29

**Contexto:** Antes de integrar experiencias, recompensas y contextualización de itinerarios, el responsable de Flutter confirmó el modelo comercial y de monetización vigente para VIEX.

**Decisión:**

- El alcance geográfico inicial de VIEX es la Comarca Lagunera.
- La aplicación móvil es completamente gratuita para los turistas.
- La monetización se realiza exclusivamente mediante afiliaciones comerciales mensuales contratadas por los comercios desde el portal B2B.
- La renovación de la afiliación se realiza mediante pago manual desde el portal B2B, sin cobros recurrentes automáticos.
- Stripe se utiliza exclusivamente en el portal B2B.
- VIEX no procesa pagos turísticos, compras internas, suscripciones de turista ni reservas pagadas desde Flutter.
- Solo los comercios con afiliación mensual vigente deben aparecer como contenido comercial de VIEX.

**Consecuencias:** Flutter no implementa pasarelas de pago ni lógica financiera o de facturación. La elegibilidad comercial debe resolverse y aplicarse desde el contrato de Backend/Supabase; el filtro actual `comercios.activo = true` del cliente móvil no acredita por sí mismo una afiliación mensual vigente (ver auditoría SQL C43–C49 en [Estado actual](current-state.md)).

### D-015 — Gestión comercial, experiencias turísticas y regla de no invención

**Estado:** CONFIRMADA POR EL RESPONSABLE DEL FRENTE MOBILE

**Fecha de registro:** 2026-11-29

**Contexto:** Es necesario delimitar las responsabilidades de contenido de cada comercio afiliado y separar los comercios afiliados de las experiencias comerciales y los lugares externos.

**Decisión:**

- Cada comercio afiliado administra su información, domicilio y experiencia turística desde el portal B2B.
- Los comercios pueden publicar experiencias turísticas sin necesidad de ofrecer cupones.
- No se deben inventar establecimientos, experiencias, coordenadas ni recompensas en el cliente móvil ni en la generación de contenido.

**Consecuencias:** Las experiencias comerciales se presentan en Flutter como contenido turístico informativo, sin cobros ni procesamiento de pagos. Mientras no exista contrato Backend ni gestión B2B de experiencias (no se identificó tabla de experiencias en C43–C49 ni módulo en `origin/main:Web/`), las experiencias estáticas permanecen confinadas al modo de demostración sin autenticación.

### D-016 — Cupones opcionales, acertijos comerciales, proximidad GPS y canje por token individual

**Estado:** CONFIRMADA POR EL RESPONSABLE DEL FRENTE MOBILE

**Fecha de registro:** 2026-11-29

**Contexto:** La auditoría de `origin/main:Web/` y la auditoría SQL C43–C49 mostraron diferencias entre el flujo de consulta QR inicialmente explorado (`validar-cupon-qr`) y el modelo comercial de recompensas individuales con token por turista. Esta decisión fija el flujo de producto sin eliminar el historial de [D-011](#d-011--métodos-de-entrada-qr-para-turistas).

**Decisión:**

- Los cupones son opcionales para cada comercio afiliado.
- Los acertijos asociados a cupones también son opcionales.
- Cada comercio redacta sus propios acertijos y define las respuestas correctas.
- La proximidad GPS es obligatoria para obtener un cupón o para desbloquear su acertijo.
- Si un cupón requiere acertijo, el turista debe resolverlo correctamente antes de obtener el cupón.
- Al obtener un cupón, el turista recibe un token individual y lo presenta al comercio.
- El comercio valida y registra el canje.

**Consecuencias:**

- La política de `obtener_cupon` que admite acertijos opcionales coincide con las reglas de negocio vigentes.
- Sin embargo, la integración móvil completa requiere resolver en Backend la acreditación remota de proximidad GPS (no acreditada por las RPC inspeccionadas en C43–C49), los parámetros de radio/precisión/caducidad GPS, la protección de respuestas de acertijos y el tratamiento de cupones ya obtenidos cuando vence una afiliación.
- **Relación con D-011:** D-011 permanece registrada como decisión histórica de Sprint 7 sobre métodos de entrada manual y por cámara en la interfaz turística existente (`/cupones/consultar`, hoy secundaria). Bajo D-016, el canje oficial corresponde al comercio sobre el token individual presentado por el turista; el rol definitivo de la pantalla turística de consulta QR (`validar-cupon-qr`) queda sujeto a coordinación con Backend.

### D-017 — Generación de itinerarios con Gemini y alcance del presupuesto

**Estado:** CONFIRMADA POR EL RESPONSABLE DEL FRENTE MOBILE

**Fecha de registro:** 2026-11-29

**Contexto:** La generación actual con Gemini (`origin/fix/sprint10-gemini-reintentos`) produce actividades en texto libre sin consultar el catálogo afiliado ni vincular coordenadas verificadas, y se requiere fijar qué conceptos cubre el presupuesto turístico mostrado al usuario.

**Decisión:**

- Gemini debe generar itinerarios utilizando comercios afiliados vigentes y experiencias publicadas, sin inventar establecimientos, experiencias, coordenadas ni recompensas.
- El presupuesto turístico comprende consumo, alimentación, entradas y experiencias.
- No se contempla transporte dentro del presupuesto.
- Los importes mostrados en itinerarios y simulaciones representan estimaciones externas del viajero; no constituyen saldos, pagos ni transacciones procesadas por VIEX.

**Consecuencias:** Requiere actualizar el contrato de Backend de `generar-itinerarios` para contextualizar a Gemini con el catálogo elegible y devolver identificadores y ubicaciones verificadas desde el servidor. Flutter mantiene sus estimaciones de presupuesto y simulación de ajuste sin incluir transporte ni pagos.

## Propuestas vigentes

La convención de mensajes de commit continúa como recomendación, no como decisión confirmada. D-009 mantiene la política de ramas y revisión.

Separamos las propuestas técnicas del Backend de las decisiones confirmadas: los artefactos QR y de misiones publicados por Cardiel en ramas separadas (`origin/fix/qr-contract-errors`, `origin/feature/sprint7-backend-misiones`) y las RPC observadas en la auditoría SQL remota C43–C49 requieren consolidación en migraciones versionadas y coordinación formal antes de integrarlos en Flutter.

No convertimos las propuestas de solución en acuerdos cerrados mientras los pendientes técnicos de cálculo de vigencia mensual, elegibilidad comercial, contrato de experiencias, validación remota de proximidad GPS y contextualización de Gemini no reciban definición aprobada entre Mobile, Web B2B y Backend.

## Pendientes de decisión

| Tema | Estado actual | Evidencia |
| --- | --- | --- |
| Cálculo de vigencia mensual | **PENDIENTE** | Auditoría SQL C43–C49 reportada por el responsable: no se identificó campo explícito de expiración de afiliación y `Pagado` no acredita por sí mismo vigencia mensual. |
| Renovaciones anticipadas | **PENDIENTE** | Sin regla definida sobre cómo acumular o extender la vigencia cuando un comercio paga antes del vencimiento del periodo mensual manual. |
| Elegibilidad comercial desde Backend | **PENDIENTE** | El catálogo móvil filtra `comercios.activo = true`, pero `activo` no acredita vigencia mensual; falta definir vista pública, RPC o política RLS autoritativa en servidor. |
| Contrato de experiencias comerciales | **PENDIENTE** | No se identificó tabla de experiencias en C43–C49 ni módulo en `origin/main:Web/` (`c41300e`); `Mobile/` mantiene datos de demostración solo para invitados. |
| Protección de campos financieros | **PENDIENTE** | C43–C49 y la auditoría B2B señalan que los permisos sobre campos financieros (`estado_pago`, `monto_adeudo`, `ultimo_pago`, `historial_pagos`) requieren revisión en RLS/grants. |
| Integridad de domicilios | **PENDIENTE** | C43–C49 señala revisión pendiente de políticas de `domicilios` y consistencia entre domicilios confirmados, columnas heredadas y propiedad del comercio (`usuario_id` vs `auth_id`). |
| Radio, precisión y caducidad GPS para recompensas | **PENDIENTE** | Falta definir parámetros aprobados (radio máximo, precisión máxima y antigüedad máxima de lectura) para desbloquear acertijos y obtener cupones. |
| Validación remota de proximidad | **PENDIENTE** | C43–C49 indica que las RPC inspeccionadas (`consultar_acertijo`, `obtener_cupon`, etc.) no acreditan la proximidad GPS en servidor; D-016 exige proximidad obligatoria. |
| Disponibilidad y límites de cupones | **PENDIENTE** | Falta definir reglas de stock/límite global, vigencias temporales y estado de publicación frente a la afiliación del comercio. |
| Tratamiento de recompensas obtenidas cuando vence una afiliación | **PENDIENTE** | Sin definición sobre si los tokens individuales (`usuarios_cupones.token_canje`) ya emitidos permanecen canjeables, se suspenden o caducan si vence la afiliación del comercio. |
| Contextualización de Gemini mediante el catálogo elegible | **PENDIENTE DE COORDINACIÓN BACKEND** | `origin/fix/sprint10-gemini-reintentos` (`5e89169`) no consulta `comercios` ni `domicilios`; falta contrato para restringir Gemini a comercios afiliados vigentes y experiencias publicadas (D-017). |
| Consolidación de contrato QR y misiones (`validar-cupon-qr` vs `usuarios_cupones` / `canjear_cupon`) | **PENDIENTE** | Coexisten `validar-cupon-qr` (consumido hoy en `/cupones/consultar`), las ramas `fix/qr-contract-errors` / `feature/sprint7-backend-misiones` y las RPC remotas C43–C49 (`obtener_cupon`, `mis_cupones`, `canjear_cupon`). |
| Reglas Git adicionales | **PENDIENTE** | D-009 sigue vigente; cualquier requisito adicional necesita aprobación. |
| Identidad Android definitiva | **PENDIENTE** | `namespace` y `applicationId` siguen como `com.example.viex`. |
| Firma release Android | **PENDIENTE** | Se utiliza firma debug (la rama `chore/mobile-release-signing` no está integrada en `main`). |
| Capacidades posteriores de Mapbox | **PENDIENTE** | El mapa comercial y el mapa de itinerarios existen con escala métrica; rutas, navegación paso a paso y geocodificación automática no están aprobadas. |

## Tecnologías contempladas que aún requieren definición técnica

Estas tecnologías forman parte del alcance general. Distinguimos el código móvil integrado de las definiciones pendientes; no registramos como aprobación técnica la mera presencia de un paquete o un PR.

| Tecnología | Rol general contemplado | Qué sigue pendiente |
| --- | --- | --- |
| Supabase | Auth, perfiles, itinerarios y catálogo comercial (`comercios`/`domicilios`) ya consumidos en Mobile. | Versionado completo del esquema remoto en `main`, elegibilidad comercial por vigencia mensual, protección de campos financieros, integridad de `domicilios`, tabla de experiencias y validación remota de proximidad en RPC de recompensas. |
| Gemini | IA del Backend, responsabilidad de Cardiel. | Contextualización sobre catálogo afiliado vigente y experiencias publicadas, devolviendo IDs y coordenadas verificadas desde servidor (D-017); nunca se integra directamente en Flutter. |
| Mapbox | Mapas comercial y de itinerarios; versión 2.26.0 fijada según D-010. | Validación física de Fase 04.2 (escala métrica, pines, `Mi ubicación`, compás) y coordenadas verificadas para actividades de itinerarios generados. |
| Geolocator | GPS puntual en primer plano para ordenamiento por distancia, `Mi ubicación` en mapa y proximidad local de misiones. | Parámetros aprobados y validación remota de proximidad GPS para cupones y acertijos (D-016); no geofencing continuo ni en segundo plano. |
| mobile_scanner | Interfaz QR manual y cámara integrada en Mobile (`/cupones/consultar`, D-011). | Alinear su rol final frente al flujo D-016 (token individual presentado por el turista y canjeado por el comercio) y comprobar el contrato remoto definitivo. |
| Next.js y Tailwind CSS | Portal B2B del frente Web (`Web/` integrado en `origin/main`, commit `c41300e`). | Gestión de experiencias comerciales, alineación de propiedad (`usuario_id` vs `auth_id`) y protección de endpoints B2B. |
| Stripe | Pagos manuales de afiliación mensual exclusivamente en el portal B2B (D-014); sin cobros recurrentes automáticos ni uso en Flutter. | Idempotencia de webhook, validación de propiedad/monto en servidor, actualización de vigencia mensual y verificación de despliegue en producción/prueba. |

Los resultados reportados y sus límites se conservan en [Estado actual](current-state.md). No hay suficiente base para convertir los pendientes anteriores en decisiones aprobadas.

## Criterio de actualización

Actualizar este registro cuando:

- Una propuesta sea aprobada, rechazada o sustituida.
- Un pendiente reciba una decisión suficientemente documentada.
- Una decisión confirmada cambie mediante aprobación explícita.
- Una tecnología contemplada obtenga una definición técnica verificable.

Cuando cambie un estado, conservar la distinción entre la fecha histórica de la decisión, si llega a estar documentada, y la fecha en que se actualiza este registro.

## Documentos relacionados

- [Estado actual](current-state.md): evidencia de lo que existe en el repositorio.
- [Arquitectura](architecture.md): organización y restricciones arquitectónicas confirmadas.
- [Flujo Git](git-workflow.md): política confirmada de colaboración con Git y GitHub.
- [Preparación Windows](setup-windows.md): entorno local de referencia.
- [README principal](../../README.md): alcance y estado general de VIEX.
- [README Mobile](../../Mobile/README.md): línea base técnica del módulo Flutter.
- [Contribuir](../../CONTRIBUTING.md): criterios vigentes y prácticas recomendadas.
