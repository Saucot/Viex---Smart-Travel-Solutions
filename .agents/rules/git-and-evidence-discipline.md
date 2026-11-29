---
trigger: always_on
description: "Disciplina permanente de administración exclusiva de Git por el usuario, reporte estricto de resultados reales y clasificación de evidencia en VIEX."
---

# Disciplina de evidencia, Git y documentación

Complementa a `AGENTS.md` sin duplicar su listado operativo: el usuario administra Git de forma exclusiva (solo operaciones de lectura salvo autorización explícita) y todo reporte debe basarse exclusivamente en resultados reales observados.

## Matriz obligatoria de evidencia

Clasificar explícitamente cada afirmación según `docs/quality/verification-and-acceptance.md`:

1. **Implementado en código:** existe en archivos verificados de un SHA o cambios locales.
2. **Integrado en rama base:** confirmado en historial Git (`git log` / merge).
3. **Verificado con pruebas automatizadas:** `flutter analyze --no-pub` / `flutter test --no-pub` con dobles; declarar explícitamente qué dependencias fueron simuladas.
4. **Verificado físicamente en Android:** dispositivo o emulador identificado, permisos y perfil `--dart-define`.
5. **Verificado con servicios remotos:** entorno, cuenta/datos autorizados y resultado observado.

## Control documental y de Git

- No reconciliar masivamente `docs/development/current-state.md`, `docs/development/decisions.md` o `Mobile/README.md` salvo que la tarea lo autorice explícitamente; reportar contradicciones detectadas para su atención dedicada.
- No promover convenciones observadas en ramas recientes (por ejemplo `feat/` frente a `feature/` en D-009) a decisiones formales sin confirmación explícita del usuario.
- Al cerrar cualquier tarea con ediciones, comprobar `git status --short` y `git diff --check` para verificar que no se alteraron archivos ajenos al alcance ni los stashes históricos.
