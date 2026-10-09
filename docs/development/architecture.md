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
| **IMPLEMENTADO** | Existe código o configuración verificable que cumple una función actual. |
| **ESTRUCTURA PREPARADA** | Existe una carpeta o dependencia destinada a trabajo posterior, pero no contiene una funcionalidad propia de VIEX. |
| **RESTRICCIÓN CONFIRMADA** | Es una condición vigente que debe respetarse durante el desarrollo. |
| **CONTEMPLADO** | Forma parte del alcance general, pero no existe implementación verificable actual. |
| **PENDIENTE DE DEFINIR** | No hay suficiente base para establecer una decisión o relación técnica. |

Los nombres de las carpetas no establecen por sí mismos un patrón arquitectónico formal. Las responsabilidades previstas tampoco deben interpretarse como evidencia de clases, contratos o flujos ya implementados.

## Arquitectura actual del repositorio

Después de incorporar este documento, la estructura relevante de la raíz es:

```text
Viex/
├── Mobile/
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
| `Mobile/` | Contiene la aplicación Flutter y su configuración Android. | **IMPLEMENTADO** como línea base Flutter; las funciones propias de VIEX no están implementadas. |
| `docs/development/` | Contiene documentación para el desarrollo. | Documentación; no es un componente de ejecución. |
| `scripts/` | Contiene documentación y el harness local de verificación de Mobile. | Herramientas de desarrollo; no es un componente de ejecución del producto ni un sistema de CI/CD. |
| `.gitignore` | Define exclusiones aplicables al repositorio. | Configuración del repositorio. |
| `README.md` | Presenta el proyecto, su alcance y estado general. | Documentación. |
| `CONTRIBUTING.md` | Registra criterios para preparar y revisar contribuciones. | Documentación. |

No existen módulos versionados para un portal web o un backend. La estructura anterior no incluye carpetas futuras como si ya estuvieran implementadas.

## Arquitectura Mobile confirmada

La organización obligatoria bajo `Mobile/lib/` es:

```text
lib/
├── models/
├── views/
├── controllers/
├── services/
└── main.dart
```

Estado verificable:

| Elemento | Estado actual |
| --- | --- |
| `models/` | **ESTRUCTURA PREPARADA**; sin implementación propia. Contiene únicamente `.gitkeep` para preservar la carpeta en Git; este archivo no constituye implementación. |
| `views/` | **ESTRUCTURA PREPARADA**; sin implementación propia. Contiene únicamente `.gitkeep` para preservar la carpeta en Git; este archivo no constituye implementación. |
| `controllers/` | **ESTRUCTURA PREPARADA**; sin implementación propia. Contiene únicamente `.gitkeep` para preservar la carpeta en Git; este archivo no constituye implementación. |
| `services/` | **ESTRUCTURA PREPARADA**; sin implementación propia. Contiene únicamente `.gitkeep` para preservar la carpeta en Git; este archivo no constituye implementación. |
| `main.dart` | Conserva la aplicación de contador generada por Flutter. |

La estructura es una restricción académica vigente. No hay suficiente base para asignarle una etiqueta de patrón arquitectónico formal.

La plataforma de ejecución presente es Android. La configuración contiene el módulo Android generado por Flutter, mientras que `namespace` y `applicationId` conservan el valor provisional `com.example.viex`. La configuración de publicación definitiva y la identidad Android final permanecen pendientes de definir.

## Responsabilidades de la estructura académica

Las responsabilidades previstas son:

| Elemento | Responsabilidad prevista | Estado de implementación |
| --- | --- | --- |
| `models/` | Representaciones y estructuras de datos. | **ESTRUCTURA PREPARADA**; no contiene modelos implementados. |
| `views/` | Interfaces y pantallas. | **ESTRUCTURA PREPARADA**; no contiene vistas propias de VIEX. |
| `controllers/` | Coordinación entre interfaz, datos y lógica de interacción. | **ESTRUCTURA PREPARADA**; no contiene controladores. |
| `services/` | Acceso a APIs, servicios externos y fuentes de datos. | **ESTRUCTURA PREPARADA**; no contiene servicios. |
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
| `go_router` 18.0.1 | Navegación dentro de la aplicación Flutter. | **ESTRUCTURA PREPARADA**; está declarada y resuelta, pero no se utiliza en el código actual. |
| `http` 1.6.0 | Consumo HTTP. | **ESTRUCTURA PREPARADA**; está declarada y resuelta, pero no existe una integración de API. |

La declaración de estas dependencias no define rutas, clientes, endpoints, contratos ni flujos de datos.

## Componentes contemplados

Los siguientes componentes forman parte del alcance general documentado. La tabla no representa una arquitectura desplegada ni establece conexiones entre ellos.

| Componente | Rol previsto | Estado | Relación técnica definida |
| --- | --- | --- | --- |
| Aplicación Flutter | Interfaz móvil para viajeros. | Línea base Flutter **IMPLEMENTADA**; funcionalidades propias de VIEX pendientes. | No hay suficiente base para definir su comunicación con servicios externos. |
| Supabase | Backend/BaaS contemplado con PostgreSQL, Auth y Storage. | **CONTEMPLADO**. | **PENDIENTE DE DEFINIR**. |
| PostgreSQL | Persistencia contemplada como parte de Supabase. | **CONTEMPLADO**. | **PENDIENTE DE DEFINIR**. |
| Auth | Autenticación contemplada como capacidad de Supabase. | **CONTEMPLADO**. | **PENDIENTE DE DEFINIR**. |
| Storage | Almacenamiento contemplado como capacidad de Supabase. | **CONTEMPLADO**. | **PENDIENTE DE DEFINIR**. |
| Gemini | Funciones relacionadas con inteligencia artificial. | **CONTEMPLADO**. | **PENDIENTE DE DEFINIR**. |
| Mapbox | Mapas y rutas. | **CONTEMPLADO**. | **PENDIENTE DE DEFINIR**. |
| Portal B2B | Portal web contemplado con Next.js y Tailwind CSS. | **CONTEMPLADO**; no existe módulo web versionado. | **PENDIENTE DE DEFINIR**. |
| Stripe | Funciones de pago en modo de pruebas. | **CONTEMPLADO**. | **PENDIENTE DE DEFINIR**. |

No se presenta un diagrama de conexiones porque el repositorio no contiene evidencia suficiente para afirmar cómo se relacionarán técnicamente estos componentes.

## Estado de las integraciones

No existe evidencia verificable en el repositorio de integraciones implementadas con Supabase, Gemini, Mapbox o Stripe. Tampoco existe un módulo Next.js/Tailwind versionado.

En particular:

- Supabase no cuenta con un esquema, tablas, políticas, funciones, contratos o configuración versionados.
- Gemini no cuenta con un modelo, prompts, contrato de respuesta o flujo de consumo definido.
- Mapbox no cuenta con un SDK, token, estilo, capas o flujo de rutas configurado.
- Stripe no cuenta con un mecanismo de pago, webhooks, contratos o endpoints definidos.
- El portal B2B no cuenta con páginas, rutas, autenticación, estructura o despliegue versionados.

Estas afirmaciones se limitan a la evidencia del repositorio y no niegan la existencia de propuestas o diseños externos.

## Flujos todavía no definidos

No hay suficiente base para describir flujos técnicos de datos. Permanecen pendientes de definir:

- La comunicación entre Flutter y un backend.
- El mecanismo y flujo de autenticación.
- La persistencia y recuperación de datos.
- El almacenamiento de archivos.
- El consumo de funciones relacionadas con Gemini.
- La integración de mapas y rutas mediante Mapbox.
- La comunicación del portal B2B con otros componentes.
- El flujo de pagos en modo de pruebas.

No se asumen protocolos, endpoints, formatos, secuencias ni responsabilidades intermedias.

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
- [Flujo Git](git-workflow.md): propuesta de colaboración con Git y GitHub.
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
