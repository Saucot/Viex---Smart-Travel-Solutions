# VIEX Mobile

## Descripción

`Mobile/` es el módulo Flutter destinado al frente móvil de VIEX – Smart Travel Solutions. La plataforma inicial de desarrollo es Android y el entregable previsto contempla un APK.

Este documento describe la línea base técnica actualmente versionable en el módulo. No sustituye una guía completa para instalar Flutter, Git o las herramientas de Android desde cero.

## Estado actual

El módulo cuenta con una integración técnica base de Mapbox verificada en Android. Esta base permite iniciar `MapWidget` y visualizar cartografía, pero no representa la pantalla final de mapas de VIEX.

| Elemento | Estado verificable en `Mobile/` |
| --- | --- |
| Aplicación | `lib/main.dart` configura el token público local de Mapbox e inicia la vista técnica `MapView`. |
| Pruebas | `test/widget_test.dart` comprueba únicamente que `MapView` es un widget de Flutter; no prueba red ni carga cartográfica. |
| Arquitectura académica | `views/` contiene la vista técnica `map_view.dart`; `models/`, `controllers/` y `services/` continúan sin implementación propia y conservan únicamente `.gitkeep`. |
| Navegación | `go_router` está instalado, pero no se utiliza en el código actual. |
| Consumo HTTP | `http` está instalado, pero no existe una integración de API en el código actual. |
| Mapbox | La integración base con `MapWidget` está implementada y fue verificada manualmente en un emulador Android. |
| Funcionalidades de VIEX | No existen todavía itinerarios, GPS ni un diseño final de la pantalla de mapa. |

El código actual de `Mobile/` no contiene integraciones de autenticación, Supabase, Gemini o Stripe. Tampoco contiene implementación de itinerarios, GPS, geofencing, presupuesto, misiones o cupones QR.

## Entorno probado

La línea base ha sido verificada en el siguiente entorno:

| Componente | Versión o uso verificado |
| --- | --- |
| Sistema operativo | Windows 11 |
| Flutter | 3.47.5 stable |
| Dart | 3.13.4 |
| Android SDK | 36 |
| Android Platform | 36 |
| Android Build Tools | 36.0.0 |
| Android NDK | 28.2.13676358 |
| Verificación Mapbox | Emulador Pixel 7 con Android 16 / API 36 |
| Editor principal | Visual Studio Code |
| Herramientas Android | Android Studio para administrar el SDK, las herramientas, los emuladores y el JDK |

Estas versiones describen el entorno probado; no pretenden establecer que sea el único entorno compatible. La configuración Android del proyecto obtiene `compileSdk`, `targetSdk` y `ndkVersion` de los valores proporcionados por Flutter. Para Flutter 3.47.5, los valores verificados son Android 36 y NDK 28.2.13676358.

Visual Studio para desarrollo de escritorio en Windows no es un requisito actual. Flutter Desktop para Windows tampoco forma parte del objetivo vigente.

## Requisitos para trabajar con Mobile

Se requiere, como base:

- Flutter 3.47.5 stable.
- Dart 3.13.4, incluido con Flutter y sin instalación independiente para este proyecto.
- Android SDK y Android Platform 36.
- Android Build Tools 36.0.0.
- Android NDK 28.2.13676358.
- Un dispositivo Android físico o un emulador compatible.
- Visual Studio Code como editor recomendado para el flujo actual.
- Android Studio para gestionar las herramientas de Android, el JDK y los emuladores.

## Estructura

La arquitectura académica obligatoria bajo `lib/` es:

```text
lib/
├── models/
├── views/
├── controllers/
├── services/
└── main.dart
```

Responsabilidades generales:

- `models/`: representaciones y estructuras de datos.
- `views/`: interfaces y pantallas.
- `controllers/`: coordinación entre la interfaz, los datos y la lógica de interacción.
- `services/`: acceso a APIs, servicios externos y fuentes de datos.
- `main.dart`: punto de entrada de Flutter.

Las cuatro carpetas existen actualmente. `views/` contiene `map_view.dart` como vista técnica mínima de Mapbox; `models/`, `controllers/` y `services/` conservan únicamente `.gitkeep`. Estos archivos de preservación no son código ni implican que exista funcionalidad.

## Dependencias actuales

Las versiones siguientes están resueltas en `pubspec.lock`:

| Dependencia | Versión | Estado actual |
| --- | --- | --- |
| Flutter SDK | Incluida con Flutter | Base del módulo móvil. |
| `cupertino_icons` | 1.0.9 | Dependencia directa de iconos; está declarada con la restricción `^1.0.8`. |
| `go_router` | 18.0.1 | Preparada para navegación; todavía no se utiliza en el código actual. |
| `http` | 1.6.0 | Preparada para consumo HTTP; todavía no existe una integración de API. |
| `mapbox_maps_flutter` | 2.26.0 | Integración técnica base de mapas; la versión permanece fijada exactamente por compatibilidad con el entorno Android actual. |
| `flutter_test` | Incluida con Flutter | Marco de pruebas; comprueba la construcción de `MapView` como widget, sin acceder a red ni utilizar tokens. |
| `flutter_lints` | 6.0.0 | Reglas de análisis estático activadas mediante `analysis_options.yaml`. |

