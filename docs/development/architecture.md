# Arquitectura de VIEX

## Propósito

Este documento describe cómo está organizado el software que existe actualmente en el repositorio VIEX y registra las restricciones arquitectónicas confirmadas para su desarrollo. También identifica, de forma separada, los componentes contemplados y las decisiones que todavía no cuentan con una definición técnica suficiente.

La descripción de la implementación actual se basa en evidencia verificable del repositorio. La presencia de una tecnología en la planeación del proyecto no demuestra que esté integrada.

## Alcance de este documento

Este documento cubre:

- La organización actual del repositorio.
- La estructura académica obligatoria de la aplicación Flutter.
- Las responsabilidades previstas para esa estructura.
- Las restricciones técnicas y de seguridad confirmadas.
- Los componentes generales contemplados para etapas posteriores.
- Las relaciones y decisiones arquitectónicas que permanecen pendientes.

No define una arquitectura futura completa, contratos de API, modelos de dominio, esquema de datos, flujos de integración ni estructura para componentes que todavía no existen en el repositorio. El detalle del estado técnico se mantiene en [Estado actual](current-state.md).

## Principios de interpretación

En este documento se aplican las siguientes distinciones:

| Clasificación | Significado |
| --- | --- |
| **EXISTENTE / CONFIRMADO** | Existe físicamente en el repositorio o corresponde a una restricción vigente respaldada por la documentación. |
| **IMPLEMENTADO** | Existe código o configuración verificable que cumple una función actual. |
| **PREPARADO** | Existe una carpeta o dependencia destinada a trabajo posterior, pero no contiene una funcionalidad propia de VIEX. |
| **PLANIFICADO** | Forma parte del alcance general, pero no existe implementación verificable actual. |
| **PROPUESTO** | Hay una alternativa documentada que todavía requiere aprobación formal. |
| **PENDIENTE DE DEFINIR** | No hay suficiente base para establecer una decisión o relación técnica. |

Los nombres de las carpetas no establecen por sí mismos un patrón arquitectónico formal. Las responsabilidades previstas tampoco deben interpretarse como evidencia de clases, contratos o flujos ya implementados.

## Arquitectura actual del repositorio

La estructura física relevante y versionada actualmente es:

`<repo-root>` representa la carpeta raíz del checkout local; su nombre puede variar entre equipos y no forma parte de la arquitectura del proyecto.

```text
<repo-root>/
├── Mobile/
│   ├── android/
│   ├── lib/
│   │   ├── controllers/
│   │   ├── models/
│   │   ├── services/
│   │   ├── views/
│   │   └── main.dart
│   ├── test/
│   ├── README.md
│   ├── pubspec.yaml
│   └── pubspec.lock
├── docs/
│   └── development/
│       ├── architecture.md
│       ├── current-state.md
│       ├── decisions.md
│       ├── git-workflow.md
│       └── setup-windows.md
├── scripts/
│   ├── README.md
│   └── verify-mobile.ps1
├── .gitignore
├── CONTRIBUTING.md
└── README.md
```

