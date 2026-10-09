# VIEX Mobile

## Descripción

`Mobile/` es el módulo Flutter destinado al frente móvil de VIEX – Smart Travel Solutions. La plataforma inicial de desarrollo es Android y el entregable previsto contempla un APK.

Este documento describe la línea base técnica actualmente versionable en el módulo. No sustituye una guía completa para instalar Flutter, Git o las herramientas de Android desde cero.

## Estado actual

El módulo todavía corresponde a la línea base inicial generada por Flutter.

| Elemento | Estado verificable en `Mobile/` |
| --- | --- |
| Aplicación | `lib/main.dart` conserva la aplicación de contador predeterminada de Flutter. |
| Pruebas | `test/widget_test.dart` conserva la prueba predeterminada del contador. |
| Arquitectura académica | Las carpetas `models/`, `views/`, `controllers/` y `services/` existen sin implementación propia; cada una conserva únicamente `.gitkeep` para preservar la carpeta en Git. |
| Navegación | `go_router` está instalado, pero no se utiliza en el código actual. |
| Consumo HTTP | `http` está instalado, pero no existe una integración de API en el código actual. |
| Funcionalidades de VIEX | No hay pantallas funcionales propias de VIEX implementadas en el código actual. |

El código actual de `Mobile/` no contiene integraciones de autenticación, Supabase, Gemini, Mapbox o Stripe. Tampoco contiene implementación de GPS, geofencing, presupuesto, misiones o cupones QR.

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

Las cuatro carpetas existen actualmente sin implementación propia. Cada una contiene únicamente `.gitkeep` para preservar su presencia en Git; estos archivos no son código ni implican que exista funcionalidad. Esta descripción define su responsabilidad prevista.

## Dependencias actuales

Las versiones siguientes están resueltas en `pubspec.lock`:

| Dependencia | Versión | Estado actual |
| --- | --- | --- |
| Flutter SDK | Incluida con Flutter | Base del módulo móvil. |
| `cupertino_icons` | 1.0.9 | Dependencia directa de iconos; está declarada con la restricción `^1.0.8`. |
| `go_router` | 18.0.1 | Preparada para navegación; todavía no se utiliza en el código actual. |
| `http` | 1.6.0 | Preparada para consumo HTTP; todavía no existe una integración de API. |
| `flutter_test` | Incluida con Flutter | Marco de pruebas; actualmente se usa únicamente en la prueba predeterminada del contador. |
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

Actualmente solo existe la prueba predeterminada del contador en `test/widget_test.dart`. Superarla verifica esa línea base, no funcionalidades propias de VIEX.

## Dispositivos y emuladores

Ejecutar desde la carpeta `Mobile/`:

```powershell
flutter devices
flutter emulators
```

`flutter devices` muestra los dispositivos que Flutter puede utilizar en ese momento. `flutter emulators` muestra los emuladores configurados que pueden iniciarse. El flujo actual debe utilizar un dispositivo Android físico o un emulador Android.

## Ejecutar la aplicación

Con un dispositivo o emulador Android disponible, ejecutar desde la carpeta `Mobile/`:

```powershell
flutter run
```

El comando compila e inicia la aplicación en un destino compatible. El desarrollo actual está orientado a Android.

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

Este harness local ejecuta la restauración de dependencias, el análisis, las pruebas y la compilación del APK debug. La ejecución verificada del 2026-10-08 finalizó con `PASS`; `flutter run` no se ejecutó y continúa siendo una comprobación manual cuando exista un destino Android disponible.

Las verificaciones individuales anteriores permanecen disponibles para revisar pasos concretos. El harness no constituye CI/CD.

## Seguridad

- No introducir secretos, tokens o claves privadas dentro del código Dart.
- No incrustar credenciales privadas en el APK.
- Distinguir la configuración pública permitida para el cliente de los secretos que deben permanecer en servicios del lado servidor.
- No versionar archivos de credenciales, keystores privados ni claves de firma.
- No asumir variables de entorno que todavía no hayan sido definidas para el módulo.

## Limitaciones actuales

- `main.dart` conserva la aplicación de contador predeterminada de Flutter.
- Las carpetas de la arquitectura académica no contienen implementación propia; conservan únicamente `.gitkeep` para preservar su estructura en Git.
- `go_router` está instalado, pero no se utiliza.
- `http` está instalado, pero no existe una integración de API.
- La única prueba actual corresponde al contador predeterminado.
- No hay pantallas funcionales propias de VIEX en el código actual.
- No hay autenticación ni integraciones con Supabase, Gemini, Mapbox o Stripe en el código actual de `Mobile/`.
- No hay implementación de GPS, geofencing, presupuesto, misiones o cupones QR en el código actual de `Mobile/`.
- `flutter run` no forma parte del harness local y continúa pendiente de comprobación manual con un destino Android disponible.

## Próximos pasos

Las funcionalidades se incorporarán de forma incremental según el sprint vigente, los requisitos aprobados y las decisiones tomadas por el equipo. Este documento no establece cuál será la siguiente implementación.
