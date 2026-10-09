# Flujo de trabajo con Git y GitHub

## Objetivo

Esta guía explica un flujo inicial y seguro para colaborar en VIEX mediante Git y su repositorio remoto oficial en GitHub. Está dirigida especialmente a integrantes con experiencia limitada en control de versiones.

Los comandos son ejemplos para ejecutar manualmente después de revisar el estado del repositorio. Incluirlos aquí no significa que hayan sido ejecutados ni que el equipo haya aprobado formalmente una estrategia definitiva.

## Estado actual del repositorio

El estado verificado durante la preparación de esta guía es:

- Git está inicializado en la raíz de `Viex/`.
- La rama actual es `main`.
- Existe un primer commit local que establece la línea base inicial.
- El staging está vacío.
- El working tree está limpio.
- No existen ramas adicionales.
- `origin` está configurado con `https://github.com/Saucot/Viex---Smart-Travel-Solutions.git` para fetch y push.
- La referencia `origin/main` existe y la rama local `main` la rastrea.
- Después del primer push, `main` y `origin/main` estaban sincronizadas.

La existencia del remoto no convierte el flujo de ramas propuesto en una política formal. Antes de utilizar `pull`, `push` o ramas remotas debe revisarse el estado del repositorio y respetarse el alcance autorizado del cambio.

## Conceptos básicos

### Git

Git es el sistema de control de versiones que registra la evolución de los archivos. Permite comparar cambios, crear puntos de historia y trabajar en ramas sin depender de una conexión permanente a internet.

### GitHub

GitHub es un servicio que puede alojar un repositorio Git remoto y facilitar revisión, discusión y Pull Requests. Git y GitHub no son lo mismo: Git funciona localmente; GitHub es uno de los servicios que puede hospedar y coordinar un repositorio remoto.

### Repositorio local

Es la copia del proyecto y su historial Git en la computadora de cada integrante. Operaciones como `git status`, `git diff` y `git commit` pueden realizarse localmente.

### Repositorio remoto

Es una copia compartida del repositorio alojada en un servicio como GitHub. Permite intercambiar commits entre integrantes. VIEX utiliza actualmente el remoto oficial `origin`.

### Working tree

El working tree, o árbol de trabajo, es el conjunto de archivos visibles que se están editando. Puede contener archivos sin cambios, modificados, nuevos o eliminados.

### Staging

El staging es el área donde se seleccionan los cambios que formarán parte del próximo commit. `git add` prepara cambios; no crea un commit ni los sube a GitHub.

### Commit

Un commit registra un punto coherente de la historia local con autor, fecha y mensaje. Crear un commit no equivale a subirlo al remoto.

### Branch

Una branch, o rama, es una línea de trabajo. Permite desarrollar una tarea de forma separada hasta que esté lista para revisión e integración.

### main

`main` es la rama inicial del repositorio. En el flujo propuesto representaría la línea integrada del proyecto. No se recomienda desarrollar directamente en ella cuando ya exista un flujo colaborativo acordado.

### origin

`origin` es el nombre convencional que Git suele asignar al remoto principal al clonar un repositorio. No es una palabra especial ni garantiza por sí solo que el remoto exista. En VIEX, `origin` está configurado con la URL oficial del proyecto.

### Fetch

`git fetch` consulta y descarga referencias nuevas del remoto sin integrar automáticamente esos cambios en la rama activa.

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

## Flujo propuesto para el repositorio

La siguiente organización es una propuesta de trabajo para VIEX; todavía no constituye una política formal aprobada por todo el equipo:

```text
main
  ↑
Pull Request
  ↑
feature/*  fix/*  docs/*  test/*  chore/*
```

Prefijos propuestos:

| Prefijo | Uso propuesto |
| --- | --- |
| `feature/` | Nueva funcionalidad. |
| `fix/` | Corrección de errores. |
| `docs/` | Cambios exclusivamente documentales. |
| `test/` | Incorporación o corrección de pruebas. |
| `chore/` | Mantenimiento, configuración o tareas internas. |

Ejemplos de nombres descriptivos:

```text
feature/mobile-mapbox
feature/gemini-itineraries
feature/b2b-dashboard
fix/map-rendering
docs/update-mobile-setup
test/itinerary-parser
chore/configure-repository
```

Son ejemplos de nomenclatura basada en tareas; no confirman que esas tareas estén aprobadas o implementadas.

### Sin ramas personales permanentes

El flujo propuesto no pretende mantener una rama permanente por integrante. Las ramas se asociarían a una tarea o cambio concreto porque esto:

- Reduce la mezcla de trabajos no relacionados.
- Facilita Pull Requests pequeños y enfocados.
- Permite eliminar una rama temporal cuando la tarea termina.
- Mantiene la autoría de cada persona en los commits.

## Antes de comenzar una tarea

