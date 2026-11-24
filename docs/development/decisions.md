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

Todas las entradas existentes utilizan `Fecha de registro: 2026-10-08`. Esta fecha indica cuándo se incorporó el punto a este documento; no representa necesariamente la fecha histórica en que fue discutido o decidido.

La descripción de una decisión no atribuye autoridad ni aprobación a una persona concreta. Las tecnologías incluidas en el alcance general tampoco se consideran, por sí solas, decisiones detalladas de implementación.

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

## Propuestas vigentes

### P-002 — Flujo autenticado para la generación de itinerarios

**Estado:** IMPLEMENTADA; pendiente de confirmación funcional

**Fecha de registro:** 2026-10-14

**Propuesta:** Mobile invoca `generar-itinerarios` con el token de un usuario autenticado. La función valida el token, relaciona `auth.users.id` con `usuarios.auth_id` y solo genera itinerarios cuyo `usuario_id` pertenece a ese perfil.

**Motivo:** Evitar que una persona pueda consultar o sobrescribir el itinerario de otra cuando la función utiliza la clave de servicio en el backend.

**Pendiente:** Confirmar con el equipo y ejecutar los casos de autorización autenticados en Supabase.

### P-003 — Coordenadas resueltas por Mobile mediante Mapbox

**Estado:** PROPUESTA

**Fecha de registro:** 2026-10-14

**Propuesta:** Gemini entrega `nombre_lugar` y `direccion`; Mobile obtiene posteriormente `latitud` y `longitud` mediante Mapbox. La actividad puede existir temporalmente sin coordenadas durante la geocodificación.

**Motivo:** Mantener la generación de itinerarios independiente del proveedor de mapas y evitar que Gemini invente coordenadas.

**Pendiente:** Confirmar el contrato Backend–Mobile y la representación de coordenadas faltantes.

### P-004 — Creación automática de perfiles de viajero

**Estado:** IMPLEMENTADA; pendiente de definir roles de comercio

**Fecha de registro:** 2026-10-14

**Decisión:** Un trigger `SECURITY DEFINER` crea una fila en `public.usuarios` después de un registro en `auth.users`, usando el nombre del metadata o el prefijo del correo como respaldo. Los clientes no reciben privilegios adicionales.

**Pendiente:** Definir un rol o metadata explícito para separar futuros registros de comerciantes de los perfiles de viajeros.

## Pendientes de decisión

| Tema | Estado actual | Evidencia |
| --- | --- | --- |
| Reglas Git adicionales | **PENDIENTE** | Cualquier prefijo, requisito o regla adicional debe registrarse mediante una nueva decisión. |
| Identidad Android definitiva | **PENDIENTE** | `namespace` y `applicationId` conservan el valor provisional `com.example.viex`. |
| Firma release Android | **PENDIENTE** | La configuración release utiliza actualmente la firma debug. |
| Contratos de API | **PENDIENTE** | No existen contratos versionados y verificables. |
| Modelos de dominio | **PENDIENTE** | No hay modelos implementados en Mobile ni una definición versionada suficiente. |
| Esquema de datos | **IMPLEMENTADO** | Las tablas, relaciones, restricciones, RLS, permisos e índices están versionados en `supabase/migrations/` y alineados con el remoto. |
| Configuración técnica de Supabase | **INTEGRADO** | Existen configuración, migraciones, trigger de perfiles, Edge Function y guía de flujo; faltan las pruebas autenticadas. La protección de contraseñas filtradas está limitada al plan Pro. |
| Integración técnica de Gemini | **INTEGRADO** | La Edge Function, las validaciones y el contrato JSON están versionados y desplegados; falta completar la evidencia de pruebas autenticadas. |
| Capacidades posteriores de Mapbox | **PENDIENTE** | La integración base está verificada, pero siguen sin definirse itinerarios, GPS, geofencing y el diseño final de la pantalla de mapa. |
| Arquitectura del portal B2B | **PENDIENTE** | No existe un módulo Next.js/Tailwind versionado. |
| Flujo de pagos con Stripe | **PENDIENTE** | No existe integración o contrato de pagos versionado. |

## Tecnologías contempladas que aún requieren definición técnica

Estas tecnologías forman parte del alcance general documentado. La tabla distingue la base técnica ya decidida para Mapbox de las definiciones que continúan pendientes en cada integración.

| Tecnología | Rol general contemplado | Qué sigue sin definir |
| --- | --- | --- |
| Supabase | Backend/BaaS con PostgreSQL, Auth y Storage. | Configuración, esquema, contratos, políticas y flujos de integración. |
| Gemini | Funciones relacionadas con inteligencia artificial. | Modelo, contratos, prompts, consumo y manejo seguro de credenciales. |
| Mapbox | Mapas y rutas. | La base técnica utiliza temporalmente `mapbox_maps_flutter` 2.26.0; siguen pendientes las capacidades concretas, los flujos funcionales y el diseño final. |
| Next.js y Tailwind CSS | Portal web B2B. | Arquitectura, estructura, páginas, autenticación, comunicación y despliegue. |
| Stripe | Funciones de pago en modo de pruebas. | Mecanismo, contratos, flujo, endpoints y tratamiento de credenciales. |

No hay suficiente base para registrar decisiones más específicas que las ya incluidas en este documento.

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
