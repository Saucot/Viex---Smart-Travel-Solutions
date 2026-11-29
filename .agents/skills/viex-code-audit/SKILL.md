---
name: viex-code-audit
description: >-
  Performs structured read-only technical audits of VIEX Mobile code focusing on
  concurrency race conditions, session isolation D-012/D-013, widget lifecycle/disposal,
  navigation edge cases, security D-006, and test quality. Activate when auditing a phase,
  branch, or module before commit or PR.
---

# VIEX Code Audit — Auditoría técnica en solo lectura

## Cuándo activar

- Al auditar una fase completa (p. ej. Fase 04), una rama o un módulo de `Mobile/` antes de commit/PR.
- Al buscar defectos sutiles de concurrencia, fugas de sesión, ciclo de vida o cobertura de pruebas sin modificar código.

## Procedimiento especializado

1. **Delimitar el alcance real:** inspeccionar `git status --short` o los archivos objetivo y leer íntegros los archivos de `models/`, `services/`, `controllers/`, `views/`, `main.dart` y sus tests correspondientes.
2. **Revisar sistemáticamente las 7 dimensiones críticas de VIEX:**
   - **Aislamiento de sesiones (D-012 / D-013):** ¿se limpia todo estado en memoria, timers, distancias cacheadas, filtros y resultados al cerrar sesión o cambiar de usuario? ¿Se usa `AuthUser.id` / `sessionRevision` y nunca el JWT o datos sin verificar?
   - **Concurrencia y respuestas tardías:** ¿pueden dos llamadas solapadas (`refresh`, `load`, `obtainLocation`, `validate`) escribir estado de una petición obsoleta? ¿Se verifica `isCurrent()` / `_version` / `mounted` tras cada `await`?
   - **Ciclo de vida y fugas de recursos:** ¿todos los `addListener`, `RouteObserver`, `WidgetsBindingObserver`, `StreamSubscription`, `Timer`, `Cancelable` de Mapbox y `TextEditingController` se liberan en `dispose()`? ¿Se cancelan lecturas GPS o cámara al navegar fuera (`didPushNext` / `didPop`)?
   - **Navegación (`go_router`):** ¿qué ocurre con rutas directas (`/comercio/:id`, `/mapa?vista=general`, `/presupuesto?viaje=...`), cambios de sesión mientras un modal/bottom sheet está abierto, o `extra` ausente/inválido?
   - **Contratos Backend y manejo de errores:** ¿las columnas solicitadas son mínimas? ¿Los códigos PostgREST/HTTP distinguen autorización de red? ¿Las excepciones evitan exponer JWT, tokens o cuerpos crudos (D-006)?
   - **Integridad geoespacial (si aplica):** ¿se respetan validez finita de lat/lon, ambigüedad de múltiples domicilios, procedencia sin auto-aprobación y caducidad de lecturas GPS?
   - **Calidad de pruebas:** ¿las pruebas realmente ejercitan los casos de borde o hay falsos positivos/mocks demasiado permisivos?
3. **Clasificar cada hallazgo con rigor probatorio:**
   - Separar explícitamente **Defecto reproducible**, **Riesgo de diseño / borde** e **Hipótesis pendiente de verificación física/remota**.
   - Asignar severidad (`Alta`, `Media`, `Baja`) según impacto real en el usuario turístico, integridad de datos o seguridad académica.

## Fuentes relevantes

- Archivos del alcance en `Mobile/lib/` y `Mobile/test/`
- `Mobile/lib/main.dart`
- `docs/development/decisions.md` (D-001, D-006, D-010, D-012, D-013)

## Restricciones

- **Estrictamente solo lectura:** nunca editar código fuente ni aplicar correcciones automáticas durante la auditoría.
- No reportar hallazgos especulativos sin citar archivo y líneas verificadas.
- No exigir refactorizaciones arquitectónicas ajenas a D-001 ni sobre-ingeniería empresarial.

## Criterios de aceptación

- Todos los hallazgos incluyen evidencia verificable (archivo, líneas, severidad, categoría, impacto y corrección propuesta).
- Se distinguen claramente defectos confirmados en código de riesgos/hipótesis y pruebas faltantes.

## Formato de entrega

Para cada hallazgo:
- **ID y título** · **Severidad** (`Alta` / `Media` / `Baja`) · **Tipo** (`Defecto reproducible` / `Riesgo` / `Hipótesis`)
- **Ubicación:** `[archivo](file:///ruta#Lx-Ly)`
- **Evidencia:** qué hace el código exactamente.
- **Impacto:** efecto concreto en la app o en el turista.
- **Corrección propuesta:** cambio mínimo sugerido (sin aplicarlo).
