---
name: viex-backend-integration
description: >-
  Inspects and validates real Supabase, PostgreSQL/PostgREST, Auth, Edge Function, Gemini,
  and B2B Web contracts before designing or debugging Flutter integrations in VIEX Mobile.
  Activate when consuming tables, Edge Functions, auth flows, or B2B-registered data.
---

# VIEX Backend Integration — Contratos reales y fronteras de integración

## Cuándo activar

- Al diseñar, revisar o depurar servicios en `Mobile/lib/services/` que consuman Supabase Auth, PostgREST o Edge Functions.
- Al contrastar cómo `Mobile/` consume datos registrados desde el portal B2B (`Web/`), como `comercios`, `domicilios`, `cupones` o `acertijos`.
- Al diagnosticar errores HTTP/PostgREST (`401`, `403`, `42501`, `PGRST301`, `PGRST303`, timeouts de generación o permisos RLS).

## Procedimiento especializado

1. **Inspeccionar primero el cliente Flutter existente:**
   - Auth y perfil: `Mobile/lib/services/supabase_auth_config.dart`, `supabase_auth_service.dart`, `supabase_session_storage.dart` (`usuarios.auth_id` → `usuarios.id`).
   - Itinerarios e IA: `Mobile/lib/services/itinerary_service.dart` (INSERT de 7 columnas P03 + Edge Function `generar-itinerarios` con timeout 120 s + relectura confirmada; sin UPDATE/DELETE para `authenticated`).
   - Optimizador presupuestario: `Mobile/lib/services/budget_optimizer_service.dart` (`optimizar-presupuesto`, validación de coincidencia de origen con `SUPABASE_URL`, reintento único en primer 401).
   - Catálogo comercial y domicilios: `Mobile/lib/services/commercial_catalog_service.dart` (paginación de 100 filas en `comercios` activos + lectura en lote de `domicilios` con `ubicacion_confirmada=true`; dirección compuesta desde campos estructurados evitando `comercios.direccion` que puede incluir `numero_interior`).
   - Consulta QR turística: `Mobile/lib/services/coupon_qr_service.dart` (`validar-cupon-qr`, consulta informativa de 5 estados de negocio sin consumir cupón).
2. **Contrastar referencias B2B/Backend en solo lectura:**
   - Revisar `docs/development/system-architecture.md` y `docs/development/decisions.md`.
   - Si se requieren contratos B2B recientes que aún no están en la rama actual, inspeccionar `origin/main` en solo lectura (`git log origin/main -n 15 --oneline`, `git show origin/main:Web/app/api/domicilios/route.js`, etc.) sin cambiar de rama ni fusionar.
3. **Verificar seguridad y minimización de datos (D-006):**
   - Exigir proyecciones de columnas explícitas y mínimas.
   - Pasar el JWT del usuario autenticado (`Authorization: Bearer <token>`) y verificar que la cuenta siga vigente antes y después de cada `await`.
   - Confirmar que nunca se incluyan `service_role`, claves privadas de Gemini o Stripe ni payloads crudos del servidor en excepciones o logs.
4. **Separar código versionado de entorno desplegado:** documentar explícitamente qué parte del contrato está acreditada solo en código local/`origin/main` y qué requiere confirmación remota con el responsable de Backend/B2B.

## Fuentes relevantes

- `Mobile/lib/services/`
- `docs/development/system-architecture.md` y `docs/development/current-state.md`
- `Web/app/api/` (solo lectura, en checkout local o `origin/main` vía `git show`)

## Restricciones

- Nunca inventar tablas, columnas, RPCs, permisos RLS, códigos de error ni respuestas JSON.
- Nunca modificar `Web/`, esquemas SQL, RLS, Edge Functions ni ejecutar escrituras remotas en Supabase sin autorización explícita.
- Nunca eludir restricciones RLS o de autenticación en Flutter para forzar una integración.

## Criterios de aceptación

- Cada tabla, columna, cabecera y código de error utilizado está respaldado por código existente o contrato confirmado.
- Los problemas de permisos excesivos, esquemas desalineados o funciones no desplegadas se documentan como incidencias de coordinación con Backend/Web.

## Formato de entrega

Entregar:
1. Mapa del contrato verificado (entidad/endpoint, columnas/payload, autorización, fuente exacta).
2. Diferencias entre código cliente, referencia B2B/Backend y despliegue confirmado.
3. Riesgos de seguridad, RLS o concurrencia y acciones de coordinación requeridas.
