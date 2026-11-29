---
name: viex-context
description: >-
  Reconstructs the verified current state of VIEX Mobile from real code, Git history,
  local working-tree changes, and project documentation. Activate at the start of a new
  session, before planning a phase, or whenever there is doubt about what is implemented,
  pending, or outdated in docs.
---

# VIEX Context — Reconstrucción del estado real

## Cuándo activar

- Al iniciar trabajo en un módulo de `Mobile/` que no se ha inspeccionado en la conversación actual.
- Antes de proponer un plan de implementación o auditoría.
- Cuando exista sospecha de desfase entre el código fuente y `docs/development/current-state.md`, `docs/development/decisions.md` o `Mobile/README.md`.

## Procedimiento especializado

1. **Inspeccionar Git en solo lectura:** ejecutar `git status --short --branch`, `git log -n 8 --oneline` y `git stash list` para conocer rama activa, `HEAD`, cambios locales sin commit y stashes que deben preservarse.
2. **Contrastar la composición real de `Mobile/`:** leer `Mobile/lib/main.dart` (rutas de `buildViexRouter`, servicios instanciados y controladores en `_MyAppState`) y `Mobile/pubspec.yaml` (dependencias y restricciones fijadas como `mapbox_maps_flutter: 2.26.0`).
3. **Cruzar con las fuentes de verdad documentales (en orden):**
   - `docs/development/current-state.md`
   - `docs/development/decisions.md` (D-001 a D-013 y sección de pendientes)
   - `Mobile/README.md` y `docs/development/architecture.md`
   - `docs/development/system-architecture.md` (límites Mobile/Web/Backend)
4. **Identificar discrepancias reales:** listar explícitamente dónde el código actual o `Mobile/android/app/build.gradle.kts` difieren de la documentación sin editar documentación obsoleta fuera de alcance.
5. **Revisar contratos externos en solo lectura (si aplica):** cuando la tarea involucre B2B o Backend, comparar la rama activa contra `origin/main` vía `git log origin/main -n 10 --oneline` o `git show origin/main:<ruta>` sin cambiar de rama ni integrar.

## Fuentes relevantes

- `Mobile/lib/main.dart`
- `Mobile/pubspec.yaml` y `Mobile/android/app/build.gradle.kts`
- `docs/development/current-state.md`
- `docs/development/decisions.md`
- `docs/development/architecture.md` y `docs/development/system-architecture.md`
- `Mobile/README.md`

## Restricciones

- Modo estrictamente de solo lectura: no modificar código fuente, documentación ni ejecutar comandos Git de escritura.
- No leer archivos de credenciales (`.env`, `key.properties`, keystores, secretos).
- No tratar propuestas académicas, ramas no integradas ni reportes históricos como funcionalidad verificada en `HEAD`.

## Criterios de aceptación

- Toda afirmación distingue: **implementado en código**, **integrado en rama**, **verificado con dobles**, **verificado física/remotamente** y **pendiente/propuesto**.
- Se reportan rama, `HEAD`, cambios locales relevantes y contradicciones documentales encontradas.

## Formato de entrega

Entregar un resumen conciso con:
1. Rama, `HEAD`, cambios locales y estado de stashes.
2. Inventario funcional relevante a la tarea (con enlaces `file:///` a los archivos verificados).
3. Decisiones confirmadas aplicables (p. ej. D-001, D-010, D-012, D-013).
4. Contradicciones documentales detectadas y bloqueos/pendientes reales.
