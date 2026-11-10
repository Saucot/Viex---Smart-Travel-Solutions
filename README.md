# VIEX – Smart Travel Solutions

VIEX es un proyecto académico de Ingeniería en Sistemas Computacionales orientado al turismo en la Comarca Lagunera. Busca reunir información para planear viajes, adaptar itinerarios al tiempo y presupuesto del viajero y dar visibilidad a experiencias y comercios locales.

## Componentes del repositorio

- [Mobile](Mobile/README.md) es la aplicación Flutter para viajeros, orientada a Android. La línea integrada incluye acceso por correo, consulta de itinerarios propios, simulación de presupuesto, mapa del itinerario, misiones locales y lectura puntual de ubicación. También incorpora el servicio y los controladores de validación QR. La interfaz QR, la persistencia de misiones y la validación física de proximidad en un punto turístico siguen pendientes de integración o verificación, según el caso.
- `Web/` contiene el código del portal B2B. Su presencia en el repositorio acredita que el componente existe. La disponibilidad de los servicios y despliegues se verifica por separado.

El presupuesto de demostración, el catálogo de experiencias y las misiones locales pueden explorarse sin una cuenta. Las operaciones sobre itinerarios propios requieren una sesión autorizada y un proyecto Supabase configurado. La guía de Mobile distingue lo implementado de lo comprobado con servicios y dispositivos.

## Documentación de desarrollo

| Documento | Para qué usarlo |
| --- | --- |
| [Guía de Mobile](Mobile/README.md) | Ejecutar Flutter en Android y revisar módulos, configuración y pruebas. |
| [Producto y alcance](docs/product.md) | Conocer los usuarios, las capacidades previstas y la línea base de requisitos. |
| [Arquitectura del sistema](docs/development/system-architecture.md) | Entender los componentes, las interfaces y los límites de confianza de VIEX. |
| [Arquitectura Mobile](docs/development/architecture.md) | Entender las capas académicas y cómo se conectan en Mobile. |
| [Preparación en Windows](docs/development/setup-windows.md) | Preparar el SDK, las licencias y un destino Android. |
| [Estado de desarrollo](docs/development/current-state.md) | Consultar el avance, los pendientes y la evidencia registrada con fecha. |
| [Decisiones técnicas](docs/development/decisions.md) | Distinguir acuerdos confirmados, propuestas y pendientes. |
| [Guía de contribución](CONTRIBUTING.md) | Preparar cambios y solicitar revisión. |

Trabajamos en ramas temporales e integramos a `main` mediante Pull Requests con al menos una aprobación de otro integrante, según D-009. Conservamos en el repositorio el software y la documentación de desarrollo. Los materiales académicos completos se gestionan fuera.
