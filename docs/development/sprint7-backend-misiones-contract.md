# Contrato Backend — Misiones Turísticas S7-02B

## Alcance e identidad

Supabase guarda el progreso de las misiones. Flutter consulta el progreso y solicita cambios mediante Edge Functions.

Las tres operaciones reciben `Authorization: Bearer <access_token>`. Backend valida la sesión y resuelve el perfil con la relación `auth.users.id → usuarios.auth_id → usuarios.id`. El cliente no envía `usuario_id`.

El progreso puede estar `bloqueada`, `desbloqueada` o `completada`. Una misión sin registro de progreso se considera bloqueada. Una misión completada conserva su estado y contador.

## Consultar progreso

`GET /functions/v1/consultar-progreso-misiones`

Lista las misiones activas y el progreso del usuario autenticado. El filtro opcional `?mision_id=<uuid>` consulta una sola misión. Si la misión filtrada no existe o está inactiva, responde `404 MISSION_NOT_FOUND`.

Ejemplo de respuesta `200`. Las coordenadas y los parámetros GPS son ilustrativos y se configuran por misión.

```json
{
  "ok": true,
  "misiones": [
    {
      "mision_id": "a7000000-0000-4000-8000-000000000004",
      "nombre": "Misión de ejemplo",
      "descripcion": null,
      "estado": "bloqueada",
      "intentos": 0,
      "intentos_restantes": 2,
      "desbloqueada_at": null,
      "completada_at": null,
      "pregunta": null,
      "poi": {
        "latitud": 0,
        "longitud": 0,
        "radio_metros": 100,
        "precision_maxima_metros": 30,
        "antiguedad_maxima_segundos": 120,
        "requiere_ubicacion_precisa": true
      }
    }
  ]
}
```

La pregunta se muestra cuando la misión está desbloqueada o completada. El progreso propio se restaura sin repetir GPS. El progreso anónimo permanece separado.

## Desbloquear misión

`POST /functions/v1/desbloquear-mision`

```json
{
  "mision_id": "a7000000-0000-4000-8000-000000000004",
  "latitud": 0,
  "longitud": 0,
  "precision_horizontal": 10,
  "ubicacion_precisa": true,
  "timestamp_lectura": "2026-11-11T12:00:00Z"
}
```

Flutter envía `ubicacion_precisa: true` cuando el teléfono reporta permiso de ubicación precisa. Backend valida las coordenadas, la fecha ISO en UTC, la antigüedad y la precisión horizontal según la configuración de la misión. Rechaza lecturas futuras. La medición reportada por el dispositivo no garantiza presencia física.

Backend calcula la distancia con Haversine:

- Si `distancia + precisión <= radio`, confirma la proximidad y devuelve `200 MISSION_UNLOCKED` con el progreso y la pregunta.
- Si `distancia - precisión > radio`, devuelve `422 OUTSIDE_RADIUS`.
- Si el margen cruza el borde o la lectura no cumple la política de precisión o antigüedad, devuelve `422 LOCATION_UNCERTAIN`.

Repetir el desbloqueo conserva los intentos. Si la misión ya está completada, devuelve `200 MISSION_ALREADY_COMPLETED` y conserva el estado.

## Completar misión

`POST /functions/v1/completar-mision`

```json
{
  "mision_id": "a7000000-0000-4000-8000-000000000004",
  "respuesta": "respuesta del usuario"
}
```

Backend quita los espacios exteriores e ignora mayúsculas, conservando los acentos y espacios interiores. Valida la respuesta contra el hash protegido. Cada respuesta válida evaluada consume un intento, sea correcta o incorrecta. El máximo se configura por misión.

- `200 MISSION_COMPLETED`: respuesta correcta, estado `completada`.
- `200 ANSWER_INCORRECT`: `ok: false`, estado `desbloqueada` y contador actualizado. Un nuevo envío válido puede consumir otro intento.
- `200 MISSION_ALREADY_COMPLETED`: la misión ya estaba completada y conserva su contador.
- `409 MISSION_LOCKED`: la misión debe desbloquearse primero.
- `409 ATTEMPT_LIMIT_REACHED`: ya se agotaron los intentos.

El último intento todavía puede completar la misión. Si la respuesta es incorrecta, ese envío devuelve `ANSWER_INCORRECT`, `intentos_restantes: 0` y `limite_alcanzado: true`.

## Errores comunes

El cuerpo de error incluye `ok`, `code` y `message`. Por ejemplo:

```json
{
  "ok": false,
  "code": "SESSION_INVALID",
  "message": "La sesión no es válida"
}
```

`SESSION_INVALID` devuelve HTTP 401. `USER_PROFILE_NOT_FOUND` devuelve 403. `MISSION_NOT_FOUND` devuelve 404. Una solicitud inválida devuelve 400.

## Seguridad y validación local

RLS limita la lectura de progreso al propietario. Las escrituras pasan por Backend. La respuesta correcta permanece protegida y las operaciones de escritura bloquean la fila de progreso mientras la actualizan.

Se verificaron las tres rutas por HTTP en Supabase local. Las pruebas cubrieron sesión ausente, pregunta oculta, GPS fuera del radio, ubicación incierta, desbloqueo válido, respuesta incorrecta, finalización en el último intento y recuperación del progreso. Una segunda cuenta tuvo progreso separado. Tres respuestas simultáneas con un máximo de dos registraron exactamente dos intentos.