| Elemento | Función comprobable | Clasificación |
| --- | --- | --- |
| `Mobile/` | Contiene la aplicación Flutter orientada al viajero y su configuración Android. Es el único módulo de aplicación actualmente versionado. | **EXISTENTE**; línea base Flutter **IMPLEMENTADA**, sin funcionalidades propias de VIEX. |
| `Mobile/android/` | Contiene la configuración y los recursos nativos Android generados para el proyecto Flutter. | **EXISTENTE**. |
| `Mobile/lib/` | Contiene el punto de entrada y la estructura académica obligatoria del código Dart. | **EXISTENTE**; cuatro carpetas están **PREPARADAS**. |
| `Mobile/test/` | Contiene las pruebas Flutter; actualmente conserva la prueba predeterminada del contador. | **EXISTENTE**. |
| `Mobile/README.md` | Explica el estado técnico y la operación del módulo Flutter. | Documentación del componente. |
| `Mobile/pubspec.yaml` y `Mobile/pubspec.lock` | Declaran y fijan las dependencias del módulo. | Configuración Flutter **EXISTENTE**. |
| `docs/` | Agrupa documentación técnica compartida del desarrollo. | **EXISTENTE**; no contiene lógica del producto. |
| `docs/development/` | Contiene documentación viva sobre arquitectura, estado, decisiones, entorno y colaboración. | **EXISTENTE**. |
| `scripts/` | Contiene documentación y el harness local de verificación de Mobile. | Herramientas auxiliares; no es lógica del producto ni CI/CD. |
| `.gitignore` | Excluye archivos generados, locales o que no deben versionarse. | Configuración del repositorio. |
| `README.md` | Es la puerta de entrada, presenta el proyecto y orienta la ruta de lectura. | Documentación. |
| `CONTRIBUTING.md` | Registra los criterios que deben respetarse al preparar y revisar contribuciones. | Documentación. |

No existen módulos versionados para un portal web o un backend. La estructura anterior no incluye carpetas futuras como si ya estuvieran implementadas.

## Principio de organización por componentes

La estructura representa componentes del software y responsabilidades técnicas, no personas. No deben crearse carpetas raíz por integrante ni asignarse propiedad exclusiva de un componente mediante la jerarquía de directorios.

Esta organización se mantiene porque:

- Las responsabilidades humanas pueden cambiar entre sprints.
- Varias personas pueden colaborar sobre un mismo componente.
- Un componente debe poder entenderse y mantenerse independientemente de quién lo implemente.
- Git conserva la autoría y el historial mediante commits y ramas.
- La arquitectura no debe depender del organigrama del equipo.

Las asignaciones académicas o de sprint se gestionan fuera de la arquitectura física del repositorio.

## Arquitectura Mobile confirmada

La organización obligatoria bajo `Mobile/lib/` es:

```text
Mobile/
└── lib/
    ├── models/
    ├── views/
    ├── controllers/
    ├── services/
    └── main.dart
```

Estado verificable:

| Elemento | Estado actual |
| --- | --- |
| `models/` | **PREPARADO**; sin implementación propia. Contiene únicamente `.gitkeep` para preservar la carpeta en Git; este archivo no constituye implementación. |
| `views/` | **PREPARADO**; sin implementación propia. Contiene únicamente `.gitkeep` para preservar la carpeta en Git; este archivo no constituye implementación. |
| `controllers/` | **PREPARADO**; sin implementación propia. Contiene únicamente `.gitkeep` para preservar la carpeta en Git; este archivo no constituye implementación. |
| `services/` | **PREPARADO**; sin implementación propia. Contiene únicamente `.gitkeep` para preservar la carpeta en Git; este archivo no constituye implementación. |
| `main.dart` | Conserva la aplicación de contador generada por Flutter. |

La estructura es una restricción académica vigente. No hay suficiente base para asignarle una etiqueta de patrón arquitectónico formal.

La plataforma de ejecución presente es Android. La configuración contiene el módulo Android generado por Flutter, mientras que `namespace` y `applicationId` conservan el valor provisional `com.example.viex`. La configuración de publicación definitiva y la identidad Android final permanecen pendientes de definir.

## Responsabilidades de la estructura académica

Las responsabilidades previstas son:

| Elemento | Responsabilidad prevista | Estado de implementación |
| --- | --- | --- |
| `models/` | Lugar destinado a representaciones y estructuras de datos cuando sean necesarias. | **PREPARADO**; no contiene modelos implementados. |
| `views/` | Lugar destinado a interfaces y pantallas Flutter. | **PREPARADO**; no contiene vistas propias de VIEX. |
| `controllers/` | Lugar destinado a coordinar la interfaz, los datos y la lógica de interacción dentro de la arquitectura académica requerida. | **PREPARADO**; no contiene controladores. |
| `services/` | Lugar destinado al acceso a servicios externos o capacidades compartidas cuando sean implementadas. | **PREPARADO**; no contiene servicios. |
| `main.dart` | Punto de entrada de Flutter. | **IMPLEMENTADO** como punto de entrada de la plantilla inicial. |

