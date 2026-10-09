# Estado actual de VIEX

## Propósito

Este documento resume el estado técnico verificable del repositorio VIEX. Su función es distinguir con claridad lo que existe, lo que está preparado para uso futuro, lo que forma parte del alcance planificado y lo que todavía requiere una decisión.

Es una referencia técnica viva, no un roadmap, backlog, cronograma, manual de instalación ni historial de cambios. El estado de implementación se basa principalmente en los archivos actuales del repositorio y en consultas reproducibles.

## Cómo interpretar este documento

Se utilizan las siguientes clasificaciones:

| Estado | Significado |
| --- | --- |
| **VERIFICADO** | Existe evidencia directa y actual en el repositorio o en una consulta de lectura ejecutada durante esta revisión. |
| **CONFIRMADO** | Existe una decisión explícita del equipo que debe aplicarse. |
| **PREPARADO** | Existe una estructura o dependencia destinada a un uso posterior, pero la funcionalidad asociada aún no está implementada. |
| **PLANIFICADO** | Forma parte del alcance o propuesta documentada, pero no existe implementación verificable actual en el repositorio. |
| **PENDIENTE DE DEFINIR** | Hace falta una decisión o no existe una definición técnica suficiente. |
| **NO VERIFICADO EN EL REPOSITORIO** | Existe contexto externo o histórico, pero el contenido actual del repositorio no permite confirmar el resultado. |

Una dependencia instalada no demuestra una integración funcional. Una carpeta existente no demuestra que contenga funcionalidad. La ausencia de evidencia en el repositorio tampoco permite afirmar qué puede existir en documentación o sistemas externos.

## Resumen ejecutivo

| Área | Estado | Evidencia actual |
| --- | --- | --- |
| Proyecto Flutter en `Mobile/` | **VERIFICADO** | Existe un proyecto Flutter de tipo aplicación con plataforma Android. |
| Aplicación móvil | **VERIFICADO** | `lib/main.dart` conserva el contador predeterminado de Flutter. |
| Arquitectura académica | **PREPARADO** | Existen `models/`, `views/`, `controllers/` y `services/` sin implementación propia; cada una conserva únicamente `.gitkeep` para preservar la carpeta en Git. |
| Navegación | **PREPARADO** | `go_router` 18.0.1 está declarado y resuelto; no se utiliza en el código actual. |
| Consumo HTTP | **PREPARADO** | `http` 1.6.0 está declarado y resuelto; no existe una integración de API en el código actual. |
| Funcionalidades propias de VIEX | **PLANIFICADO** | No existe evidencia verificable en el repositorio de pantallas o flujos funcionales propios de VIEX. |
| Integraciones externas | **PLANIFICADO** | Supabase, Gemini, Mapbox y Stripe aparecen en el alcance, sin implementación verificable actual. |
| Portal web B2B | **PLANIFICADO** | No existe un módulo Next.js/Tailwind versionado en el repositorio actual. |
| Entorno técnico de referencia | **VERIFICADO** | Las versiones de Flutter, Dart y Git se consultaron durante esta revisión; la cadena Android está documentada y configurada para la línea base indicada. |
| Estado Git | **VERIFICADO** | `main` es la rama integrada y rastrea `origin/main`; el flujo colaborativo mediante ramas temporales y Pull Requests está confirmado. |
| Verificación ejecutable actual | **VERIFICADO** | El harness local obtuvo `PASS` el 2026-10-08 para restauración de dependencias, análisis, pruebas y compilación APK debug. `flutter run` no fue ejecutado. |

## Mobile

Estado verificable de `Mobile/`:

- Es un proyecto Flutter de tipo aplicación.
- La configuración y los archivos de plataforma presentes están orientados a Android.
- `lib/main.dart` contiene `MyApp`, `MyHomePage` y el contador generado por la plantilla de Flutter.
- `test/widget_test.dart` contiene la prueba predeterminada que comprueba el incremento del contador.
- No existen pantallas funcionales propias de VIEX verificables en el código actual.
- No se encontraron usos de `go_router` ni de `package:http` bajo `lib/` o `test/`.

La inspección de estos archivos confirma el estado del código, no su compilación o ejecución actual.

## Arquitectura Mobile

La arquitectura académica confirmada es:

```text
lib/
├── models/
├── views/
├── controllers/
├── services/
└── main.dart
```

