# Contribuir a VIEX

## Propósito

Esta guía reúne los criterios básicos para preparar, desarrollar, verificar y entregar cambios en VIEX. Su objetivo es mantener contribuciones pequeñas, comprensibles, seguras y coherentes con el estado real del proyecto.

Los procedimientos detallados de la política Git confirmada se encuentran en la [guía de flujo de trabajo](docs/development/git-workflow.md).

## Antes de comenzar

Antes de modificar archivos:

1. Entender el objetivo concreto de la tarea.
2. Revisar los archivos existentes relacionados con el cambio.
3. Confirmar que el trabajo corresponde al sprint, requisito o decisión vigente.
4. Identificar qué archivos necesitan cambiar y evitar ampliar el alcance.
5. Revisar el estado del repositorio.
6. Consultar la [guía detallada del flujo Git](docs/development/git-workflow.md) antes de iniciar una rama de trabajo.

No convertir una idea, propuesta o posibilidad en un requisito implementado sin aprobación. Si falta información necesaria, documentar la incertidumbre y solicitar una decisión antes de asumirla.

### Antes de la primera contribución

Un integrante nuevo debe comprender el [estado técnico actual](docs/development/current-state.md), la [arquitectura del repositorio](docs/development/architecture.md), las [decisiones vigentes](docs/development/decisions.md), el [flujo Git confirmado](docs/development/git-workflow.md) y las restricciones de esta guía antes de preparar su primera contribución. Esta lectura no sustituye la revisión del alcance concreto de la tarea.

## Principios de contribución

### Restricciones y criterios confirmados

- Mantener el trabajo dentro del alcance aprobado de la tarea, sprint o requisito correspondiente.
- No convertir una idea, propuesta o posibilidad en un requisito implementado sin aprobación.
- Respetar la arquitectura académica actual de `Mobile/` y no sustituirla por otra sin una decisión previa.
- No introducir secretos, credenciales privadas ni material de firma dentro del repositorio o del APK.
- No actualizar arbitrariamente Flutter, Dart, Gradle, Android SDK, NDK o dependencias cuando el cambio afecte la línea base vigente; debe existir una necesidad técnica y una revisión del impacto.
- No considerar una tarea terminada únicamente porque exista código; debe acompañarse de evidencia pertinente.

### Prácticas recomendadas de contribución

Estas prácticas favorecen cambios revisables y coherentes, pero no deben interpretarse por sí solas como acuerdos formales del equipo:

- Mantener los cambios pequeños y enfocados.
- Evitar modificar archivos no relacionados.
- Revisar el código y la documentación existentes antes de cambiarlos.
- Evitar reescribir archivos completos cuando una modificación localizada sea suficiente.
- Evitar refactorizar código ajeno al objetivo actual.
- Evitar abstracciones, capas o configuraciones sin una necesidad concreta.
- Mantener claridad y legibilidad acordes con el nivel actual del proyecto.
- No ocultar errores para conseguir que una verificación parezca correcta.
- Revisar las advertencias y entender su causa antes de silenciarlas.
- Mantener commits pequeños y descriptivos cuando el flujo de commits esté habilitado.

## Arquitectura Mobile

Las contribuciones bajo `Mobile/` deben respetar la arquitectura académica actual:

```text
lib/
├── models/
├── views/
├── controllers/
├── services/
└── main.dart
```

No sustituirla por MVVM, Clean Architecture u otra arquitectura por iniciativa propia. Un cambio de arquitectura requiere explicar el problema, proponer la alternativa, evaluar sus consecuencias y esperar una decisión del equipo.

La responsabilidad general de cada carpeta y el estado técnico del módulo se describen en el [README de Mobile](Mobile/README.md).

## Dependencias

Antes de agregar una dependencia debe existir:

- Un problema concreto que resuelva.
- Una justificación técnica.
- Una comprobación de compatibilidad con el entorno actual.
- La confirmación de que el proyecto no dispone ya de una solución suficiente.

No agregar paquetes redundantes ni instalarlos solo por popularidad. No actualizar dependencias existentes sin una razón concreta y una revisión del impacto.

Cuando un cambio altere dependencias, documentar por qué son necesarias y verificar que la restauración, el análisis, las pruebas y la compilación pertinente continúan funcionando.

## Verificación

La verificación debe corresponder al tipo y riesgo del cambio. Para una comprobación general de Mobile está disponible el harness local, que puede ejecutarse desde la raíz del repositorio:

```powershell
.\scripts\verify-mobile.ps1
```

El harness no es CI ni constituye por sí solo un requisito formal para todo tipo de contribución. Las comprobaciones individuales siguen siendo útiles según el alcance del cambio.

Desde la carpeta `Mobile/`:

```powershell
flutter pub get
flutter analyze
flutter test
```

Cuando el cambio pueda afectar la compilación Android:

```powershell
flutter build apk --debug
```

