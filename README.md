# VIEX – Smart Travel Solutions

VIEX es un proyecto académico de Ingeniería en Sistemas Computacionales orientado a la creación de una plataforma turística asistida por inteligencia artificial. Su alcance inicial se centra en la Comarca Lagunera y contempla una aplicación móvil para viajeros, servicios de backend y, en una etapa posterior, un portal web para empresas del sector turístico.

Este repositorio se utiliza exclusivamente para el desarrollo del software. La evidencia académica, las minutas y otros materiales administrativos se conservan fuera del repositorio.

## Problema y contexto

VIEX aborda la dispersión de herramientas e información durante la planificación turística, la dificultad para personalizar itinerarios según preferencias, tiempo y presupuesto, y el control del gasto durante el viaje. También busca atender la limitada visibilidad de experiencias y comercios locales. La definición funcional todavía está en desarrollo, por lo que las capacidades planificadas no deben interpretarse como requisitos técnicos terminados ni como funcionalidades implementadas.

## Objetivo

Construir de manera incremental una plataforma turística con una aplicación móvil en Flutter como componente principal para viajeros. Las integraciones con servicios externos y el portal web B2B se incorporarán únicamente cuando el equipo defina sus requisitos y correspondan al sprint activo.

## Alcance del producto

El alcance general propuesto contempla:

- Una aplicación móvil en Flutter para viajeros.
- Un backend basado en Supabase para datos, autenticación y almacenamiento.
- Funciones relacionadas con inteligencia artificial mediante Gemini.
- Mapas y rutas mediante Mapbox.
- Un portal web B2B desarrollado con Next.js y Tailwind CSS.
- Stripe en modo de pruebas para funciones de pago que se definan posteriormente.
- Capacidades futuras relacionadas con itinerarios, presupuesto, misiones, geofencing y cupones QR.

Estas integraciones y capacidades forman parte de la planeación general. Su inclusión aquí no confirma que estén implementadas ni que sus contratos técnicos hayan sido definidos.

## Estado actual

| Componente o capacidad | Estado | Evidencia actual |
| --- | --- | --- |
| Proyecto móvil Flutter para Android | Verificado | Existe el proyecto `Mobile/` y conserva la aplicación de contador generada por Flutter. |
| Estructura académica de `lib/` | Verificado | Existen `models/`, `views/`, `controllers/` y `services/`; no contienen implementación propia y conservan únicamente `.gitkeep` para preservar la estructura en Git. |
| Navegación con `go_router` | Dependencia preparada | `go_router` está declarado y resuelto, pero todavía no se utiliza en el código. |
| Consumo HTTP | Dependencia preparada | `http` está declarado y resuelto, pero todavía no existe una integración de API. |
| Pruebas automatizadas | Base generada | Solo existe la prueba predeterminada del contador de Flutter. |
| Supabase | Planificado | No hay integración, configuración ni esquema implementado en el repositorio. |
| Gemini | Planificado | No hay integración implementada ni contrato de servicio definido. |
| Mapbox | Planificado | No hay integración implementada ni configuración de mapas. |
| Next.js y Tailwind CSS | Planificado | El portal web B2B aún no existe en el repositorio. |
| Stripe | Planificado | No hay integración de pagos implementada. |
| Autenticación, GPS, itinerarios, presupuesto, misiones, geofencing y cupones QR | Planificado | No existe implementación comprobable en el estado actual. |

## Tecnologías verificadas en el repositorio

- Flutter 3.47.5, canal stable.
- Dart 3.13.4.
- Proyecto Android con Android SDK 36.
- `go_router` 18.0.1 como dependencia preparada para navegación.
- `http` 1.6.0 como dependencia preparada para consumo de servicios HTTP.
- `flutter_test` y `flutter_lints` para pruebas y análisis estático.
- Git como control de versiones local.

## Tecnologías planificadas

- Supabase con PostgreSQL, Auth y Storage.
- Gemini para funciones relacionadas con inteligencia artificial.
- Mapbox para mapas y rutas.
- Next.js y Tailwind CSS para el portal web B2B.
- Stripe en modo de pruebas.

La selección general de estas tecnologías forma parte de la propuesta del proyecto. Su configuración, alcance y contratos de integración siguen pendientes hasta que sean definidos e implementados.

## Estructura actual del repositorio

```text
Viex/
├── Mobile/
│   ├── android/
│   ├── lib/
│   │   ├── controllers/
│   │   ├── models/
│   │   ├── services/
│   │   ├── views/
│   │   └── main.dart
│   ├── test/
│   ├── pubspec.yaml
│   └── pubspec.lock
├── docs/
│   └── development/
├── scripts/
│   ├── README.md
│   └── verify-mobile.ps1
├── .gitignore
├── CONTRIBUTING.md
└── README.md
```

La arquitectura académica obligatoria asigna las siguientes responsabilidades generales:

- `models/`: estructuras y representaciones de datos.
- `views/`: interfaces y pantallas de la aplicación.
- `controllers/`: coordinación entre la interfaz, los datos y la lógica de interacción.
- `services/`: acceso a servicios externos, APIs y fuentes de datos.
- `main.dart`: punto de entrada de la aplicación Flutter.

