# Flujo de trabajo con Git y GitHub

## Objetivo

Esta guía explica un flujo inicial y seguro para colaborar en VIEX mediante Git y su repositorio remoto oficial en GitHub. Está dirigida especialmente a integrantes con experiencia limitada en control de versiones.

Los comandos son ejemplos para ejecutar manualmente después de revisar el estado del repositorio. Incluirlos aquí no significa que hayan sido ejecutados. La política de ramas, Pull Requests y revisión descrita en esta guía fue confirmada por el equipo; la convención de mensajes de commit continúa como propuesta.

## Identificar el repositorio y la rama

Desde la terminal en la que vas a trabajar, ejecuta estas consultas antes de editar:

```powershell
git rev-parse --show-toplevel
git rev-parse --git-common-dir
git branch --show-current
git status --short --branch --untracked-files=all
git log -1 --oneline --decorate
git remote get-url origin
git worktree list --porcelain
```

- `--show-toplevel` identifica la raíz del árbol de trabajo actual. `--git-common-dir` identifica el directorio Git compartido y puede devolver una ruta relativa.
- Comprueba que la rama, el commit y el remoto correspondan a la tarea. Si no aparece una rama activa, comprueba si estás en un HEAD separado. Si la raíz o la rama no coinciden con lo esperado, identifica el checkout correcto antes de editar.
- El remoto oficial de VIEX es `https://github.com/Saucot/Viex---Smart-Travel-Solutions.git`. Para consultar el SHA publicado de `main` sin actualizar referencias locales, usa `git ls-remote origin refs/heads/main`.

## Conceptos básicos

### Git

Git es el sistema de control de versiones que registra la evolución de los archivos. Permite comparar cambios, crear puntos de historia y trabajar en ramas sin depender de una conexión permanente a internet.

### GitHub

GitHub es un servicio que puede alojar un repositorio Git remoto y facilitar revisión, discusión y Pull Requests. Git y GitHub no son lo mismo: Git funciona localmente; GitHub es uno de los servicios que puede hospedar y coordinar un repositorio remoto.

### Repositorio local

Un clon tiene su propia copia local de los objetos y referencias de Git y suele incluir un árbol de trabajo inicial. Distintos clones se sincronizan a través del remoto. Dentro de un mismo clon pueden coexistir varios worktrees.

### Repositorio remoto

Es una copia compartida del repositorio alojada en un servicio como GitHub. Permite intercambiar commits entre integrantes. VIEX utiliza actualmente el remoto oficial `origin`.

### Working tree

El working tree, o árbol de trabajo, es la carpeta con los archivos visibles del checkout. Un worktree vinculado comparte objetos y referencias con el repositorio del que se creó, y tiene su propia carpeta, `HEAD` e índice. Git normalmente impide tener la misma rama activa en dos worktrees.

### Staging

El staging es el área donde se seleccionan los cambios que formarán parte del próximo commit. `git add` prepara cambios; no crea un commit ni los sube a GitHub.

### Commit

Un commit registra un punto coherente de la historia local con autor, fecha y mensaje. Crear un commit no equivale a subirlo al remoto.

### Branch

Una branch, o rama, es una línea de trabajo. Permite desarrollar una tarea de forma separada hasta que esté lista para revisión e integración.

### main

`main` es la rama integrada del proyecto. En el equipo, `main` local es una rama que puede apuntar a un commit distinto del publicado. `origin/main` es la referencia guardada localmente del último estado conocido del remoto. La rama temporal activa es donde se desarrolla la tarea y tiene su propio `HEAD`. Una actualización de `origin/main` no mueve por sí sola la rama local `main` ni las ramas de tarea.

### Upstream

El upstream es la rama de seguimiento configurada para una rama local. Puede consultarse con `git branch -vv`. Si existe, `git status -sb` compara la rama activa con su upstream según las referencias locales. Una rama temporal nueva puede no tener upstream hasta publicarse.

### origin

