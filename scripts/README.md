# Scripts de desarrollo de VIEX

## Propósito

Esta carpeta contiene utilidades locales versionadas para apoyar el desarrollo y la verificación técnica de VIEX. Actualmente solo incluye `verify-mobile.ps1`; no representa una plataforma completa de automatización.

## `verify-mobile.ps1`

El script verifica de manera reproducible la línea base disponible en `Mobile/`.

Ejecuta como comprobaciones informativas:

- `flutter --version`
- `flutter doctor -v`
- `flutter devices`

El diagnóstico y la consulta de dispositivos aportan contexto. Sus advertencias o la ausencia de un dispositivo Android no hacen fallar automáticamente el harness.

Ejecuta como comprobaciones obligatorias:

1. `flutter pub get`
2. `flutter analyze`
3. `flutter test`
4. `flutter build apk --debug`

Las cuatro comprobaciones obligatorias determinan el resultado global.

## Cómo ejecutarlo

Desde la raíz del repositorio:

```powershell
.\scripts\verify-mobile.ps1
```

El script calcula la raíz del repositorio a partir de su propia ubicación. No depende del directorio desde el que se invoque ni de la ruta donde cada integrante haya colocado VIEX.

## Resultados

- Exit code `0`: todas las comprobaciones obligatorias finalizaron correctamente.
- Exit code distinto de `0`: falló una condición previa o una comprobación obligatoria.

Un resultado `PASS` confirma únicamente la línea base que existe actualmente en Mobile. No demuestra que las funcionalidades futuras de VIEX estén implementadas.

## Ejecución interactiva

El script no ejecuta `flutter run`. La ejecución interactiva debe comprobarse manualmente cuando exista un dispositivo Android físico o un emulador disponible.

## Artefactos generados

Los comandos de Flutter pueden crear o actualizar:

- `Mobile/build/`
- `Mobile/.dart_tool/`
- `Mobile/android/.gradle/`
- El APK de depuración bajo `Mobile/build/`

Estos artefactos deben permanecer ignorados y no deben versionarse.

## Alcance

`verify-mobile.ps1` es un harness local. No constituye CI, CD, GitHub Actions, un servidor de integración ni un pipeline remoto.