Estas responsabilidades orientan dónde ubicar trabajo futuro cuando exista un requisito aprobado. No definen clases, interfaces, modelos ni relaciones que todavía no hayan sido diseñados.

## Restricciones arquitectónicas confirmadas

- Debe conservarse la estructura académica formada por `models/`, `views/`, `controllers/`, `services/` y `main.dart`.
- Se pueden aplicar buenas prácticas dentro de esa organización sin sustituir unilateralmente las carpetas base.
- Una reorganización futura requiere identificar un problema real, proponer el cambio, explicar sus consecuencias y esperar aprobación.
- El objetivo actual de Mobile es Android y el entregable contempla un APK.
- El repositorio se utiliza para desarrollo; los materiales académicos completos se gestionan fuera.
- El entorno principal de desarrollo es Windows 11, con Visual Studio Code como editor principal y Android Studio para las herramientas Android. Estas herramientas describen el entorno de desarrollo, no componentes de ejecución del producto.

## Dependencias relevantes para la arquitectura

| Dependencia | Uso previsto | Estado actual |
| --- | --- | --- |
| `go_router` 18.0.1 | Navegación dentro de la aplicación Flutter. | **PREPARADO**; está declarada y resuelta, pero no se utiliza en el código actual. |
| `http` 1.6.0 | Consumo HTTP. | **PREPARADO**; está declarada y resuelta, pero no existe una integración de API. |

La declaración de estas dependencias no define rutas, clientes, endpoints, contratos ni flujos de datos.

## Evolución esperada del repositorio

> **Esta sección no representa carpetas implementadas.** Los nombres entre ángulos son referencias conceptuales, no directorios existentes ni nombres aprobados. No debe crearse ninguna de estas carpetas únicamente porque aparezca en este esquema.

```text
<repo-root>/
├── Mobile/                         [EXISTENTE]
│   └── Aplicación Flutter para viajeros.
├── <portal-web>/                   [PLANIFICADO / NOMBRE PENDIENTE]
│   └── Portal comercial B2B contemplado con Next.js y Tailwind CSS.
├── <artefactos-supabase>/          [PENDIENTE DE DEFINIR]
│   └── Posibles artefactos versionables, solo si el flujo técnico aprobado los requiere.
├── docs/                           [EXISTENTE]
│   └── Documentación técnica compartida.
└── scripts/                        [EXISTENTE]
    └── Herramientas auxiliares del repositorio.
```

`<portal-web>/` y `<artefactos-supabase>/` comunican una posible separación conceptual. No confirman su nombre, existencia futura ni estructura interna.

| Componente o capacidad | Clasificación actual | Definición disponible |
| --- | --- | --- |
| Aplicación Flutter | **EXISTENTE**; línea base **IMPLEMENTADA**. | `Mobile/` es el único módulo de aplicación versionado. |
| Portal web B2B | **PLANIFICADO**. | Se contemplan Next.js y Tailwind CSS; no existe un módulo web. |
| Supabase | **INTEGRADO**. | El repositorio y el entorno remoto tienen migraciones alineadas, RLS, permisos mínimos, índice, trigger de perfil y la Edge Function `generar-itinerarios` desplegada; faltan pruebas autenticadas y la protección contra contraseñas filtradas sigue limitada al plan Pro. |
| Gemini | **INTEGRADO**. | `generar-itinerarios` consulta Gemini y valida el contrato JSON antes de persistir; falta ejecutar la batería autenticada completa y cerrar el contrato final de coordenadas con Mobile. |
| Mapbox | **EXISTENTE**; línea base **IMPLEMENTADA**. | Mobile contiene la integración base de Mapbox; el contrato de coordenadas para itinerarios todavía es una propuesta. |
| Stripe | **PLANIFICADO**. | Se contempla en modo de pruebas; su ubicación y flujo están pendientes de definir. |
| Itinerarios, presupuesto, misiones, GPS, geofencing y cupones QR | **PLANIFICADO**. | No hay suficiente base para definir su estructura o implementación. |