| Elemento | Estado | Evidencia |
| --- | --- | --- |
| `models/` | **PREPARADO** | La carpeta no contiene implementación propia; conserva únicamente `.gitkeep` para preservarse en Git. |
| `views/` | **PREPARADO** | La carpeta no contiene implementación propia; conserva únicamente `.gitkeep` para preservarse en Git. |
| `controllers/` | **PREPARADO** | La carpeta no contiene implementación propia; conserva únicamente `.gitkeep` para preservarse en Git. |
| `services/` | **PREPARADO** | La carpeta no contiene implementación propia; conserva únicamente `.gitkeep` para preservarse en Git. |
| `main.dart` | **VERIFICADO** | Existe y conserva la aplicación predeterminada de Flutter. |

Esta estructura debe conservarse. No existe una decisión confirmada que autorice sustituirla por MVVM, Clean Architecture u otra arquitectura.

## Dependencias actuales

Las siguientes dependencias directas están verificadas mediante `pubspec.yaml` y `pubspec.lock`:

| Dependencia | Versión resuelta | Estado | Uso verificable actual |
| --- | --- | --- | --- |
| Flutter SDK | SDK | **VERIFICADO** | Base del módulo móvil. |
| `cupertino_icons` | 1.0.9 | **VERIFICADO** | Dependencia directa declarada con restricción `^1.0.8`. Su presencia no demuestra una funcionalidad propia de VIEX. |
| `go_router` | 18.0.1 | **PREPARADO** | Destinada a navegación; no se encontraron usos en el código actual. |
| `http` | 1.6.0 | **PREPARADO** | Destinada a consumo HTTP; no se encontró una integración de API. |
| `flutter_test` | SDK | **VERIFICADO** | Utilizada por la prueba predeterminada del contador. |
| `flutter_lints` | 6.0.0 | **VERIFICADO** | Reglas de análisis referenciadas mediante `analysis_options.yaml`. |

No se infiere ninguna funcionalidad únicamente a partir de estas dependencias.

## Integraciones y funcionalidades

La búsqueda en el código y configuración candidata de `Mobile/`, excluyendo documentación y artefactos generados, no encontró implementación verificable de los siguientes elementos:

| Elemento | Estado | Evidencia disponible |
| --- | --- | --- |
| Supabase | **PLANIFICADO** | Aparece en el alcance general; no existe evidencia verificable en el repositorio de una integración. |
| Gemini | **PLANIFICADO** | Aparece en el alcance general; no existe evidencia verificable en el repositorio de una integración. |
| Mapbox | **PLANIFICADO** | Aparece en el alcance general; no existe evidencia verificable en el repositorio de mapas o rutas integrados. |
| Stripe | **PLANIFICADO** | Aparece en el alcance general; no existe evidencia verificable en el repositorio de pagos integrados. |
| Autenticación | **PLANIFICADO** | No existe evidencia verificable en el código actual de un flujo de autenticación. |
| GPS y geofencing | **PLANIFICADO** | No existe evidencia verificable en el código actual de acceso GPS o geofencing. |
| Itinerarios | **PLANIFICADO** | No existe evidencia verificable en el código actual de generación o gestión de itinerarios. |
| Presupuesto | **PLANIFICADO** | No existe evidencia verificable en el código actual de control u optimización de presupuesto. |
| Misiones | **PLANIFICADO** | No existe evidencia verificable en el código actual de misiones. |
| Cupones QR | **PLANIFICADO** | No existe evidencia verificable en el código actual de cupones o lectura QR. |
| Portal Next.js y Tailwind | **PLANIFICADO** | No existe un módulo web versionado en la raíz actual del repositorio. |

Estas afirmaciones describen exclusivamente la evidencia disponible en el repositorio. No niegan la posible existencia de diseños, propuestas o material académico externo.

## Entorno técnico de referencia

Las versiones representan el entorno probado de referencia; no se afirma que todas sean el único entorno compatible.

