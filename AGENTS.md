# VIEX — Project Agent Instructions

## Identidad y propósito

VIEX — Smart Travel Solutions es un proyecto académico de Ingeniería en Sistemas Computacionales orientado al turismo en la Comarca Lagunera.

La prioridad es construir una aplicación móvil Android funcional, coherente, demostrable y conectada con los servicios reales del proyecto.

No introducir complejidad empresarial sin una necesidad concreta.

## Responsabilidad principal

El ámbito principal de trabajo es Mobile/, correspondiente al frontend Flutter.

Se permite inspeccionar Web/, Backend, documentación y referencias Git para comprender contratos e integraciones.

No modificar componentes ajenos al frontend sin autorización explícita.

## Fuentes de verdad

Consultar en este orden:

1. Código real del repositorio y cambios locales.
2. `docs/development/current-state.md`.
3. `docs/development/decisions.md` (decisiones confirmadas D-001 a D-017 y pendientes).
4. Documentación operativa y de calidad: `Mobile/README.md`, `docs/development/architecture.md`, `docs/development/system-architecture.md`, `docs/quality/verification-and-acceptance.md`, `CONTRIBUTING.md` y `scripts/README.md`.
5. Documentos académicos y contexto aportado por el usuario.

Para tareas en Flutter, aplicar también las instrucciones complementarias de `Mobile/AGENTS.md` y las personalizaciones del workspace en `.agents/`.

Si existen contradicciones entre código y documentación, prevalece el código real y la contradicción debe reportarse sin corregir documentación obsoleta fuera de alcance.

No convertir propuestas, planes o documentación histórica en funcionalidades implementadas.

Diferenciar siempre requisitos confirmados, decisiones aprobadas, propuestas, inferencias y pendientes.

## Arquitectura obligatoria

Conservar:

- Mobile/lib/models/
- Mobile/lib/views/
- Mobile/lib/controllers/
- Mobile/lib/services/
- Mobile/lib/main.dart

No migrar a otras arquitecturas sin aprobación.

Reutilizar componentes, servicios, modelos y controladores existentes antes de crear otros.

## Entorno técnico

El entorno principal es Windows 11, Flutter, Dart, Android SDK y Android.

Consultar las versiones instaladas y los archivos de configuración antes de realizar cambios técnicos.

No actualizar SDK, Gradle, dependencias o herramientas únicamente porque exista una versión nueva.

## Frontend y producto

Priorizar:

- Funcionalidad real.
- Navegación consistente.
- Identidad visual existente.
- Accesibilidad.
- Estados de carga, error y ausencia de datos.
- Reutilización de componentes.
- Experiencia turística comprensible.

No inventar comercios, experiencias, cupones, coordenadas, precios, imágenes, progreso ni información de usuario.

La aplicación móvil es gratuita para turistas: no implementar pagos, compras internas, suscripciones móviles ni reservas pagadas desde Flutter (Stripe opera exclusivamente en el portal B2B).

Solo los comercios con afiliación vigente respaldada por Backend deben mostrarse como contenido comercial de VIEX; no trasladar lógica financiera ni de facturación a Flutter.

Los datos de demostración deben identificarse claramente.

## Integración Backend

Inspeccionar los contratos reales antes de implementar consultas o endpoints.

No inventar tablas, columnas, funciones, permisos ni respuestas de API.

Distinguir código versionado de servicios desplegados.

Solicitar solamente los datos necesarios.

No incluir claves privadas en Flutter ni en el APK.

No realizar escrituras remotas, migraciones, cambios de RLS, despliegues o modificaciones del portal B2B sin aprobación.

Los problemas de Backend deben documentarse y coordinarse con sus responsables.

## Git

El usuario administra Git.

Permitidas las operaciones de inspección como git status, git diff, git log, git show y git grep.

No ejecutar git add, commit, push, merge, rebase, reset, restore, clean o modificaciones de stash.

No cambiar de rama ni crear worktrees sin autorización.

No descartar cambios locales.

No integrar origin/main automáticamente.

## Modalidades de trabajo

### Implementación

Inspeccionar primero el código relevante.

Presentar un plan antes de cambios sustanciales.

Modificar únicamente lo necesario.

Ejecutar pruebas y documentar resultados.

### Auditoría

Operar en modo de solo lectura sobre el código fuente.

No corregir archivos automáticamente.

Entregar hallazgos con evidencia, archivo, línea, severidad, impacto y corrección propuesta.

Distinguir defectos reproducibles de riesgos e hipótesis.

### Diagnóstico

Identificar primero la causa raíz.

Evitar sustituir grandes cantidades de código para resolver errores pequeños.

## Calidad

Ejecutar cuando corresponda:

- `flutter analyze --no-pub`
- `flutter test --no-pub`
- `git diff --check`

Consultar `scripts/README.md` antes de ejecutar `scripts/verify-mobile.ps1` (reserva el harness completo para validaciones que requieran `pub get` y compilación APK debug).

Aplicar los estados de evidencia de `docs/quality/verification-and-acceptance.md` y los criterios de entrega de `CONTRIBUTING.md`.

No inventar resultados ni cantidades de pruebas.

Una prueba con mocks no sustituye una prueba física de Android ni una consulta real autorizada.

No debilitar pruebas legítimas para obtener una suite aprobada.

## Seguridad y privacidad

Aplicar medidas proporcionadas al alcance académico.

Nunca exponer secretos, JWT, contraseñas, datos privados o claves privilegiadas.

No introducir sistemas complejos de seguridad sin justificación.

No eludir restricciones existentes para hacer funcionar una integración.

## Entregables

Al finalizar una intervención, informar:

- Diagnóstico.
- Cambios realizados.
- Decisiones técnicas.
- Archivos afectados.
- Pruebas ejecutadas.
- Resultados reales.
- Riesgos y limitaciones.
- Validación manual pendiente.

Actualizar documentación únicamente cuando corresponda a cambios reales.

Responder en español, de manera técnica, precisa y crítica.