Con `origin` configurado, actualizar primero la copia local de `main`:

```powershell
git switch main
git pull origin main
```

- `git switch main` cambia la rama activa a `main`.
- `git pull origin main` obtiene e integra en la `main` local los cambios de la `main` remota.

Después se crearía una rama de tarea desde la `main` actualizada:

```powershell
git switch -c feature/mobile-mapbox
```

`git switch -c` crea la rama y cambia a ella. El nombre es solo un ejemplo; debe corresponder a la tarea real.

Antes de cambiar de rama, revisar `git status` y resolver conscientemente cualquier cambio local pendiente.

## Ver en qué estado estoy

```powershell
git status
git branch
```

- `git status` muestra la rama activa y los archivos modificados, preparados o no rastreados.
- `git branch` muestra las ramas locales y marca la activa.

Conviene ejecutar `git status` con frecuencia, especialmente antes de agregar archivos, cambiar de rama, crear un commit o hacer push.

Para mostrar únicamente el nombre de la rama activa:

```powershell
git branch --show-current
```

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
git add <RUTA_DEL_ARCHIVO>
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
- La tracking branch permite que comandos posteriores conozcan el upstream asociado.

El comando solo debe ejecutarse desde la rama correcta, después de revisar cambios, commits y secretos.

## Pull Requests y revisión

El flujo conceptual propuesto es:

```text
rama de tarea → Pull Request → revisión → decisión de integración → main
```

Un Pull Request debe permitir:

- Revisar diferencias.
- Discutir decisiones.
- Comprobar pruebas relevantes.
- Detectar errores o archivos accidentales.
- Solicitar ajustes.
- Decidir si el cambio está listo para integrarse.

Se propone que los cambios lleguen a `main` mediante Pull Request, que otra persona los revise cuando sea posible y que cada cambio sea pequeño y enfocado. No se establece un aprobador obligatorio ni se asigna esa responsabilidad a una persona específica.

## Revisar la rama de otra persona sin hacer merge

Primero actualizar las referencias remotas:

```powershell
git fetch origin
```

La primera vez que se revisa una rama remota:

```powershell
git switch --track origin/feature/gemini-itineraries
```

Este comando crea o cambia a una rama local que sigue la rama remota indicada.

Esto no integra esa rama en `main`. No ejecuta un merge y no modifica `main` por sí mismo.

Para volver a otra rama local de trabajo:

```powershell
git switch feature/mobile-mapbox
```

Los nombres son ejemplos de tareas, no asignaciones obligatorias.

## Actualizar una rama remota ya existente

Cuando la rama activa ya tiene un upstream configurado:

```powershell
git pull
```

`git pull` actualiza la rama activa desde su upstream. Si la rama activa es `feature/gemini-itineraries`, el comando actualiza esa feature; no actualiza automáticamente `main`.

Antes de ejecutar `git pull`, comprobar siempre la rama actual:

```powershell
git branch --show-current
git status
```

## Actualizar main

Con `origin` configurado:

```powershell
git switch main
git pull origin main
```

Esta secuencia cambia a la rama `main` local y la actualiza desde la `main` remota.

## Actualizar una feature con cambios de main

Primero debe actualizarse `main`:

```powershell
git switch main
git pull origin main
```

Después, volver a la rama de trabajo e incorporar `main` mediante una opción inicial conservadora basada en merge:

```powershell
git switch feature/nombre-de-tarea
git status
git merge main
git status
```

El merge puede producir conflictos. No debe ejecutarse a ciegas ni con cambios locales incompatibles sin revisar. Existen otras estrategias, pero rebase no es un requisito para este flujo básico.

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
   git add <ARCHIVO_RESUELTO>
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

Eliminar la rama local integrada:

```powershell
git branch -d feature/nombre-de-tarea
```

La opción `-d` normalmente evita eliminar una rama que Git no reconoce como integrada.

Cuando corresponda eliminar también la rama remota:

```powershell
git push origin --delete feature/nombre-de-tarea
```

No eliminar ninguna rama antes de verificar su integración y el estado del trabajo.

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

Tanto el harness como estas verificaciones individuales son locales; no constituyen CI.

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

Comprobar la rama antes de editar. Si ya existen cambios locales, revisar `git status` y solicitar ayuda antes de intentar moverlos o cambiar de rama.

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

Cambiar a una rama remota de seguimiento permite inspeccionarla, pero no integra sus cambios en `main`.

### Borrar una rama demasiado pronto

Confirmar primero que el Pull Request fue integrado, que `main` contiene el cambio y que no queda trabajo pendiente.

## Referencia rápida

| Comando | Propósito |
| --- | --- |
| `git status` | Mostrar rama y estado del working tree y staging. |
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

Estas materias no son necesarias para el flujo básico actual. La propuesta de ramas y mensajes deberá revisarse con el equipo antes de convertirse en una política formal.
