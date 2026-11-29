---
name: viex-qa
description: >-
  Runs and structures VIEX Mobile verification across static analysis, automated tests,
  diff hygiene, APK debug builds, and Android/remote manual checklists without conflating
  mocked tests with physical or remote evidence. Activate when validating changes before
  closing a task, preparing PR evidence, or planning Android testing.
---

# VIEX QA — Verificación escalonada y evidencia

## Cuándo activar

- Al validar cambios en `Mobile/` antes de cerrar una intervención o preparar un commit/PR.
- Al definir un plan de pruebas físicas en Android (emulador o teléfono) o de comprobación remota contra Supabase.
- Al redactar evidencia técnica conforme a `docs/quality/verification-and-acceptance.md`.

## Procedimiento especializado

1. **Seleccionar el nivel de verificación proporcional al cambio:**
   - **Nivel 1 — Iteración estándar de código Dart/Flutter (obligatorio tras editar `Mobile/`):**
     - `flutter analyze --no-pub` (desde `Mobile/`)
     - `flutter test --no-pub` (desde `Mobile/`, o pruebas focalizadas durante iteración + suite completa al cierre)
     - `git diff --check` (desde la raíz)
     - Nota Windows/Antigravity: en el sandbox por defecto de Windows, `flutter.bat` puede quedar retenido al acceder a `C:\src\flutter\bin\cache\lockfile`; verificar permisos del proyecto o solicitar ejecución autorizada sin desactivar controles de Git.
   - **Nivel 2 — Cambios en dependencias, Android/Gradle, manifiestos o empaquetado:**
     - Inspeccionar `scripts/README.md` y ejecutar `.\scripts\verify-mobile.ps1` o `flutter build apk --debug` con los `--dart-define` públicos correspondientes según `Mobile/README.md`.
   - **Nivel 3 — Validación física Android (manual por el usuario):**
     - Preparar checklist específico de dispositivo/emulador, perfil `--dart-define` (`ACCESS_TOKEN`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` o `SUPABASE_ANON_KEY`), permisos de cámara/ubicación y escenarios de modo invitado vs autenticado.
     - Para aislar GPS sin Mapbox/Supabase, indicar la sonda `flutter run -d "<ID_ANDROID>" -t test/manual/gps_android_probe.dart`.
   - **Nivel 4 — Validación remota (autorizada por el usuario):**
     - Separar explícitamente consultas reales a Supabase Auth/PostgREST/Edge Functions del comportamiento probado con `MockClient` o fakes locales.
2. **Revisar higiene del working tree:** ejecutar `git status --short` para confirmar que no se tocaron archivos ajenos al alcance ni artefactos generados (`Mobile/build/`, `.dart_tool/`).
3. **Registrar evidencia sin exagerar alcance:** usar los campos mínimos de `docs/quality/verification-and-acceptance.md` (escenario, rama/SHA, entorno, tipo de prueba, dobles usados, resultado real y limitaciones).

## Fuentes relevantes

- `docs/quality/verification-and-acceptance.md`
- `Mobile/README.md` (secciones *Verificación*, *APK debug* y *Comprobaciones manuales en Android*)
- `scripts/README.md` y `scripts/verify-mobile.ps1`
- `Mobile/test/manual/gps_android_probe.dart`

## Restricciones

- Nunca inventar conteos de pruebas ni reportar PASS sin salida real observada.
- Nunca debilitar aserciones o saltar pruebas legítimas para obtener verde.
- Nunca afirmar que una suite con dobles acredita RLS remoto, despliegue de Edge Functions, render nativo de Mapbox o recepción GPS en campo.
- Nunca incluir claves privadas, JWT reales, contraseñas ni coordenadas personales en reportes de evidencia.

## Criterios de aceptación

- Comandos ejecutados reportados literalmente con su resultado exacto.
- Distinción explícita entre **automatizado con dobles**, **físico Android pendiente/realizado** y **remoto pendiente/realizado**.
- Checklist manual accionable para el usuario cuando queden validaciones en dispositivo o contra Supabase.