### Portal web B2B

Está confirmado dentro del alcance general que se planea un frente comercial B2B con Next.js y Tailwind CSS. No existe actualmente una carpeta ni un proyecto web versionado.

Permanecen **PENDIENTES DE DEFINIR** el nombre de carpeta, la estructura interna, App Router o Pages Router, librerías adicionales, componentes, autenticación, contratos, despliegue y estrategia de pruebas. Por ello no se documenta todavía un árbol interno de Next.js.

### Supabase y backend

Supabase está **PREPARADO** como backend/BaaS con PostgreSQL, Auth y Storage. Esto no implica que VIEX necesite una carpeta tradicional `Backend/` ni que exista una arquitectura backend propia.

El repositorio ya contiene el esquema base, migraciones, seed explícito, políticas RLS propuestas, configuración y la Edge Function. Permanecen pendientes la aplicación remota, la reconciliación del historial de migraciones, las pruebas y la confirmación del contrato de acceso.

### Gemini

Gemini está **PREPARADO** para funciones relacionadas con inteligencia artificial. La Edge Function, el modelo, el prompt y el contrato JSON están versionados dentro de la integración de Supabase. Las pruebas remotas y la operación definitiva siguen pendientes.

### Mapbox

Mapbox tiene una **línea base implementada** en Mobile para mapas. La resolución de coordenadas de actividades, rutas, GPS y geofencing continúa fuera del alcance implementado y requiere un contrato posterior.

### Stripe

Stripe está **PLANIFICADO** en modo de pruebas. No se ha definido si su integración pertenecerá al portal web, a capacidades gestionadas mediante Supabase o a otro componente. Tampoco existen mecanismos de pago, webhooks, contratos o endpoints versionados.

## Relaciones conceptuales entre componentes

Los componentes no deben entenderse como silos. Dentro del alcance general, Mobile puede consumir autenticación o datos proporcionados mediante Supabase; el portal B2B podría compartir datos gestionados mediante ese servicio; y Mobile podría consumir funciones relacionadas con IA o mapas cuando esas integraciones sean definidas.

```text
Mobile --------\
                > datos y capacidades compartidas
Portal B2B ----/                 |
                                 v
                            Supabase
```

El diagrama es conceptual. No confirma protocolos, endpoints, rutas REST, RPC, DTO, tablas, modelos, nombres de servicios, formatos ni contratos. La ubicación concreta de Gemini, Mapbox y Stripe continúa **PENDIENTE DE DEFINIR**.

También permanecen pendientes los flujos de autenticación, persistencia, almacenamiento, comunicación entre componentes y pagos. No hay suficiente base para describir sus secuencias o responsabilidades intermedias.

## Documentación técnica

`docs/` contiene documentación útil para desarrollar, entender, configurar, verificar, mantener y colaborar sobre el software. No debe convertirse automáticamente en un almacén de entregas académicas completas, minutas, evidencias administrativas, PDF de clase, presentaciones o materiales que no ayuden al desarrollo.

`docs/development/` distribuye la información de la siguiente manera:

| Documento | Pregunta que responde |
| --- | --- |
| `architecture.md` | ¿Cómo está organizado el repositorio, qué restricciones existen y cómo puede evolucionar? |
| `current-state.md` | ¿Qué existe y puede verificarse ahora? |
| `decisions.md` | ¿Qué está confirmado, qué se propuso y qué sigue pendiente? |
| `git-workflow.md` | ¿Cómo se utiliza Git/GitHub y cuál es el flujo colaborativo vigente? |
| `setup-windows.md` | ¿Cómo se prepara de forma reproducible el entorno Windows? |

Esta separación evita duplicar información extensa y mantiene cada tema en su fuente correspondiente.