Cuando corresponda una prueba manual, prepara el destino Android con la [guía de Windows](docs/development/setup-windows.md#emulador-o-dispositivo-android). Desde `Mobile/`, el perfil de demostración se inicia con el identificador del dispositivo y un token público de Mapbox:

```powershell
flutter run -d "<ID_ANDROID>" "--dart-define=ACCESS_TOKEN=<TOKEN_PUBLICO_MAPBOX>"
```

Sustituye los marcadores solo en el entorno local. Para probar Auth y Supabase, o generar un APK debug que arranque tras instalarlo, usa los perfiles del [README de Mobile](Mobile/README.md#ejecución-en-android) y sus [comandos de compilación](Mobile/README.md#apk-debug-para-instalar-en-android). `flutter build apk --debug` sin argumentos sirve como comprobación técnica de compilación.

No todos los cambios requieren exactamente la misma secuencia. La persona que entrega el cambio debe ejecutar las verificaciones pertinentes y reportar con precisión qué comprobó y cuál fue el resultado. Estos comandos son verificaciones locales; no deben describirse como CI.

## Seguridad

Nunca contribuir:

- Archivos `.env` reales.
- Contraseñas.
- Tokens.
- API keys privadas.
- Claves `service-role` de Supabase.
- Claves privadas.
- Credenciales de cuentas de servicio.
- Keystores privados o material de firma.
- Secretos destinados a servicios del lado servidor.

No incrustar secretos privados dentro de Dart ni del APK. `.gitignore` reduce riesgos, pero cada persona debe revisar el estado y los cambios preparados antes de compartirlos.

## Flujo Git confirmado

El equipo confirmó el siguiente flujo de colaboración:

```text
main
  ↑
Pull Request + mínimo 1 aprobación
  ↑
feature/*  fix/*  docs/*  test/*  chore/*
  ↑
rama temporal por tarea
```

- `main` es la rama integrada y no se utiliza para desarrollo ordinario directo.
- Cada tarea o cambio concreto se prepara en una rama temporal; no existen ramas personales permanentes.
- Toda rama temporal utiliza obligatoriamente `feature/`, `fix/`, `docs/`, `test/` o `chore/`, según el tipo real del cambio.
- Todo cambio destinado a `main` se integra mediante Pull Request.
- Cada Pull Request hacia `main` requiere al menos una aprobación de otro integrante con contexto suficiente.
- Después del merge, la rama temporal se elimina cuando se haya comprobado que `main` contiene el cambio y que no queda trabajo pendiente.

La rama representa una unidad de trabajo, no a la persona que la realiza. Los comandos, precauciones y ejemplos se explican en [Flujo de trabajo con Git y GitHub](docs/development/git-workflow.md).

## Pull Requests y revisión

Existe un remoto oficial configurado en GitHub. Todo cambio destinado a `main` debe pasar mediante Pull Request. Cada solicitud debe incluir, según corresponda:

- Propósito del cambio.
- Cambios principales.
- Forma en que se verificó.
- Capturas cuando el cambio sea visual y aporten evidencia útil.
- Riesgos, limitaciones o pendientes conocidos.
- Relación con la tarea o requisito correspondiente.

Una revisión debe comprobar, en función del cambio:

- Que el alcance corresponda a la tarea.
- Que el resultado funcione de acuerdo con la evidencia presentada.
- Que las pruebas y verificaciones sean pertinentes.
- Que el código y la documentación sean claros.
- Que no existan archivos accidentales, secretos o cambios no relacionados.
- Que las dependencias nuevas estén justificadas.
- Que se haya considerado el impacto sobre otras partes del proyecto.

Cada Pull Request hacia `main` requiere al menos una aprobación de otro integrante con contexto suficiente sobre el área afectada. Ninguna persona específica es un gatekeeper obligatorio.

## Commits

Cuando el flujo de commits esté habilitado, cada commit debe:

- Ser pequeño y coherente.
- Describir realmente el cambio registrado.
- Evitar mezclar tareas no relacionadas.

La convención sencilla propuesta utiliza:

- `feat:` para funcionalidad.
- `fix:` para correcciones.
- `docs:` para documentación.
- `test:` para pruebas.
- `chore:` para mantenimiento o configuración.

Esta convención sigue pendiente de aprobación formal. No agregar automáticamente firmas como `Co-authored-by`, `Generated-by AI` o atribuciones a ChatGPT, Codex u otras herramientas, salvo que el equipo adopte expresamente una política distinta.

## Uso de herramientas de IA

Las herramientas de IA no son integrantes ni autoras responsables del equipo. Si una herramienta ayuda a generar o modificar contenido, la persona responsable debe:

- Revisar el resultado.
- Entender el cambio que entrega.
- Ejecutar las verificaciones pertinentes.
- Asumir responsabilidad por la contribución.

La persona responsable decide y ejecuta los commits, la publicación, la apertura de Pull Requests y los merges. No atribuir automáticamente commits o autoría a una herramienta.

## Cuándo una tarea está terminada

Una tarea no está terminada únicamente porque exista código. Debe existir evidencia pertinente y reproducible, por ejemplo:

- Análisis sin errores relevantes.
- Pruebas apropiadas.
- Compilación correcta.
- Ejecución manual.
- Revisión visual.
- Otra comprobación adecuada al tipo de cambio.

No todas las tareas requieren todas las evidencias. La selección depende del alcance y del riesgo, pero debe comunicarse qué se verificó y qué no pudo verificarse.

Consulta [Verificación y aceptación de VIEX](docs/quality/verification-and-acceptance.md) para relacionar requisitos, pruebas y evidencia de aceptación.

## Mantener documentación actualizada

Revisar el documento correspondiente cuando cambie el comportamiento, la arquitectura, el entorno o el procedimiento de desarrollo. El [estado técnico](docs/development/current-state.md#criterio-de-actualización) recoge la integración, las ramas relevantes y las evidencias con fecha, versión y alcance. La [guía Git](docs/development/git-workflow.md) contiene los procedimientos de colaboración. Una decisión confirmada se registra en [decisiones técnicas](docs/development/decisions.md) cuando exista aprobación explícita.

Mantener los cambios documentales dentro del alcance que los originó.

## Guías relacionadas

- [README principal](README.md)
- [README de Mobile](Mobile/README.md)
- [Preparación del entorno en Windows](docs/development/setup-windows.md)
- [Flujo de trabajo con Git y GitHub](docs/development/git-workflow.md)