| Componente | Versión o uso | Estado de evidencia |
| --- | --- | --- |
| Windows | Windows 11 | Entorno de referencia documentado. |
| Flutter | 3.47.5 stable | **VERIFICADO** mediante consulta durante esta fase. |
| Dart | 3.13.4 stable | **VERIFICADO** mediante consulta durante esta fase; viene incluido con Flutter. |
| Android SDK | 36 | Línea base Android documentada y utilizada por la configuración Flutter. |
| Android Platform | 36 | Línea base Android documentada. |
| Android Build Tools | 36.0.0 | Línea base Android documentada. |
| Android NDK | 28.2.13676358 | Versión de referencia documentada y proporcionada por Flutter 3.47.5. |
| Git para Windows | 2.55.0.windows.3 | **VERIFICADO** mediante consulta durante esta fase; no se presenta como versión mínima. |
| Visual Studio Code | Editor principal | Decisión confirmada del proyecto. |
| Android Studio | Herramientas Android | Utilizado principalmente para SDK, herramientas, emuladores y JDK. |

Visual Studio para Windows Desktop no es un requisito actual y Flutter Desktop para Windows no es un objetivo vigente.

## Estado de Git

Estado obtenido mediante consultas de lectura durante esta fase:

| Elemento | Estado | Evidencia |
| --- | --- | --- |
| Repositorio local | **VERIFICADO** | Git está inicializado en la raíz. |
| Rama integrada | **CONFIRMADO** | `main` es la línea integrada del proyecto y no se utiliza para desarrollo ordinario directo. |
| Commits | **VERIFICADO** | `HEAD` resuelve correctamente y existen commits que proporcionan una línea base histórica. |
| Remoto | **VERIFICADO** | `origin` utiliza `https://github.com/Saucot/Viex---Smart-Travel-Solutions.git` para fetch y push. |
| `origin/main` | **VERIFICADO** | La referencia remota existe. |
| Tracking | **VERIFICADO** | La rama local `main` rastrea `origin/main`. |
| Ramas de trabajo | **CONFIRMADO** | Cada cambio se prepara en una rama temporal asociada a una tarea; no existen ramas personales permanentes. |
| Prefijos de rama | **CONFIRMADO** | Son obligatorios `feature/`, `fix/`, `docs/`, `test/` y `chore/`, según el tipo real del cambio. |
| Integración en `main` | **CONFIRMADO** | Todo cambio destinado a `main` pasa mediante Pull Request y requiere al menos una aprobación de otro integrante. |
| Retiro de ramas | **CONFIRMADO** | Después del merge, una rama temporal se elimina tras comprobar que `main` contiene el cambio y que no queda trabajo pendiente. |

Esta sección debe actualizarse cuando cambie el historial local, el remoto, el tracking o el flujo real de colaboración.

## Documentación disponible

Los siguientes documentos existen actualmente:

- [README principal](../../README.md): descripción, alcance y estado general.
- [README de Mobile](../../Mobile/README.md): estado y operación del módulo Flutter.
- [Guía de contribución](../../CONTRIBUTING.md): restricciones confirmadas y prácticas de colaboración.
- [Preparación del entorno en Windows](setup-windows.md): configuración didáctica del entorno Flutter/Android.
- [Flujo de trabajo con Git y GitHub](git-workflow.md): explicación de la política Git confirmada.
- [Arquitectura](architecture.md): organización actual y restricciones arquitectónicas confirmadas.
- [Decisiones técnicas](decisions.md): decisiones confirmadas, propuestas y pendientes de definición.
- [Scripts de desarrollo](../../scripts/README.md): uso y alcance de las herramientas locales de verificación.
- `docs/development/current-state.md`: este documento de estado técnico.

La herramienta `scripts/verify-mobile.ps1` proporciona el harness local de verificación de Mobile; no es un documento ni constituye CI/CD.

La documentación académica completa, evidencias de sprint, minutas y materiales administrativos se conservan fuera del repositorio de desarrollo.

## Verificación actual

### Estado del código actual

La inspección de archivos confirma la plantilla de contador, la prueba predeterminada, las carpetas académicas sin implementación propia y las dependencias declaradas. Cada carpeta académica conserva únicamente `.gitkeep` para preservarse en Git; este archivo no constituye implementación. Esta es evidencia estática actual.

### Evidencia de ejecución actual

Fecha de verificación documentada: `2026-10-08`.

