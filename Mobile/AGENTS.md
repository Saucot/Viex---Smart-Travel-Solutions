# Instrucciones complementarias para VIEX Mobile

Este archivo complementa a [AGENTS.md](../AGENTS.md) de la raíz y permanece compatible con múltiples herramientas de asistencia para el módulo Flutter (`Mobile/`).

## Referencias específicas del módulo

- [Mobile/README.md](README.md): perfiles `--dart-define`, ejecución en Android, compilación de APK debug y comprobaciones manuales.
- [docs/development/architecture.md](../docs/development/architecture.md): responsabilidades de cada capa y flujos funcionales del cliente.
- [scripts/README.md](../scripts/README.md): cuándo usar `scripts/verify-mobile.ps1` frente a comandos puntuales.
- [docs/quality/verification-and-acceptance.md](../docs/quality/verification-and-acceptance.md): separación entre evidencia automatizada, física y remota.

## Reglas técnicas específicas de Flutter en VIEX

- Conservar estrictamente D-001 (`lib/models/`, `lib/views/`, `lib/controllers/`, `lib/services/`, `lib/main.dart`).
- Respetar D-010: `mapbox_maps_flutter` permanece fijado en `2.26.0` sin operador de rango salvo verificación explícita de compatibilidad Android/Gradle/Kotlin.
- Respetar D-012 y D-013: aislar estado en memoria por identidad de sesión (`AuthUser.id` / `sessionRevision`), cancelar operaciones asíncronas obsoletas y no transferir progreso anónimo al iniciar sesión.
- Reutilizar los controladores, servicios, fixtures (`test/fixtures/`) y componentes visuales existentes (`views/widgets/viex_ui.dart`, `views/widgets/natural_ui.dart`) antes de crear nuevos.
- No aprobar coordenadas de actividades ni inventar datos turísticos o comerciales; etiquetar explícitamente cualquier dato de demostración.
- Preferir `flutter analyze --no-pub` y `flutter test --no-pub` para iteraciones rápidas; usar `scripts/verify-mobile.ps1` o `flutter build apk --debug` cuando el cambio afecte dependencias, manifiestos, Gradle o empaquetado Android.