Estas responsabilidades describen la organización acordada; no implican que ya existan clases o funcionalidades dentro de las carpetas.

## Aplicación móvil

`Mobile/` contiene el proyecto Flutter existente. En su estado actual:

- Está orientado principalmente a Android.
- Conserva la pantalla de contador predeterminada de Flutter.
- Incluye la estructura académica requerida bajo `lib/`.
- Tiene declaradas las dependencias base de navegación y consumo HTTP.
- No contiene autenticación real ni integraciones con Supabase, Gemini, Mapbox o Stripe.
- No contiene todavía funcionalidades propias de VIEX verificables.

## Requisitos de desarrollo

Para trabajar con la línea base actual se requiere:

- Windows 11 o un entorno compatible con Flutter para Android.
- Flutter 3.47.5 stable.
- Dart 3.13.4, incluido con Flutter y sin necesidad de una instalación independiente para este proyecto.
- Android SDK 36 y herramientas de compilación compatibles.
- Un dispositivo Android físico o un emulador configurado.
- Git.

Visual Studio Code es el editor principal del proyecto. Android Studio se utiliza principalmente para administrar el SDK, las herramientas y los emuladores de Android.

## Inicio rápido

Desde la raíz del repositorio:

```powershell
cd Mobile
flutter pub get
flutter analyze
flutter test
flutter run
```

`flutter run` requiere un dispositivo compatible disponible. Para el objetivo actual del proyecto debe seleccionarse un dispositivo Android físico o un emulador Android.

## Verificación del proyecto

Para realizar una comprobación general reproducible de Mobile desde la raíz del repositorio:

```powershell
.\scripts\verify-mobile.ps1
```

El script es un harness local, no un sistema de CI/CD. Las siguientes comprobaciones también pueden ejecutarse individualmente sin asumir que una funcionalidad futura ya está terminada:

```powershell
cd Mobile
flutter --version
flutter pub get
flutter analyze
flutter test
flutter devices
flutter build apk --debug
```

Una tarea solo debe considerarse completada cuando exista evidencia reproducible de su funcionamiento. La presencia de una dependencia o de una carpeta vacía no demuestra una integración funcional.

## Seguridad

- No almacenar secretos, contraseñas, tokens, claves privadas ni credenciales dentro del repositorio.
- No incrustar secretos de Gemini, Supabase u otros servicios directamente en la aplicación Flutter o en el APK.
- Distinguir entre configuraciones públicas permitidas para clientes y secretos que deben permanecer en servicios del lado servidor.
- Utilizar archivos de ejemplo sin valores reales cuando en el futuro se documente la configuración de variables de entorno.
- Revisar los cambios antes de compartirlos para evitar la exposición accidental de información sensible.

## Colaboración

La estrategia formal de ramas todavía está pendiente de acuerdo por parte del equipo. Como flujo conceptual para una etapa posterior, los cambios pueden prepararse en ramas temporales con nombres descriptivos, revisarse por otro integrante y después integrarse en `main`. Este planteamiento no establece todavía Git Flow, trunk-based development ni una convención definitiva.

Las guías de contribución, revisión y nomenclatura ya están documentadas; el flujo descrito continúa como propuesta y deberá revisarse con el equipo antes de convertirse en una política formal. Hasta entonces, los cambios deben mantenerse pequeños, verificables y limitados al objetivo del sprint correspondiente.

## Estado de la documentación

La documentación técnica disponible incluye:

- [Guía de contribución](CONTRIBUTING.md).
- [README de Mobile](Mobile/README.md).
- [Preparación del entorno en Windows](docs/development/setup-windows.md).
- [Flujo de trabajo con Git y GitHub](docs/development/git-workflow.md).
- [Estado técnico actual](docs/development/current-state.md).
- [Arquitectura actual](docs/development/architecture.md).
- [Registro de decisiones técnicas](docs/development/decisions.md).
- [Scripts de desarrollo](scripts/README.md), incluido el harness local `scripts/verify-mobile.ps1`.

Los documentos académicos, evidencias de sprint, minutas y materiales administrativos se gestionan fuera de este repositorio de desarrollo.

## Limitaciones actuales

- La aplicación móvil aún corresponde a la plantilla inicial de Flutter.
- Las carpetas de la arquitectura académica todavía no contienen implementación.
- La navegación y el consumo HTTP no están conectados al código de la aplicación.
- No existe en el repositorio evidencia verificable de un backend, un esquema de datos ejecutable o una autenticación integrada.
- No existe portal web B2B en el repositorio.
- No existe en el repositorio evidencia verificable de integraciones implementadas con Supabase, Gemini, Mapbox o Stripe.
- No existen actualmente contratos de API versionados y verificables en el repositorio, no hay modelos de dominio implementados en `Mobile/` y no existen flujos funcionales completos verificables en código. Esta observación no niega la existencia de diseños o documentación académica fuera del repositorio.
- La estrategia de ramas y el proceso formal de revisión siguen pendientes de decisión del equipo.
- Existe un harness local de verificación para Mobile; todavía no existe CI/CD.