| Comprobación | Resultado | Evidencia |
| --- | --- | --- |
| `flutter pub get` | **PASS** | Finalizó con exit code 0 y `pubspec.lock` permaneció sin cambios. |
| `flutter analyze` | **PASS** | Finalizó con exit code 0 y reportó `No issues found`. |
| `flutter test` | **PASS** | Finalizó con exit code 0; la prueba disponible fue superada. |
| `flutter build apk --debug` | **PASS** | Finalizó con exit code 0 y generó `app-debug.apk`. |
| Harness local | **PASS** | `scripts/verify-mobile.ps1` devolvió exit code 0. |
| `flutter run` | **NO EJECUTADO** | Requiere comprobación manual con un destino Android disponible. |

La verificación confirma la línea base actual de Mobile. No demuestra que existan funcionalidades propias de VIEX ni sustituye la ejecución interactiva pendiente.

## Decisiones confirmadas

- La arquitectura académica de Mobile utiliza `models/`, `views/`, `controllers/`, `services/` y `main.dart`.
- El desarrollo principal está orientado a Android.
- El entregable contempla un APK Android.
- Visual Studio Code es el editor principal.
- Android Studio se utiliza principalmente para herramientas, SDK, emuladores y JDK de Android.
- El repositorio se utiliza exclusivamente para desarrollo; la documentación académica completa se conserva fuera.
- No deben introducirse secretos privados en el repositorio ni incrustarse dentro del APK.
- Las dependencias o integraciones deben incorporarse solo cuando exista necesidad y correspondan al alcance aprobado.
- `main` es la rama integrada y el desarrollo ordinario se realiza en ramas temporales por tarea.
- Los prefijos de rama obligatorios son `feature/`, `fix/`, `docs/`, `test/` y `chore/`; no existen ramas personales permanentes.
- Todo cambio destinado a `main` se integra mediante Pull Request con al menos una aprobación de otro integrante.
- Las ramas integradas se eliminan después de comprobar que `main` contiene el cambio y que no queda trabajo pendiente.

## Política Git confirmada

El flujo colaborativo confirmado es:

```text
main
  ↑
Pull Request + mínimo 1 aprobación
  ↑
feature/*  fix/*  docs/*  test/*  chore/*
  ↑
rama temporal por tarea
```

No se realiza desarrollo ordinario directamente sobre `main`, no se mantienen ramas personales permanentes y los cinco prefijos indicados son obligatorios.

## Pendientes de definir

| Pendiente | Evidencia |
| --- | --- |
| Reglas Git adicionales | Cualquier nuevo prefijo o requisito adicional requiere una decisión posterior. |
| Identidad Android definitiva | `namespace` y `applicationId` continúan como `com.example.viex`, acompañados por un comentario de plantilla que solicita definir un identificador propio. |
| Firma release | La configuración `release` utiliza actualmente la firma debug y contiene un pendiente generado por Flutter. |
| Contratos de APIs futuras | No existen contratos versionados y verificables en el repositorio. |
| Detalles de integraciones planificadas | No hay suficiente base para definir configuración, contratos, modelos o flujos de Supabase, Gemini, Mapbox, Stripe y demás capacidades futuras. |

## Riesgos y observaciones

- `com.example.viex` es un identificador provisional de plantilla; requiere una decisión antes de una distribución definitiva, pero no bloquea la documentación de la línea base.
- La configuración `release` todavía usa firma debug; no representa una configuración final de publicación.
- Existe una verificación reproducible reciente de análisis, pruebas y compilación APK debug; `flutter run` no fue reproducido porque no había un destino Android disponible.
- La documentación deberá actualizarse si cambia la URL oficial, el tracking o el estado de sincronización del repositorio.
- La presencia de dependencias preparadas puede confundirse con funcionalidad implementada si no se conserva la clasificación de este documento.

Estas observaciones no se clasifican actualmente como bloqueos para la documentación del repositorio.

## Criterio de actualización

Actualizar este documento cuando cambie el estado técnico real, por ejemplo cuando:

- Una funcionalidad pase de planificada a implementada y exista evidencia verificable.
- Se agregue o configure una integración.
- Cambie de forma relevante el estado Git documentado, el remoto oficial, el tracking de la rama principal o el flujo real de colaboración.
- Cambie una decisión técnica confirmada.
- Cambie la arquitectura académica mediante una decisión aprobada.
- Cambie la línea base de herramientas.
- Una nueva verificación reproduzca el estado de análisis, pruebas, compilación o ejecución.
- Se agregue o retire documentación técnica relevante.

No utilizar este archivo como historial cronológico. Una vez que existan commits, Git conservará el historial de sus modificaciones.
