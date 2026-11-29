---
trigger: model_decision
description: "Aplica cuando la tarea involucre desarrollo Flutter o Dart en Mobile/, UI/UX móvil, modelos, vistas, controladores o servicios, navegación, pruebas de Mobile, integración del frontend con Backend, o Mapbox y GPS."
---

# Reglas técnicas de VIEX Mobile (`Mobile/**`)

Complementa a `AGENTS.md` y `Mobile/AGENTS.md` cuando se inspecciona o edita código Flutter/Dart.

## Estado, concurrencia y sesiones

- Usar `ChangeNotifier` y `ListenableBuilder` siguiendo los controladores existentes (`AuthController`, `ItineraryController`, `MissionController`, `CommercialCatalogController`).
- Proteger toda operación asíncrona con contadores de versión (`_version` / `_requestVersion`) y verificación de `sessionRevision` o `AuthUser.id` antes de mutar estado o navegar.
- Distinguir siempre identidad de sesión (`AuthUser.id`, usada para aislamiento en memoria según D-012) de propiedad relacional en PostgreSQL (`UserProfile.id`, usada en filtros como `itinerarios.usuario_id`).
- Liberar listeners, suscripciones, `Timer`, `TextEditingController` y `RouteObserver` en `dispose()` y proteger `setState()` con `mounted`.

## Datos, mapas y servicios externos

- En consultas PostgREST, declarar proyecciones explícitas de columnas mínimas necesarias (nunca `select('*')`).
- En excepciones de servicios (`AuthServiceException`, `ItineraryServiceException`, `CouponQrException`, `BudgetOptimizerException`), exponer solo mensajes locales seguros; nunca incluir JWT, códigos QR, contraseñas ni cuerpos crudos del servidor en mensajes o logs.
- Mantener `mapbox_maps_flutter: 2.26.0` (D-010) y conservar builders inyectables (`MapCanvasBuilder`, `NativeMapBuilder`) para probar vistas de mapa sin inicializar el SDK nativo.
- No aprobar coordenadas de itinerario automáticamente ni tratar la referencia de cámara MAP-01 como marcador de actividad o ubicación del dispositivo.

## Interfaz y pruebas

- Reutilizar `ViexPalette`, `naturalTheme()`, `NaturalScaffold`, `NaturalCard` y `ViexBottomNav` antes de crear estilos paralelos.
- Mantener compatibilidad con texto escalado al 150%, `Semantics` adecuadas y separación visual clara entre datos reales autenticados y datos de demostración.
- Reutilizar fixtures de `Mobile/test/fixtures/` y probar explícitamente errores de red/autorización, respuestas tardías y cambio/cierre de sesión.
