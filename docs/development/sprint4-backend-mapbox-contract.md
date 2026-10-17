# Contrato Backend y Mapbox del Sprint 4

Este documento define la entrega de Diego Cardiel para que Mobile consuma los itinerarios generados por VIEX y resuelva sus ubicaciones con Mapbox.

## Responsabilidad del Backend

La Edge Function `generar-itinerarios` entrega un itinerario JSON con destino, presupuesto, días, actividades, costos y una ubicación textual por actividad.

Cada ubicación contiene:

```json
{
  "nombre_lugar": "Museo Arocena",
  "direccion": "Centro de Torreón",
  "latitud": null,
  "longitud": null
}
```

`latitud` y `longitud` son opcionales. Gemini entrega `nombre_lugar` y `direccion`; no debe inventar coordenadas. Mobile puede añadir las coordenadas después de geocodificar la dirección con Mapbox.

## Flujo de datos

```text
Supabase itinerarios
        ↓
Edge Function generar-itinerarios
        ↓
Gemini devuelve nombre y dirección
        ↓
JSON validado y guardado
        ↓
Mobile obtiene el JSON
        ↓
Mapbox geocodifica la dirección
        ↓
Mobile agrega latitud y longitud
        ↓
MapView crea el marcador si ambas coordenadas son válidas
```

Mobile debe aceptar una ubicación mientras todavía no tenga coordenadas. El mapa solo debe crear un marcador cuando ambas coordenadas sean números finitos y estén dentro de los rangos geográficos válidos:

- latitud: `-90` a `90`;
- longitud: `-180` a `180`.

## Endpoint

```text
POST /functions/v1/generar-itinerarios
Authorization: Bearer <access_token>
Content-Type: application/json
```

Solicitud:

```json
{
  "itinerario_id": "uuid"
}
```

La función valida la sesión, comprueba la propiedad del itinerario y guarda el resultado usando el acceso Backend. Mobile no necesita ni debe recibir `service_role`.

## Validaciones incorporadas

La validación Backend ahora:

- acepta ubicaciones sin coordenadas mientras Mapbox resuelve la dirección;
- acepta coordenadas opcionales válidas;
- rechaza latitudes o longitudes fuera de rango;
- mantiene obligatorios `nombre_lugar` y `direccion`;
- conserva la validación de presupuesto, destino, días, actividades y costos.

## Evidencia

La Edge Function remota versión 8 fue probada con una sesión real:

- UUID inválido: `400`;
- itinerario inexistente o no perteneciente: `404`;
- itinerario propio: `200` y resultado guardado.

Las pruebas automatizadas cubren ubicación address-first, coordenadas opcionales válidas y coordenadas fuera de rango.

## Pendiente de Mobile

La rama `fix/mobile-coordinate-contract` contiene el modelo que acepta coordenadas ausentes o nulas y el filtro de marcadores válidos. Falta ejecutar Flutter y verificar el flujo completo con un itinerario real, un servicio de geocodificación Mapbox y un dispositivo o emulador.