`origin` es el nombre convencional que Git suele asignar al remoto principal al clonar un repositorio. No es una palabra especial ni garantiza por sí solo que el remoto exista. En VIEX, `origin` está configurado con la URL oficial del proyecto.

### Fetch

`git fetch` descarga objetos y actualiza las referencias de seguimiento que correspondan. No integra cambios en la rama activa. Los worktrees del mismo repositorio comparten esas referencias.

### Pull

`git pull` obtiene cambios del upstream de la rama activa y trata de integrarlos en esa rama. Su efecto depende de qué rama está activa y de cómo esté configurado su seguimiento remoto.

### Push

`git push` envía commits locales a un remoto. No debe confundirse con `git commit`: primero se registra localmente y después, cuando corresponda, se comparte.

### Pull Request

Un Pull Request es una solicitud de revisión e integración entre ramas en GitHub. Permite examinar diferencias, discutir cambios, comprobar verificaciones y decidir si el trabajo debe integrarse. No realiza un merge automático por el simple hecho de crearse.

### Merge

Un merge combina cambios de una rama con otra. Puede completarse automáticamente o requerir resolución manual si existen cambios incompatibles.

### Conflicto

Un conflicto ocurre cuando Git no puede decidir por sí solo cómo combinar cambios. Requiere revisar los archivos afectados y elegir manualmente el contenido correcto.

## Primera configuración personal

Comprobar que Git esté disponible:

```powershell
git --version
```

Cada integrante debe configurar su propia identidad:

```powershell
git config --global user.name "<NOMBRE_DEL_INTEGRANTE>"
git config --global user.email "<CORREO_DEL_INTEGRANTE>"
```

Comprobar los valores guardados:

```powershell
git config --global user.name
git config --global user.email
```

Los valores entre ángulos son placeholders. Deben sustituirse por la identidad real del integrante y nunca por los datos de otra persona.

## Clonar VIEX

El repositorio oficial puede clonarse con:

```powershell
git clone https://github.com/Saucot/Viex---Smart-Travel-Solutions.git
Set-Location Viex---Smart-Travel-Solutions
```

Si la visibilidad o las reglas de acceso del repositorio requieren autorización, el integrante deberá autenticarse con una cuenta que tenga acceso. Esta guía no afirma si el repositorio es público o privado.

## Flujo confirmado para el repositorio

