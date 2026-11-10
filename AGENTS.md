# Instrucciones para VIEX

VIEX – Smart Travel Solutions es un proyecto académico con una aplicación Flutter en `Mobile/` y un portal B2B en `Web/`. Consulta el [README principal](README.md) para ubicar los componentes.

## Antes de editar

- Comprueba la raíz, la rama activa, `HEAD`, los worktrees y el estado de los archivos con las consultas de la [guía Git](docs/development/git-workflow.md#identificar-el-repositorio-y-la-rama). Protege los cambios locales existentes y detente si la raíz, la rama o el alcance no coinciden con la tarea.
- Usa el código y Git para determinar qué está implementado y qué se integró. Consulta el [estado técnico](docs/development/current-state.md) para evidencias, limitaciones y pendientes, y el [registro de decisiones](docs/development/decisions.md) para acuerdos aprobados. Distingue hechos verificados, decisiones confirmadas, propuestas y pendientes.
- Para tareas Flutter iniciadas desde la raíz, lee [las instrucciones de Mobile](Mobile/AGENTS.md) antes de modificar ese módulo.

## Alcance y colaboración

- Mantén los cambios pequeños, revisables y vinculados al objetivo. Limita el trabajo a los módulos autorizados. Una tarea de Mobile requiere autorización expresa para intervenir en Web, Backend o Vercel.
- Sigue la [guía de contribución](CONTRIBUTING.md) y [D-009](docs/development/decisions.md#d-009--flujo-git-colaborativo). Trabaja en ramas temporales e integra a `main` mediante Pull Request con al menos una aprobación de otro integrante.
- Deja los commits, el push, la apertura de PR, los merges, la eliminación de ramas y las operaciones destructivas a la persona responsable, salvo autorización expresa para la acción concreta.
- Antes de proponer la publicación, revisa el diff y el estado Git para detectar secretos, archivos generados y cambios ajenos al alcance.