## Herramientas auxiliares

`scripts/` contiene herramientas auxiliares reproducibles para el desarrollo. Actualmente incluye `verify-mobile.ps1`, el harness local de Mobile, y su documentación en `scripts/README.md`.

La carpeta no representa un backend, lógica de negocio, CI/CD ni una arquitectura futura de automatización. La existencia del harness actual tampoco autoriza asumir qué otras herramientas se agregarán.

## Regla para crear nuevas carpetas

Que un componente aparezca como planificado en este documento no autoriza por sí solo la creación de su carpeta. Una nueva carpeta raíz debe incorporarse únicamente cuando:

- Exista trabajo real correspondiente.
- Su propósito esté suficientemente definido.
- Exista evidencia de que el contenido necesita versionarse.
- Su ubicación no contradiga decisiones o restricciones vigentes.

Antes de crear un módulo importante:

1. Revisar [Estado actual](current-state.md).
2. Revisar [Decisiones técnicas](decisions.md).
3. Revisar este documento de arquitectura.
4. Confirmar que el trabajo corresponde al alcance y sprint vigentes.
5. Definir únicamente la estructura mínima necesaria.
6. Actualizar la documentación si el cambio altera la arquitectura real.

No deben crearse carpetas “por si acaso”.

## Seguridad arquitectónica

Las restricciones confirmadas son:

- Los secretos privados no deben incrustarse en Flutter ni quedar contenidos en el APK.
- Los secretos privados, credenciales y material de firma no deben versionarse.
- Debe distinguirse entre configuración pública permitida para un cliente y secretos que deban permanecer del lado servidor.

No existe evidencia verificable de un servidor intermediario, almacén de secretos, bóveda, función remota u otro mecanismo para custodiar o utilizar secretos. La solución correspondiente está **PENDIENTE DE DEFINIR**.

## Decisiones confirmadas

- La aplicación móvil utiliza Flutter y está orientada actualmente a Android.
- El entregable contempla un APK Android.
- Mobile debe conservar la estructura académica documentada.
- El repositorio se reserva para desarrollo.
- Los secretos privados no deben incorporarse al código cliente, al APK ni al control de versiones.
- Las tecnologías planificadas no deben presentarse como implementadas sin evidencia verificable.

## Pendientes de definir

- Contratos de API.
- Modelos de dominio.
- Esquema y relaciones de datos.
- Mecanismo de autenticación.
- Comunicación entre los componentes contemplados.
- Manejo de secretos del lado servidor.
- Arquitectura del portal B2B.
- Flujo de pagos en modo de pruebas.

No hay suficiente base para completar estas decisiones en el estado actual.

## Relación con otros documentos

- [Estado actual](current-state.md): evidencia de lo que existe hoy en el repositorio.
- [Decisiones técnicas](decisions.md): decisiones confirmadas, propuestas y pendientes.
- [Preparación del entorno](setup-windows.md): instalación y configuración del entorno local.
- [Flujo Git](git-workflow.md): guía del flujo de colaboración con Git y GitHub.
- [Scripts de desarrollo](../../scripts/README.md): herramientas locales de verificación.
- [README principal](../../README.md): presentación, alcance y estado general de VIEX.
- [README Mobile](../../Mobile/README.md): línea base técnica y operación del módulo Flutter.
- [Contribuir](../../CONTRIBUTING.md): criterios para preparar y revisar cambios.

## Criterio de actualización

Actualizar este documento cuando ocurra al menos una de estas condiciones:

- Se implemente un componente o una integración actualmente contemplados.
- Se apruebe un contrato, flujo de datos o modelo de dominio.
- Cambie la estructura académica mediante una decisión aprobada.
- Se incorpore al repositorio un módulo ejecutable adicional.
- Se defina la relación técnica entre componentes.
- Cambien las restricciones de plataforma o seguridad.

La actualización debe reflejar evidencia verificable y mantener separadas la implementación actual, las restricciones confirmadas, la planificación y las decisiones pendientes.
