# Flujo de trabajo de Supabase en VIEX

## Alcance

Este documento describe cómo versionar, revisar y desplegar los artefactos de Supabase utilizados por VIEX. Los secretos permanecen configurados en Supabase y nunca se agregan al repositorio.

## Artefactos versionados

```text
supabase/
├── config.toml
├── seed.sql
├── migrations/
│   ├── 20261012162316_remote_schema.sql
│   ├── 20261014130000_harden_rls_and_permissions.sql
│   ├── 20261014140000_add_itinerarios_usuario_index.sql
│   └── 20261014150000_create_profile_on_signup.sql
└── functions/
    └── generar-itinerarios/
        ├── index.ts
        └── validation_test.ts
```

La migración `20261012162316_remote_schema.sql` representa la línea base descargada del esquema remoto. La migración `20261014130000` agrega políticas RLS y privilegios mínimos para el acceso autenticado. Las migraciones siguientes agregan el índice de `itinerarios.usuario_id` y el perfil automático después de un registro en Auth.

## Variables y secretos

La Edge Function usa variables administradas por Supabase:

- `SUPABASE_URL`;
- `SUPABASE_ANON_KEY`;
- `SUPABASE_SERVICE_ROLE_KEY`;
- `GEMINI_API_KEY`.

Los valores no se guardan en Git, no se escriben en la documentación y no deben copiarse en mensajes o capturas.

## Flujo de ramas

1. Crear una rama para un cambio concreto.
2. Modificar migraciones, funciones o documentación en esa rama.
3. Ejecutar las validaciones locales disponibles.
4. Crear un Pull Request hacia la rama de integración del equipo.
5. Revisar el diff y obtener aprobación.
6. Integrar el cambio en la rama de trabajo.
7. Desplegar a Supabase desde el commit revisado.
8. Ejecutar las pruebas remotas.
9. Actualizar la documentación con los resultados.
10. Integrar a `main` cuando todos los pendientes estén revisados.

## Edge Function `generar-itinerarios`

La función recibe solicitudes `POST` desde Mobile autenticado. El cliente debe enviar:

```http
Authorization: Bearer <access_token>
Content-Type: application/json
```

```json
{
  "itinerario_id": "uuid"
}
```

La función valida el token, localiza el perfil mediante `usuarios.auth_id` y comprueba que `itinerarios.usuario_id` coincida con ese perfil antes de usar la clave de servicio para leer o actualizar datos.

## Contrato de itinerario generado

La respuesta de Gemini debe cumplir esta estructura:

```json
{
  "destino": "Torreón",
  "presupuesto_maximo": 1500,
  "dias": [
    {
      "dia": 1,
      "actividades": [
        {
          "nombre": "Nombre de la actividad",
          "categoria": "cultura",
          "costo_estimado": 120,
          "descripcion": "Descripción breve",
          "ubicacion": {
            "nombre_lugar": "Nombre del lugar",
            "direccion": "Dirección o referencia"
          }
        }
      ]
    }
  ],
  "costo_total_estimado": 120
}
```

Gemini no inventa coordenadas. Mobile obtiene posteriormente `latitud` y `longitud` mediante Mapbox a partir del nombre y la dirección. La actividad puede permanecer sin coordenadas mientras la geocodificación está pendiente.

## RLS y permisos

El modelo de acceso previsto es:

```text
auth.users.id
    ↓
usuarios.auth_id
    ↓
usuarios.id
    ↓
itinerarios.usuario_id
```

Los usuarios autenticados solo pueden consultar y modificar sus propios perfiles e itinerarios. Los comercios se consultan desde Mobile cuando están activos; sus altas y cambios permanecen en backend hasta que el equipo defina un flujo para comerciantes.

El proyecto remoto conserva una cuenta de prueba de comercio sin perfil en `usuarios`. Si el equipo habilita registros de comerciantes desde Auth, debe definir primero un rol o metadato explícito para no mezclar perfiles de comercio con perfiles de viajero.

La clave `service_role` se utiliza únicamente dentro de la Edge Function y nunca en Mobile.

## Despliegue

Antes de aplicar migraciones remotas, revisar el historial remoto. La migración inicial se descargó como línea base y no debe aplicarse ciegamente sobre un proyecto que ya contiene esas tablas.

Después de revisar la migración y el Pull Request correspondiente:

```bash
npx supabase functions deploy generar-itinerarios
```

El despliegue de migraciones debe hacerse únicamente después de reconciliar el historial remoto y confirmar el plan de aplicación. No ejecutar `db push` sin revisar primero `npx supabase migration list`.

## Pruebas mínimas

| Caso | Resultado esperado |
|---|---:|
| Solicitud sin token | `401` |
| Token inválido | `401` |
| UUID inválido | `400` |
| Itinerario de otro usuario | `404` |
| Itinerario propio | `200` |

La batería reproducible para cerrar estos tres casos está en
`scripts/supabase-auth-smoke.mjs`. Requiere una sesión de usuario creada en la aplicación y dos
UUID de itinerarios; nunca imprime el token ni las respuestas completas del proveedor.

```bash
VIEX_SUPABASE_URL="https://<project-ref>.supabase.co" \\
VIEX_ACCESS_TOKEN="<token-de-la-sesion-local>" \\
VIEX_OWN_ITINERARIO_ID="<uuid-propio>" \\
VIEX_OTHER_ITINERARIO_ID="<uuid-de-otro-usuario>" \\
node scripts/supabase-auth-smoke.mjs
```

Sustituir los valores entre `< >` solo en la terminal local. No guardarlos en archivos ni en
GitHub; registrar únicamente los códigos HTTP y el mensaje sanitizado.
| Respuesta de IA con costo superior al presupuesto | `502` |
| Respuesta de IA con JSON inválido | `502` |
| Consulta de itinerario propio con RLS | Permitida |
| Consulta de itinerario ajeno con RLS | Bloqueada |

## Ajustes del panel de Supabase

El asesor de seguridad remoto reportó que la protección contra contraseñas filtradas está desactivada. El panel actual indica que esta función solo está disponible en el plan Pro. No se cambió la suscripción ni se guardaron credenciales; el hallazgo queda registrado como limitación del plan gratuito y como acción futura si el equipo decide actualizarlo.
