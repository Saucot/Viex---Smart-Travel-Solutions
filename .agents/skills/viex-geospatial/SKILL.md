---
name: viex-geospatial
description: >-
  Enforces VIEX geospatial rules for Mapbox 2.26.0 (D-010), MAP-01 camera references,
  coordinate provenance (registered/legacy/ambiguous/unavailable), foreground-only Android GPS
  acquisition, mission proximity, and nearby commercial sorting. Activate when working on maps,
  coordinates, GPS, or distance features in Mobile/.
---

# VIEX Geospatial — Mapbox, coordenadas, GPS y proximidad

## Cuándo activar

- Al modificar o auditar `MapView`, `CommercialMapView`, `ItineraryMapController`, `CommercialPlace`, `GpsView`, `GpsController`, `GpsLifecycleBinding`, `GeolocatorDeviceLocationService`, `GpsMissionLocationVerifier` o la sección de lugares cercanos de `ExploreView`.

## Procedimiento especializado

1. **Mapbox y anotaciones (`mapbox_maps_flutter: 2.26.0`, D-010):**
   - No cambiar la versión fijada `2.26.0` sin verificación explícita de compatibilidad AGP/Gradle/Kotlin.
   - Mantener `MapCanvasBuilder` / `NativeMapBuilder` inyectables para que las pruebas de widget verifiquen ciclo de vida, cámara, tap y limpieza sin inicializar el SDK nativo.
   - Cancelar `Cancelable` de `tapEvents`, invalidar generaciones asíncronas (`_generation`) al recrear mapa o `dispose()` y degradar a la lista cuando falle el dibujado nativo.
   - En `CommercialMapView`, conservar agrupación de comercios con coordenadas coincidentes (`groupCommercialPoints`) manteniendo fichas individuales.
2. **Procedencia de coordenadas y referencias de cámara:**
   - **Itinerarios:** `ItineraryMapController` no aprueba coordenadas automáticamente (`CoordinateApproval` es `null` en producción). MAP-01 usa Torreón, Coahuila (GeoNames `3981254`, `25.54389, -103.41898`) solo como referencia de cámara cuando faltan marcadores admitidos; nunca convertir la referencia de cámara en marcador de actividad ni en ubicación del usuario.
   - **Catálogo comercial (`CommercialPlace`):** validar latitud finita en `[-90, 90]` y longitud en `[-180, 180]`; priorizar domicilio con `ubicacion_confirmada == true`; si existen dos o más puntos confirmados distintos marcar `ambiguous` (sin marcador ni distancia); si no hay confirmado, usar par numérico de `comercios` como `legacy`; si falta, `unavailable`.
3. **Adquisición GPS en Android (solo primer plano y bajo demanda):**
   - Conservar la política validada en dispositivo físico del PR #27 (`GeolocatorDeviceLocationService`): permiso aproximado usa `LocationAccuracy.medium` y `forceLocationManager: false`; permiso preciso conserva `LocationAccuracy.high` y `forceLocationManager: true`.
   - Cancelar lecturas activas al cambiar de ruta (`didPushNext`), al pasar a segundo plano (`GpsLifecycleBinding`) o al cambiar de sesión.
   - Nunca almacenar coordenadas del turista ni enviarlas al servidor.
4. **Separación estricta entre proximidad de misiones y ordenamiento comercial:**
   - **Misiones (`GpsMissionLocationVerifier`):** aplica margen con incertidumbre horizontal (`distancia + precisión <= radio` acepta; `distancia - precisión > radio` rechaza; intermedio incierto). Una misión que exige permiso preciso permanece bloqueada con permiso aproximado; una misión demo sin objetivo geográfico mantiene el acertijo bloqueado.
   - **Lugares cercanos (`ExploreView` / `CommercialCatalogController`):** umbral de presentación (`age < 2 min`, `horizontalAccuracy <= 1000 m`), ordenamiento aproximado en línea recta (top 5) con caducidad automática en vista y ficha (`CommercialDetailView`). No tratarlo como validación de llegada ni desbloqueo.

## Fuentes relevantes

- `Mobile/lib/controllers/itinerary_map_controller.dart` y `Mobile/lib/views/map_view.dart`
- `Mobile/lib/models/commercial_place.dart` y `Mobile/lib/views/commercial_map_view.dart`
- `Mobile/lib/services/device_location_service.dart`, `gps_mission_location_verifier.dart`, `Mobile/lib/controllers/gps_controller.dart`
- `Mobile/test/manual/gps_android_probe.dart`

## Restricciones

- No inventar coordenadas de comercios, actividades ni POIs de misiones.
- No introducir geofencing continuo, ubicación en segundo plano, cálculo de rutas ni geocodificación en cliente sin decisión aprobada.
- No presentar resultados de `FakeDeviceLocationService` o `_Map` simulado como prueba física de Mapbox/GPS en Android.

## Criterios de aceptación

- Toda coordenada mostrada tiene procedencia explícita y validación numérica estricta.
- Se cubren con pruebas unitarias/widget: coordenadas inválidas/ambiguas, permisos denegados/aproximados/precisos, expiración de lecturas y cancelación en cambios de ruta o sesión.