La presencia de una dependencia no demuestra que la funcionalidad correspondiente esté implementada.

## Restaurar dependencias

Ejecutar desde la carpeta `Mobile/`:

```powershell
flutter pub get
```

Este comando resuelve y restaura las dependencias declaradas en `pubspec.yaml`, respetando las versiones compatibles registradas por el proyecto.

## Análisis estático

Ejecutar desde la carpeta `Mobile/`:

```powershell
flutter analyze
```

El análisis estático revisa el código Dart conforme a las reglas configuradas y reporta errores o advertencias sin ejecutar la aplicación.

## Pruebas

Ejecutar desde la carpeta `Mobile/`:

```powershell
flutter test
```

Actualmente existe una prueba pequeña que comprueba que `MapView` es un widget de Flutter. Superarla no demuestra que la cartografía cargue por red; esa comprobación se realizó manualmente en un emulador Android.

## Dispositivos y emuladores

Ejecutar desde la carpeta `Mobile/`:

```powershell
flutter devices
flutter emulators
```

`flutter devices` muestra los dispositivos que Flutter puede utilizar en ese momento. `flutter emulators` muestra los emuladores configurados que pueden iniciarse. El flujo actual debe utilizar un dispositivo Android físico o un emulador Android.

## Ejecutar la aplicación

Con un dispositivo o emulador Android disponible y un token público de Mapbox proporcionado localmente, ejecutar desde la carpeta `Mobile/`:

```powershell
flutter run --dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO>
```

El comando compila e inicia la aplicación en un destino compatible. `<TOKEN_PUBLICO>` debe sustituirse localmente y nunca debe escribirse en el repositorio. El desarrollo actual está orientado a Android.

## Generar APK de depuración

Ejecutar desde la carpeta `Mobile/`:

```powershell
flutter build apk --debug
```

Este comando produce una compilación Android de desarrollo para depuración y verificación técnica. No equivale al APK release final ni valida una configuración futura de firma para distribución.

## Verificación manual básica

Desde la carpeta `Mobile/`, la secuencia manual recomendada para comprobar la línea base es:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Cada comando debe finalizar correctamente antes de considerar verificada la línea base. Esta secuencia manual continúa disponible para comprobar o diagnosticar pasos individuales.

## Harness local

El repositorio incluye `../scripts/verify-mobile.ps1` para ejecutar la secuencia general de verificación de Mobile. Desde la raíz del repositorio:

```powershell
.\scripts\verify-mobile.ps1
```

Este harness local ejecuta la restauración de dependencias, el análisis, las pruebas y la compilación del APK debug. Su verificación documentada de la línea base del 2026-10-08 finalizó con `PASS`; para el cierre de Mapbox, esas cuatro comprobaciones se ejecutaron individualmente. `flutter run` no forma parte del harness; la integración base de Mapbox fue verificada manualmente en un emulador Pixel 7 con Android 16 / API 36.

Las verificaciones individuales anteriores permanecen disponibles para revisar pasos concretos. El harness no constituye CI/CD.

## Seguridad

- No introducir secretos, tokens o claves privadas dentro del código Dart.
- No incrustar credenciales privadas en el APK.
- Proporcionar el token público de Mapbox únicamente de forma local mediante `--dart-define=ACCESS_TOKEN=...`.
- No versionar el valor real del token público de Mapbox ni imprimirlo en salidas o documentación.
- Distinguir la configuración pública permitida para el cliente de los secretos que deben permanecer en servicios del lado servidor.
- No versionar archivos de credenciales, keystores privados ni claves de firma.

## Limitaciones actuales

- `MapView` es una base técnica verificada, no el diseño final de la pantalla de mapa de VIEX.
- `models/`, `controllers/` y `services/` no contienen implementación propia; conservan únicamente `.gitkeep` para preservar su estructura en Git.
- `go_router` está instalado, pero no se utiliza.
- `http` está instalado, pero no existe una integración de API.
- La prueba automatizada no realiza solicitudes de red ni demuestra la carga de cartografía real.
- No hay autenticación ni integraciones con Supabase, Gemini o Stripe en el código actual de `Mobile/`.
- No hay implementación de itinerarios, GPS, geofencing, presupuesto, misiones o cupones QR en el código actual de `Mobile/`.
- Existen advertencias de compatibilidad relacionadas con el plugin Kotlin clásico y componentes Android de Mapbox; no provocaron un cierre durante la verificación y deben reevaluarse antes de actualizar Flutter, AGP o Mapbox.

## Próximos pasos

Las funcionalidades se incorporarán de forma incremental según el sprint vigente, los requisitos aprobados y las decisiones tomadas por el equipo. Este documento no establece cuál será la siguiente implementación.
