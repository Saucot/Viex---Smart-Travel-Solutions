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

Solo atribuimos una aprobación individual cuando existe confirmación explícita. D-011 y D-012 registran las decisiones de José Ángel Lira Hernández comunicadas por Saúl en el contexto de Sprint 7. Las tecnologías incluidas en el alcance general y las propuestas Backend de Cardiel no se consideran, por sí solas, decisiones detalladas aprobadas.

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

## Propuestas vigentes

La convención de mensajes de commit continúa como recomendación, no como decisión confirmada. D-009 mantiene la política de ramas y revisión.

Separamos las propuestas técnicas del Backend de las decisiones D-011 y D-012: los artefactos QR de Cardiel están versionados en los PR #15 y #17, todavía abiertos al corte del 2026-11-05. Esto no acredita que estén desplegados ni aprueba automáticamente su contrato para todas las operaciones móviles.

La persistencia de misiones necesita un contrato de Cardiel. No hemos localizado en `main` una especificación versionada suficiente ni contamos con una propuesta versionada suficiente para registrar campos, endpoints o estados definitivos. Cualquier borrador externo deberá identificarse y revisarse antes de convertirlo en acuerdo. No hay suficiente base para completarlo por inferencia.

## Pendientes de decisión

| Tema | Estado actual | Evidencia |
| --- | --- | --- |
| Reglas Git adicionales | **PENDIENTE** | D-009 sigue vigente; cualquier requisito adicional necesita aprobación. |
| Identidad Android definitiva | **PENDIENTE** | `namespace` y `applicationId` siguen como `com.example.viex`. |
| Firma release Android | **PENDIENTE** | Se utiliza firma debug. |
| Contenido y fecha del QR | **PENDIENTE** | Los métodos de entrada están aprobados; falta confirmar con Cardiel el contenido exacto y el formato temporal/zona horaria de `fecha_expiracion`. |
| Contrato de persistencia S7-02 | **PENDIENTE** | Identificadores de misiones/acertijos, operaciones, estados, errores y autorización por propietario requieren contrato Backend. Los modelos locales implementados no lo sustituyen. |
| Restauración de progreso | **PENDIENTE** | D-012 permite corregir el aislamiento local, pero no define qué estados podrán restaurarse ni cómo revalidar GPS al recuperarlos. |
| POI y política S7-03 | **PENDIENTE** | José debe aprobar coordenadas verificadas, radio, precisión máxima y antigüedad; no hay valores turísticos definitivos en las demostraciones. |
| Esquema, permisos y despliegues Backend | **PENDIENTE DE VERIFICACIÓN** | Existen artefactos en ramas/PR Backend; no están integrados en la `main` de este corte. No inferimos aplicación remota ni una auditoría completa de RLS/P03. |
| Configuración remota de Supabase | **PENDIENTE DE VERIFICACIÓN** | Mobile ya integra Auth, perfil e itinerarios; resta acreditar el entorno y los permisos de las nuevas operaciones QR y de persistencia. |
| Gemini | **PENDIENTE DE COORDINACIÓN BACKEND** | Flutter consume servicios Backend; no define ni modifica aquí modelo, prompts o configuración privada de IA. |
| Capacidades posteriores de Mapbox | **PENDIENTE** | El mapa de itinerarios y MAP-01 existen; rutas, geocodificación y otras ampliaciones no se consideran aprobadas. GPS puntual/proximidad es un módulo distinto, ya implementado. |
| Portal B2B, Stripe y Vercel | **PENDIENTE DE INTEGRACIÓN Y VERIFICACIÓN** | PR #14 abierto; este registro no acredita autorización de pagos, despliegue o revisión de su versión actual. |

## Tecnologías contempladas que aún requieren definición técnica

Estas tecnologías forman parte del alcance general. Distinguimos el código móvil integrado de las definiciones pendientes; no registramos como aprobación técnica la mera presencia de un paquete o un PR.

| Tecnología | Rol general contemplado | Qué sigue pendiente |
| --- | --- | --- |
| Supabase | Auth y datos; Mobile ya consulta perfiles/itinerarios y consume servicios. | Contrato de persistencia de misiones, autorización y verificación remota de las nuevas operaciones. |
| Gemini | IA del Backend, responsabilidad de Cardiel. | Integración/versionado y despliegue acreditados en su frente; no se incorpora directamente en Flutter. |
| Mapbox | Mapas de itinerarios; versión 2.26.0 según D-010. | Fuentes aprobadas de coordenadas para actividades y ampliaciones de rutas/geocodificación, si se acuerdan. |
| Geolocator | GPS puntual y proximidad implementados. | POI/política aprobados y prueba física de S7-03; no geofencing continuo. |
| mobile_scanner | Base de captura QR 7.5.0 integrada. | Interfaz de Paola, conexión con la validación y pruebas reales de cámara; métodos de entrada según D-011. |
| Next.js y Tailwind CSS | Portal B2B del frente Web. | Integración y revisión del PR #14; no evaluadas aquí. |
| Stripe | Pagos del frente Web. | Autorización, contrato y despliegue verificados por ese frente; no afirmamos una integración en Mobile. |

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