La siguiente organización resume la política D-009 confirmada por el equipo. [Registro de decisiones](decisions.md#d-009--flujo-git-colaborativo)

```text
main
  ↑
Pull Request + mínimo 1 aprobación
  ↑
feature/*  fix/*  docs/*  test/*  chore/*
  ↑
rama temporal por tarea
```

Prefijos obligatorios:

| Prefijo | Uso obligatorio |
| --- | --- |
| `feature/` | Nueva funcionalidad o capacidad del producto. |
| `fix/` | Corrección de un defecto o comportamiento incorrecto. |
| `docs/` | Cambios exclusivamente o principalmente documentales. |
| `test/` | Trabajo enfocado en pruebas. |
| `chore/` | Mantenimiento, configuración o tareas técnicas que no constituyen una funcionalidad del producto. |

Ejemplos de nombres descriptivos:

```text
feature/login-ui
feature/supabase-auth
fix/navigation-error
docs/update-git-workflow
test/login-controller
chore/update-gitignore
```

El sufijo debe describir brevemente la tarea o el cambio. El prefijo debe corresponder al tipo real de trabajo. Estos nombres son ejemplos de nomenclatura; no confirman que las tareas representadas estén aprobadas o implementadas. Cualquier prefijo obligatorio adicional requiere una nueva decisión del equipo.

### Sin ramas personales permanentes

No se mantienen ramas permanentes por integrante. Cada rama representa una tarea o cambio concreto, no a la persona que la realiza. Por tanto, no deben crearse ramas como `saul`, `diego`, `paola`, `salma`, `jose` ni equivalentes personales permanentes. Esta regla:

- Reduce la mezcla de trabajos no relacionados.
- Facilita Pull Requests pequeños y enfocados.
- Permite eliminar una rama temporal cuando la tarea termina.
- Mantiene la autoría de cada persona en los commits.

## Flujo normal de una contribución

1. Actualizar `main` desde el remoto.
2. Crear una rama temporal con el prefijo obligatorio que corresponda al cambio real.
3. Realizar el cambio sin ampliar innecesariamente su alcance.
4. Ejecutar las verificaciones pertinentes.
5. Revisar y registrar commits coherentes.
6. Publicar la rama temporal.
7. Abrir un Pull Request hacia `main`.
8. Obtener al menos una aprobación de otro integrante.
9. Realizar el merge una vez atendida la revisión.
10. Comprobar que `main` contiene el cambio integrado.
11. Eliminar la rama temporal local y remota cuando se confirme que no conserva trabajo pendiente.

## Antes de comenzar una tarea

Identifica el repositorio, la rama y los archivos pendientes con las [consultas iniciales](#identificar-el-repositorio-y-la-rama). Si ya existe una rama o un worktree de la tarea, continúa allí después de comprobar su estado. Para una tarea nueva, parte de la línea integrada actualizada. En un checkout limpio, si `main` no está activa en otro worktree, sigue el procedimiento de [actualización de main](#actualizar-main). Una vez confirmada la base, crea la rama con el prefijo que corresponda:

```powershell
git switch -c feature/nombre-de-tarea
```

Si necesitas mantener otra tarea abierta, puedes preparar la rama nueva en un worktree separado.

## Trabajar con varios worktrees

1. Ejecuta `git worktree list --porcelain` y localiza la carpeta y rama de cada checkout. Si la rama requerida ya está activa, abre su carpeta y verifica raíz, rama, commit y estado.
2. Antes de crear un worktree para una tarea nueva, comprueba que la rama y la ruta elegidas estén libres, y que la base corresponda a la versión integrada acordada. Desde la raíz devuelta por `git rev-parse --show-toplevel`, las consultas son:

   ```powershell
   git branch --list "feature/nombre-de-tarea"
   Test-Path -LiteralPath "../viex-nombre-de-tarea"
   git log -1 --oneline origin/main
   ```

   Si la rama o la ruta ya existen, revisa a qué trabajo pertenecen antes de continuar. Si la referencia local del remoto está atrasada, actualízala únicamente cuando corresponda y esté autorizado.

3. Con una base comprobada y permiso para crear la rama, un ejemplo para una tarea nueva es:

   ```powershell
   git worktree add -b feature/nombre-de-tarea "../viex-nombre-de-tarea" origin/main
   ```

   La ruta es un ejemplo relativo que puedes adaptar. Abre una terminal en el nuevo checkout y repite las consultas iniciales antes de editar. Cada operación sobre archivos se realiza desde el checkout de la tarea. Las referencias de seguimiento son compartidas.

4. Si un checkout contiene cambios, archivos sin seguimiento o recursos locales que otro trabajo necesita, consérvalo hasta entender su propósito. Antes de retirar un worktree, revisa su rama, commits y archivos, incluidos los ignorados con `git status --short --ignored`. No fuerces su retirada para liberar una rama.

## Ver en qué estado estoy

```powershell
git status --short --branch --untracked-files=all
git diff
git diff --staged
git branch -vv
```

- Sin entradas de archivos debajo del encabezado de rama, el árbol de trabajo y el staging están limpios para el alcance que muestra Git. Los archivos ignorados se consultan aparte.
- En el estado corto, la primera columna corresponde al índice y la segunda al árbol de trabajo. ` M` indica una modificación sin preparar, `M ` una modificación en staging y `??` un archivo sin seguimiento. Un mismo archivo puede tener cambios preparados y pendientes.
- `git diff` muestra cambios rastreados sin preparar. `git diff --staged` muestra cambios preparados para el próximo commit. Inspecciona los archivos nuevos directamente si todavía aparecen como `??`.

## Revisar cambios

Revisar cambios de archivos rastreados que todavía no están preparados:

```powershell
git diff
```

Revisar cambios que ya están en staging:

```powershell
git diff --staged
```

Estos comandos ayudan a detectar modificaciones accidentales antes de crear un commit.

## Agregar cambios al staging

Primero revisar:

```powershell
git status
```

Para integrantes nuevos se recomienda preparar archivos concretos:

```powershell
git add Mobile/lib/main.dart
```

La forma general es:

```powershell
git add "<RUTA_DEL_ARCHIVO>"
```

`git add .` agrega todos los cambios visibles bajo el directorio actual. Solo debe utilizarse después de revisar cuidadosamente `git status`; no es la opción predeterminada recomendada para principiantes.

Después de agregar, revisar otra vez:

```powershell
git status
git diff --staged
```

## Crear un commit

Un commit debe representar un cambio coherente y verificable:

```powershell
git commit -m "feat: add base map view"
```

El commit registra el cambio en la historia local. No lo sube automáticamente a GitHub.

Como convención sencilla propuesta para VIEX pueden utilizarse estos prefijos:

| Prefijo | Tipo de cambio |
| --- | --- |
| `feat:` | Funcionalidad. |
| `fix:` | Corrección. |
| `docs:` | Documentación. |
| `test:` | Pruebas. |
| `chore:` | Mantenimiento o configuración. |

Ejemplos:

```text
feat: add base map view
fix: correct map initialization
docs: update Flutter setup
test: add itinerary parsing tests
chore: adjust repository configuration
```

Esta es una convención propuesta y reducida. No significa que el equipo haya adoptado formalmente la especificación completa de Conventional Commits.

## Subir una rama por primera vez

Con el remoto oficial configurado, una rama nueva podría publicarse con:

```powershell
git push -u origin feature/mobile-mapbox
```

- `push` envía commits al remoto.
- `origin` identifica el remoto principal en este ejemplo.
- `-u` configura la relación de seguimiento entre la rama local y la remota.
- La rama local queda vinculada a su upstream para que Git pueda mostrar la divergencia y usar el seguimiento configurado.

El comando solo debe ejecutarse desde la rama correcta, después de revisar cambios, commits y secretos.

## Pull Requests y revisión

Todo cambio destinado a `main` debe integrarse mediante Pull Request:

```text
rama temporal → Pull Request → mínimo 1 aprobación → merge → main
```

Cada Pull Request debe describir, según corresponda:

- El objetivo del cambio.
- Los cambios principales.
- La verificación realizada.
- Los riesgos o limitaciones conocidos.
- La relación con la tarea correspondiente.

Además, debe permitir:

- Revisar diferencias.
- Discutir decisiones.
- Comprobar pruebas relevantes.
- Detectar errores o archivos accidentales.
- Solicitar ajustes.
- Decidir si el cambio está listo para integrarse.

Todo Pull Request hacia `main` requiere al menos una aprobación de otro integrante con contexto suficiente. Una aprobación satisface la política actual. No se asigna esta responsabilidad permanentemente a una persona específica ni se establece un gatekeeper personal.

## Revisar la rama de otra persona sin hacer merge

Si las referencias locales ya contienen la rama que vas a revisar, compara los commits y cambios sin cambiar de checkout. Sustituye el ejemplo por la referencia real:

```powershell
git log --oneline origin/main..origin/feature/gemini-itineraries
git diff origin/main...origin/feature/gemini-itineraries
```

La comparación con tres puntos muestra el diff de la rama de origen desde su ancestro común con `origin/main`. Si las referencias están atrasadas, `git fetch origin` puede actualizarlas con autorización. Para ejecutar el código, primero verifica si ya hay un worktree de esa rama y revisa su estado.

## Actualizar una rama remota ya existente

Antes de actualizar, revisa la rama, su upstream y el estado de los archivos con `git branch -vv` y `git status`. Cuando el checkout esté limpio y la rama siga al upstream esperado, `git pull --ff-only` permite avanzar si no han divergido. Si Git informa una divergencia, revisa los commits antes de decidir cómo integrarlos.

## Actualizar main

Localiza primero `main` con `git worktree list`. Si ya está activa en un worktree, usa esa carpeta. En un checkout limpio donde pueda activarse, ejecuta `git switch main` y confirma que el comando tuvo éxito y que `git branch --show-current` devuelve `main` antes de seguir.

Verifica el estado del árbol y compara las referencias locales con `git rev-list --left-right --count main...origin/main`. Con el remoto oficial comprobado y autorización para actualizar, ejecuta desde `main`:

```powershell
git pull --ff-only origin main
```

`--ff-only` evita un merge implícito si la rama ha divergido. Si el comando falla, revisa las diferencias. El desarrollo ordinario se realiza en la rama temporal de la tarea, con Pull Request hacia `main`.

## Actualizar una feature con cambios de main

Confirma primero la versión integrada que incorporarás. Si usas `main` local, comprueba que esté actualizada en su checkout. Desde el worktree de la rama temporal, verifica con `git branch --show-current` y `git status` que la rama sea la correcta y que el árbol esté limpio. Si corresponde integrar la base, una opción es ejecutar `git merge main` y revisar el estado después. Los conflictos requieren revisión humana.

## Conflictos

Un conflicto indica que Git necesita una decisión humana para combinar cambios.

Flujo inicial seguro:

1. Consultar el estado:

   ```powershell
   git status
   ```

2. Identificar los archivos marcados con conflicto.
3. Abrirlos y revisar las secciones delimitadas por Git.
4. Conservar o combinar manualmente el contenido correcto.
5. Eliminar los marcadores de conflicto una vez resuelto el archivo.
6. Preparar cada archivo resuelto:

   ```powershell
   git add "<ARCHIVO_RESUELTO>"
   ```

7. Revisar nuevamente:

   ```powershell
   git status
   git diff --staged
   ```

8. Continuar la operación según las instrucciones que muestre Git. En un merge que requiera commit, registrar el resultado únicamente después de verificarlo.

No deben utilizarse comandos destructivos como respuesta automática a un conflicto. Si el estado no se entiende, detenerse y solicitar revisión antes de descartar cambios.

## Después de integrar una rama

Una rama temporal puede eliminarse únicamente después de confirmar que:

- El Pull Request fue integrado.
- `main` contiene el cambio.
- No queda trabajo pendiente en la rama.

Consulta cómo [actualizar main](#actualizar-main) en su checkout. Antes de eliminar la rama temporal, revisa `git worktree list`. Si la rama está activa en otra carpeta, comprueba allí los cambios locales, los archivos ignorados y las dependencias de otros trabajos. Conserva el worktree mientras tenga trabajo o recursos pendientes.

Eliminar la rama remota cuando ya no conserve trabajo pendiente:

```powershell
git push origin --delete "<RAMA>"
```

Eliminar después la rama local integrada:

```powershell
git branch -d "<RAMA>"
```

La opción `-d` normalmente evita eliminar una rama que Git no reconoce como integrada. No debe utilizarse `git branch -D` como procedimiento normal. No eliminar ninguna rama antes de verificar el merge, confirmar que `main` contiene el cambio y comprobar que no queda trabajo pendiente.

## Archivos que no deben subirse

No deben compartirse:

- Archivos `.env` reales.
- Secretos, tokens o API keys privadas.
- Credenciales y archivos de cuentas de servicio.
- Keystores privados o material de firma.
- `build/`.
- `.dart_tool/`.
- Cachés y archivos locales ignorados.

`.gitignore` ayuda a excluir archivos, pero no sustituye la revisión manual:

```powershell
git status
```

Si aparece un archivo sensible, no debe agregarse al staging ni incluirse en un commit.

## Antes de un commit

Desde la raíz del repositorio, revisar:

```powershell
git status
git diff
```

Después ejecutar las verificaciones pertinentes. Para una comprobación general de Mobile, desde la raíz del repositorio está disponible el harness local:

```powershell
.\scripts\verify-mobile.ps1
```

Las verificaciones específicas también pueden ejecutarse individualmente desde `Mobile/`:

```powershell
Set-Location Mobile
flutter analyze
flutter test
```

Según el tipo y riesgo del cambio también puede ser apropiado:

```powershell
flutter build apk --debug
```

Para volver a la raíz del repositorio:

```powershell
Set-Location ..
```

Tanto el harness como estas verificaciones individuales son locales. Para arrancar en Android o compilar un APK debug con configuración pública, consulta la [guía de Mobile](../../Mobile/README.md#ejecución-en-android).

## Antes de un push

Confirmar:

- Que la rama activa sea la correcta.
- Que el working tree tenga el estado esperado.
- Que no se hayan agregado secretos o archivos generados.
- Que los commits pertenezcan a la tarea.
- Que las verificaciones relevantes hayan terminado correctamente.

Comandos de apoyo:

```powershell
git branch --show-current
git status
git log --oneline -n 10
```

## Errores comunes para principiantes

### Trabajar accidentalmente en main

Comprobar la rama antes de editar. El desarrollo ordinario directo en `main` no está permitido. Si ya existen cambios locales en `main`, revisar `git status` y solicitar ayuda antes de intentar moverlos o cambiar de rama.

### Usar `git add .` sin revisar

Puede preparar archivos no relacionados. Revisar `git status`, agregar rutas concretas y comprobar `git diff --staged`.

### Ejecutar pull sin saber qué rama está activa

`git pull` actúa sobre la rama activa y su upstream. Comprobar primero `git branch --show-current`.

### Cambiar de rama con cambios locales incompatibles

Git puede impedir el cambio para proteger archivos. No descartar trabajo a ciegas; revisar el estado y decidir si los cambios deben terminarse, registrarse o gestionarse con apoyo de otro integrante.

### Subir secretos

`.gitignore` no protege contra todos los errores. Revisar staging y commits antes del push.

### Confundir commit con push

El commit registra localmente. El push comparte commits con el remoto.

### Pensar que revisar una rama hace merge

Consultar el historial y el diff de una referencia remota guardada localmente permite revisar su contenido sin cambiar de checkout ni integrar cambios en `main`.

### Borrar una rama demasiado pronto

Confirmar primero que el Pull Request fue integrado, que `main` contiene el cambio y que no queda trabajo pendiente.

## Referencia rápida

| Comando | Propósito |
| --- | --- |
| `git status` | Mostrar rama y estado del working tree y staging. |
| `git worktree list` | Identificar las carpetas y ramas de los worktrees registrados. |
| `git branch -vv` | Consultar ramas locales y upstream configurado. |
| `git branch` | Mostrar ramas locales. |
| `git switch` | Cambiar de rama o crear una nueva con `-c`. |
| `git diff` | Revisar cambios no preparados. |
| `git diff --staged` | Revisar cambios preparados. |
| `git fetch` | Actualizar referencias remotas sin integrar. |
| `git pull` | Obtener e integrar en la rama activa desde su upstream. |
| `git add` | Preparar cambios para el próximo commit. |
| `git commit` | Registrar un punto de historia local. |
| `git push` | Enviar commits a un remoto. |

## Alcance del documento

Esta guía no define ni enseña:

- GitHub Actions o CI/CD.
- Tags o releases.
- Cherry-pick.
- Reflog.
- Submodules.
- Git LFS.
- Rebase interactivo.
- Force push.
- Git Flow.

Estas materias no son necesarias para el flujo básico actual. La política de ramas está confirmada. La convención de mensajes de commit continúa como propuesta y deberá aprobarse mediante una decisión independiente si el equipo desea hacerla obligatoria.
