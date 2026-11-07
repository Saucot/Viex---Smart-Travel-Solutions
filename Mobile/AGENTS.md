# Instrucciones para VIEX Mobile

Estas instrucciones complementan las de la [raíz del repositorio](../AGENTS.md) y se aplican al módulo Flutter.

## Fuentes de contexto

- Consulta la [guía de Mobile](README.md) para ejecución, compilación y pruebas, y la [arquitectura](../docs/development/architecture.md) para ubicar las responsabilidades de cada capa.
- Contrasta el código y Git con el [estado técnico](../docs/development/current-state.md) y las [decisiones](../docs/development/decisions.md). Distingue la implementación integrada del trabajo en otras ramas y de las propuestas o los reportes anteriores.
- Revisa la [guía de scripts](../scripts/README.md) antes de elegir el harness.

## Arquitectura e implementación

- Conserva la estructura académica de D-001 dentro de Mobile: `lib/models/`, `lib/views/`, `lib/controllers/`, `lib/services/` y `lib/main.dart`. Sustituirla por MVVM, Clean Architecture, Bloc Architecture u otra organización requiere una decisión aprobada.
- Identifica el objetivo concreto y lee el código y las pruebas relacionados antes de editar. Reutiliza los componentes existentes y evita refactorizaciones ajenas al cambio.
- Basa tablas, endpoints, modelos, pantallas, contratos y requisitos en evidencia. Si falta una definición, señálala como pendiente.
- Antes de incorporar un paquete o actualizar herramientas, demuestra la necesidad y comprueba la compatibilidad con el proyecto.

## Seguridad

- Mantén fuera del código, Git y APK las contraseñas, JWT de sesión, claves privadas, credenciales de servicio y demás secretos. Usa solo la configuración pública permitida para el cliente y conserva los secretos del lado servidor.
- Las integraciones directas con servicios privados requieren autorización expresa.

## Verificación y documentación

- Según el cambio y la autorización, selecciona `flutter analyze`, `flutter test`, `flutter build apk --debug`, el harness o una comprobación manual en Android. Consulta en la [guía de Mobile](README.md) los comandos de ejecución y compilación con configuración pública.
- Usa el harness solo cuando corresponda la secuencia completa, que incluye resolución de dependencias y compilación. Una compilación debug y una ejecución en Android aportan evidencias distintas.
- Indica qué se implementó, qué se integró según Git y qué se verificó. Separa pruebas automatizadas, pruebas físicas, comprobaciones remotas y resultados históricos. Sustenta cada afirmación con su evidencia.
- Actualiza la documentación cuando el cambio lo justifique y esté autorizado. El cronograma por sí solo no acredita el cierre de una tarea o sprint. Los datos temporales pertenecen al estado técnico.
