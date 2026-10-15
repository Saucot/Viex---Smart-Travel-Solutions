# Auditoría de Supabase y flujo de trabajo — VIEX

**Responsable:** Diego Fernando Cardiel Torres
**Fecha de actualización:** 14 de octubre de 2026
**Referencia:** `Datos a confirmar.md`

## Alcance

Se revisó el repositorio, el historial de migraciones, el esquema remoto, las políticas RLS, los privilegios de PostgreSQL, la Edge Function `generar-itinerarios`, la relación entre Auth y los perfiles, y la documentación del flujo de trabajo. No se incluyen claves, tokens, contraseñas ni valores de secretos.

## Estado ejecutivo

La integración principal está versionada y la base desplegada en Supabase. El repositorio y Supabase remoto tienen alineadas estas cuatro migraciones de base de datos.

- `20261012162316_remote_schema.sql`: línea base del esquema remoto.
- `20261014130000_harden_rls_and_permissions.sql`: RLS y privilegios mínimos.
- `20261014140000_add_itinerarios_usuario_index.sql`: índice para `itinerarios.usuario_id`.
- `20261014150000_create_profile_on_signup.sql`: perfil automático después de un registro en Auth.

La Edge Function remota `generar-itinerarios` está activa en la versión 8, usa `index.ts` y tiene `verify_jwt = true`. La función exige autenticación, valida propiedad del itinerario, controla generaciones simultáneas y valida el JSON de Gemini antes de guardarlo.

Quedan acciones externas o de decisión: ejecutar las pruebas con una sesión autenticada real, activar la protección contra contraseñas filtradas desde el panel de Supabase si el equipo contrata Pro, y acordar con Mobile el manejo definitivo de coordenadas.

## Qué estaba bien desde el inicio

- El proyecto remoto contenía `usuarios`, `itinerarios` y `comercios`.
- Las relaciones `auth.users → usuarios → itinerarios` existían.
- `itinerarios` ya tenía `itinerario_generado`, `modelo_ia` y `generado_at`.
- Gemini ya había generado JSON y este se había guardado en Supabase.
- La clave de Gemini estaba administrada como secreto remoto y nunca fue agregada a Git.
- La Edge Function existía y había sido desplegada.
- El repositorio ya tenía una rama separada para versionar Supabase.

## 1. Autenticación y autorización

### Implementado

`supabase/functions/generar-itinerarios/index.ts` ahora:

- acepta únicamente `POST`;
- exige `Authorization: Bearer <access_token>`;
- valida el token con `SUPABASE_ANON_KEY` y `auth.getUser`;
- localiza el perfil mediante `usuarios.auth_id`;
- solo permite el `itinerario_id` cuyo `usuario_id` pertenece al perfil autenticado;
- valida el formato UUID;
- devuelve errores externos sin detalles internos sensibles;
- evita dos generaciones simultáneas del mismo itinerario;
- restaura el estado anterior cuando Gemini o la persistencia fallan.

### Evidencia remota

- La función desplegada aparece activa en la versión 8.
- Una solicitud sin `Authorization` respondió `401 UNAUTHORIZED_NO_AUTH_HEADER`.
- La relación del usuario de prueba fue verificada: un perfil, un `auth_id` coincidente y tres itinerarios propios.
- `npx supabase migration list` mostró las cuatro migraciones locales y remotas alineadas.
- `npx supabase db lint --linked --schema public --fail-on error` devolvió `No schema errors found`.

### Pendiente

Falta ejecutar desde un cliente autenticado estos tres casos, sin compartir el token:

| Caso | Resultado esperado |
|---|---:|
| UUID inválido con sesión válida | `400` |
| Itinerario de otro usuario con sesión válida | `404` |
| Itinerario propio con sesión válida | `200` |

## 2. RLS y privilegios

### Corregido

La migración `20261014130000_harden_rls_and_permissions.sql` creó políticas para perfiles propios, itinerarios propios y comercios activos. También revocó los privilegios de `anon` y dejó a `authenticated` únicamente:

- `usuarios`: `SELECT`, `INSERT`, `UPDATE`;
- `itinerarios`: `SELECT`, `INSERT`, `UPDATE`, `DELETE`;
- `comercios`: `SELECT`.

`service_role` conserva el acceso exclusivo del backend.

### Evidencia remota

- Las tres tablas tienen RLS habilitado.
- Se encontraron ocho políticas: tres para `usuarios`, cuatro para `itinerarios` y una para `comercios`.
- La consulta de privilegios no mostró permisos de `anon`.
- Con el rol `authenticated`, el usuario propio vio tres itinerarios y un `usuario_id` ajeno devolvió cero filas.
- El índice `itinerarios_usuario_id_idx` existe en el remoto.
- La consulta actual confirmó el trigger `on_auth_user_created` sobre `auth.users` y la función `handle_new_user`.

### Decisión documentada

Las altas y modificaciones de `comercios` permanecen en backend. Si el equipo necesita que Mobile escriba comercios, debe abrirse una decisión y una migración separada.

## 3. Edge Function y configuración

### Corregido

- El entrypoint versionado es `supabase/functions/generar-itinerarios/index.ts`.
- `supabase/config.toml` declara `[functions.generar-itinerarios]` con `verify_jwt = true`.
- La función desplegada aparece como `ACTIVE` en la versión 8. El commit `969a80f` corrigió un error de tipado detectado por Deno en la validación de días y ya fue desplegado en Supabase.
- El archivo `validation_test.ts` contiene pruebas unitarias de la validación de JSON.

