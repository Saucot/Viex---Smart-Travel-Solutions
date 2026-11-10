# Sprint 8 · Registro inicial

## 1. Objetivo y fuente

Dar seguimiento a la integración de pagos de prueba en el portal B2B y a los flujos de cupones QR, junto con el trabajo Backend, de diseño y de coordinación asignado para este sprint.

La fuente académica principal es «tareas sprint 8.pdf» (p. 1, asignación por integrante). El PDF completo se conserva fuera de Git según [D-005](../development/decisions.md#d-005--alcance-del-repositorio-de-desarrollo). Este registro resume las asignaciones y su punto de partida técnico. La definición del MVP se trata por separado en [producto](../product.md).

## 2. Responsabilidades académicas

| Integrante | Responsabilidad |
| --- | --- |
| Salma Galindo · Web B2B | Integrar Stripe en modo de prueba y gestionar y verificar la configuración del portal en Vercel. |
| Saúl Córdova · Frontend Flutter | Desarrollar e integrar el escáner QR y las vistas de gestión y validación de cupones. Apoyar la conexión de los flujos de cupones. |
| Diego Cardiel · Backend | Desarrollar los endpoints Supabase para cupones QR y las rutinas de optimización del sistema. |
| Paola Yamilete Mesta Marin · UI/UX | Apoyar la revisión de interfaces y formularios Web B2B respecto de Figma. |
| José Lira · Coordinación | Dar seguimiento a las integraciones de pagos y cupones del sprint. |

## 3. Estado inicial de las tareas

La base integrada comprobada es `main` en [`5c93a52`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/5c93a52b893b6ca17be9de70e004795e2847dbf9). Los estados distinguen código integrado, trabajo en rama y evidencia pendiente. El [estado técnico](../development/current-state.md) conserva el detalle de las ejecuciones históricas.

| Tarea | Estado inicial y evidencia |
| --- | --- |
| Stripe Test Mode y portal en Vercel | **Código integrado, operación pendiente de verificar.** El [PR #14](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/14) incorporó el portal y las rutas de checkout, verificación y webhook. Falta identificar la versión servida y comprobar el recorrido en modo de prueba, incluido el resultado del webhook. |
| Escáner y vistas Flutter | **Base integrada, pantalla en rama.** La rama `feature/mobile-qr-ui-s7-01c3a` ([`a1478c2`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/a1478c21508fd72817625c2a4f9c7bc4ff5256d0)) sigue fuera de `main`. Incluye cámara y entrada manual para la consulta turística. Hay pruebas con dobles y evidencia física parcial reportada. Quedan pendientes la integración de la pantalla, la prueba física del conjunto y la consulta autenticada remota. |
| Endpoints Supabase para QR | **Versionados fuera de `main`.** Los [PR #15](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/15) y [PR #17](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/17) seguían abiertos en este corte. Falta confirmar la versión desplegada, el contrato y los permisos del entorno de prueba. |
| Rutinas de optimización | **Alcance del sprint pendiente de precisar.** El optimizador presupuestario existente tiene cliente integrado y función [versionada en `4e1f6bf`](https://github.com/Saucot/Viex---Smart-Travel-Solutions/commit/4e1f6bff26cf14c7860cdb570e106c40bb67e833). Hay una ejecución histórica con Supabase registrada. La fuente académica no especifica qué rutinas de optimización incluye esta asignación. |
| Revisión B2B respecto de Figma | **Evidencia de revisión pendiente.** El portal y los formularios están versionados. Falta registrar la versión de diseño revisada y el resultado de la comparación. |
| Seguimiento de pagos y cupones | **Registro inicial.** El resultado del avance y las decisiones de coordinación se anotarán cuando haya evidencia o confirmación del equipo. |

## 4. Trabajo heredado de Sprint 7

- **Integrado en `main`.** [Modelo y servicio QR](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/18), [controlador de validación](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/19), [dependencia `mobile_scanner` 7.5.0](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/20) y [coordinador de captura](https://github.com/Saucot/Viex---Smart-Travel-Solutions/pull/21).
- **Confirmado.** La consulta turística admite entrada manual y por cámara según [D-011](../development/decisions.md#d-011--métodos-de-entrada-qr-para-turistas).
- **Pendiente.** Integrar la pantalla y verificarla con el APK candidato. La evidencia previa de cámara en el Galaxy S22 es parcial. La consulta autenticada contra Supabase sigue pendiente.

## 5. Dependencias entre frentes

- **Mobile y Backend.** La consulta turística solicita el estado del cupón a `validar-cupon-qr` con una sesión de viajero. La prueba conectada necesita el proyecto autorizado, una cuenta con perfil, cupones de prueba y el contrato de código y expiración.
- **Web y Backend.** El canje comercial registra el uso mediante una operación separada que requiere autorización del comercio. La consulta en Flutter es informativa y no consume el cupón. El portal integrado todavía carece de un recorrido conectado al canje.
- **Web, Stripe y Supabase.** Checkout, verificación del pago y webhook son operaciones distintas. Para comprobar el recorrido desplegado se necesita un entorno Stripe Test Mode, una sesión autorizada y evidencia del resultado de la escritura del webhook en Supabase. La [arquitectura transversal](../development/system-architecture.md) detalla los límites de cada operación.

## 6. Evidencia para el avance

- **Flutter.** SHA o APK identificado, resultado de las pruebas automatizadas y registro físico de cámara, entrada manual, permisos y salida de la vista. Registrar por separado la consulta autenticada si se confirma el entorno.
- **Web y Backend.** Versión desplegada, entorno de prueba y resultado de checkout, verificación y webhook. Para QR, registrar consulta turística y canje comercial como escenarios separados si ambos entran en el avance. Identificar la versión de la función y los permisos comprobados.
- **UI/UX y coordinación.** Referencia a la versión de Figma revisada, resultado de la comparación y acuerdos o pendientes del avance. Usar el [registro mínimo de evidencia](../quality/verification-and-acceptance.md#registro-mínimo-de-evidencia) para distinguir ejecución, limitaciones y aceptación.

## 7. Bloqueos y decisiones pendientes

- Confirmar el contenido exacto del QR, el formato y la zona horaria de `fecha_expiracion`, y la versión, los permisos y los datos de prueba de Supabase.
- Precisar qué vistas de gestión se esperan y si el avance incluye consulta turística, canje comercial o ambos. Precisar también qué rutinas de optimización corresponden al sprint.
- Confirmar la versión del portal servida en Vercel, el modo de Stripe y la vinculación entre cuenta y comercio para verificar el pago. En el [login Web de este corte](../../Web/app/login/page.js) se confirmó que el código registra `document.cookie` tras guardar el token de sesión y que el archivo contiene 35 bytes NUL al final. Sigue pendiente revisar el diagnóstico antes de compartir evidencia autenticada. La exposición en ejecución y el impacto de los bytes NUL en compilación o despliegue quedan sin comprobar.
- Acordar qué recorridos y evidencias revisará el equipo para el avance y el cierre. La asignación académica no fija criterios de aceptación para estos escenarios.

## 8. Avance semanal y cierre

| Registro | Resultados y referencias | Pendientes o decisión del equipo |
| --- | --- | --- |
| Avance semanal | Por registrar. | Por registrar. |
| Cierre del sprint | Por registrar. | Por registrar. |