Los avisos del editor sobre `Deno`, `req` o imports `npm:` son de configuración del lenguaje en VS Code; no indican un fallo del despliegue remoto.

## 4. Validación de Gemini

### Corregido en código

Se validan tipo y presencia de campos, destino, presupuesto máximo, días únicos y consecutivos, actividades, ubicación, suma de costos, y coherencia entre fechas y cantidad de días. JSON inválido, costos fuera de presupuesto y respuestas incompatibles se rechazan antes de persistir.

La función también distingue errores del proveedor, errores de validación y errores de base de datos. La prueba remota de generación autenticada todavía debe ejecutarse para cerrar la evidencia de extremo a extremo.

## 5. Contrato JSON, Mobile y Mapbox

### Estado

El backend entrega a Gemini nombre y dirección del lugar, pero no inventa coordenadas. La propuesta documentada es que Mobile geocodifique con Mapbox y complete `latitud`/`longitud`.

La opción recomendada ya está implementada en la rama separada `fix/mobile-coordinate-contract` (commit `708aceb`), basada en `origin/main`: el modelo acepta coordenadas nulas o ausentes y `MapView` solo crea marcadores cuando ambas son válidas. La rama incluye pruebas para coordenadas pendientes y debe revisarse e integrarse por el responsable de Mobile. Flutter no está instalado en este entorno, por lo que esas pruebas aún no se ejecutaron aquí.

## 6. Migraciones, perfiles y seeds

### Corregido

- El historial local y remoto está alineado.
- El archivo `supabase/seed.sql` existe como seed intencionalmente vacío para no insertar datos de prueba automáticamente.
- No se encontraron triggers ni funciones públicas antes de la corrección.
- Se agregó `handle_new_user()` como función `SECURITY DEFINER` y el trigger `on_auth_user_created` sobre `auth.users`.
- La consulta remota confirmó la existencia del trigger.
- No se modificó ni expuso ningún secreto.

El remoto conserva una cuenta de prueba de comercio sin fila en `usuarios`. Si el equipo habilita registros de comerciantes desde Auth, debe definir antes un rol o metadato explícito para separar comerciantes de viajeros; esta parte no debe asumirse.

## 7. Pruebas y evidencia

### Evidencia disponible

- Prueba histórica de conexión Gemini.
- Tres itinerarios de prueba y JSON guardado.
- Despliegue y listado de la Edge Function.
- Respuesta `401` sin autenticación.
- Consultas remotas de RLS, privilegios, índices e historial de migraciones.
- Código y migraciones versionados.

### Pendiente

- Ejecutar los tres casos autenticados de la sección 1.
- Ejecutar `validation_test.ts` con Deno o en CI; el equipo local no tiene Deno y el daemon de Docker no estuvo disponible durante esta auditoría.
- Guardar los códigos HTTP y resultados sin incluir tokens.

Para hacer reproducible la validación, `.github/workflows/supabase-validation.yml` ejecuta `validation_test.ts` en GitHub Actions cuando cambian las funciones, migraciones o la configuración de Supabase. La prueba local ejecutada con Deno 2.9.7 pasó: **5 pruebas, 0 fallos**. La primera ejecución del workflow debe revisarse desde la pestaña **Actions** del repositorio. La prueba autenticada de los tres casos está descrita en `scripts/supabase-auth-smoke.mjs` y sigue pendiente de ejecutarse con una sesión real.

## 8. Seguridad del proyecto

El asesor de Supabase reportó `auth_leaked_password_protection` como advertencia. La revisión visual del panel confirmó que **Prevent use of leaked passwords** está desactivado y que Supabase lo marca como disponible únicamente en el plan Pro.

No se cambió la suscripción ni se intentó activar una función de pago. El hallazgo queda documentado como limitación del plan gratuito y como acción futura si el equipo decide actualizarlo. Esta configuración no se controla mediante una migración SQL.

## 9. Flujo de trabajo recomendado

1. Trabajar en una rama concreta por cambio.
2. Revisar `git diff` y `npx supabase migration list` antes de desplegar.
3. Crear Pull Request y revisar el diff.
4. Integrar únicamente el commit aprobado.
5. Ejecutar `npx supabase db push --dry-run`.
6. Aplicar migraciones desde el commit revisado.
7. Desplegar la Edge Function.
8. Ejecutar pruebas autenticadas y registrar solo resultados.
9. Actualizar la documentación.
10. Integrar a `main` cuando las pruebas, la decisión de coordenadas y la configuración de contraseñas estén cerradas.

## Archivos relevantes

- `supabase/functions/generar-itinerarios/index.ts`
- `supabase/functions/generar-itinerarios/validation_test.ts`
- `supabase/config.toml`
- `supabase/migrations/`
- `supabase/seed.sql`
- `docs/development/supabase-workflow.md`
- `docs/development/decisions.md`
- `README.md`

## Conclusión

La base de Supabase quedó versionada y desplegada, con RLS, privilegios mínimos, validación de Gemini, control de concurrencia, migraciones alineadas y creación automática de perfiles. Para cerrar la auditoría técnica falta ejecutar las pruebas autenticadas y acordar la integración del contrato de coordenadas con Mobile. La protección contra contraseñas filtradas queda como limitación del plan gratuito, no como una migración pendiente.
