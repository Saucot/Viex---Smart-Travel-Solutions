# Preparación del entorno de desarrollo en Windows

## Objetivo de esta guía

Esta guía explica cómo preparar una computadora con Windows 11 para trabajar con el módulo Flutter/Android de VIEX. Está dirigida a integrantes con poca experiencia en Git, Flutter, Android Studio, Android SDK, emuladores o terminales.

El documento cubre la instalación conceptual de las herramientas, las versiones utilizadas durante la preparación inicial del proyecto y las verificaciones necesarias para reconocer un entorno funcional. No cubre el flujo de ramas, commits, push o Pull Requests, ni realiza configuraciones específicas de funcionalidades de VIEX.

La plataforma objetivo actual es Android y el entregable contempla un APK. Flutter Desktop para Windows no forma parte del objetivo vigente.

## Entorno de referencia de VIEX

La siguiente tabla describe el entorno probado. Las versiones indicadas sirven como referencia reproducible del proyecto; no todas constituyen necesariamente el único entorno técnicamente compatible.

| Componente | Versión o uso probado | Criterio para VIEX |
| --- | --- | --- |
| Windows | Windows 11 | Sistema utilizado durante la preparación. |
| Flutter | 3.47.5 stable | Versión de referencia del proyecto. |
| Dart | 3.13.4 | Incluido con Flutter 3.47.5; no se instala por separado. |
| Android SDK | 36 | SDK detectado por Flutter. |
| Android Platform | 36 | Plataforma requerida por la configuración actual. |
| Android Build Tools | 36.0.0 | Versión verificada localmente. |
| Android NDK | 28.2.13676358 | Versión verificada para la compilación actual. |
| Git para Windows | 2.55.0.windows.3 | Versión utilizada durante la preparación inicial; no es una versión mínima rígida. |
| Visual Studio Code | Editor principal | Recomendado para editar el proyecto Flutter. |
| Android Studio | Herramientas Android | Administra el SDK, Build Tools, NDK, emuladores y JDK. |

Visual Studio para desarrollo de aplicaciones Windows Desktop no es un requisito actual. Chrome y Edge pueden aparecer en `flutter devices`, pero no son objetivos del módulo Mobile.

## Orden recomendado de preparación

Para reducir problemas de detección entre herramientas, se recomienda seguir este orden:

1. Instalar Git para Windows.
2. Instalar Visual Studio Code.
3. Descargar y extraer Flutter 3.47.5 stable.
4. Agregar `flutter\bin` al `PATH` del usuario.
5. Instalar Android Studio.
6. Verificar Android SDK 36, Platform 36 y Build Tools 36.0.0.
7. Verificar NDK 28.2.13676358 como instalación side-by-side.
8. Revisar y aceptar las licencias Android requeridas.
9. Crear o preparar un dispositivo Android físico o virtual.
10. Verificar el entorno completo.
11. Obtener VIEX desde el repositorio remoto oficial.

Los pasos describen acciones que debe realizar una persona al preparar su equipo. No deben ejecutarse de forma automática sin revisar primero su impacto y las rutas seleccionadas.

## Git para Windows

Git se utiliza para obtener el repositorio, registrar cambios y colaborar con el equipo. El flujo de colaboración se documenta por separado en la [guía de trabajo con Git y GitHub](git-workflow.md); esta sección solo prepara la herramienta.

La versión comprobada inicialmente fue `2.55.0.windows.3`. Este dato no establece una versión mínima obligatoria ni autoriza una actualización automática. El instalador debe obtenerse desde el sitio oficial de Git.

Después de instalar Git, abrir una nueva terminal PowerShell y ejecutar:

```powershell
git --version
```

La instalación queda detectada cuando el comando muestra una versión de Git sin errores de “comando no reconocido”. En el entorno de referencia aparece:

```text
git version 2.55.0.windows.3
```

Más adelante, cada integrante deberá configurar su propia identidad. No se deben copiar nombres o correos de otra persona:

```powershell
git config --global user.name "<NOMBRE_DEL_INTEGRANTE>"
git config --global user.email "<CORREO_DEL_INTEGRANTE>"
```

Los valores entre ángulos son placeholders y deben sustituirse por datos reales del integrante. El flujo de ramas, commits y Pull Requests se explica por separado en la guía de trabajo con Git y GitHub.

## Visual Studio Code

Visual Studio Code es el editor principal documentado para VIEX. Debe descargarse desde su sitio oficial e instalarse para el usuario o el equipo según las políticas de la computadora.

Para trabajar con Flutter normalmente se necesita soporte para:

- Dart.
- Flutter.

La instalación de extensiones debe realizarla el integrante desde Visual Studio Code. No se consideran obligatorias otras extensiones mientras el equipo no las apruebe.

Android Studio puede abrir el proyecto, pero no es obligatorio utilizarlo como editor de código Flutter.

## Flutter SDK

La referencia del proyecto es Flutter `3.47.5` en el canal `stable`. Se recomienda obtener esa versión desde el archivo oficial de versiones de Flutter, extraerla en una ruta estable y evitar carpetas temporales o que se eliminen con frecuencia.

Flutter puede extraerse en una ruta estable. Un ejemplo genérico es:

```text
C:\src\flutter
```

La ubicación puede ser diferente en cada equipo. Debe elegirse una ruta válida donde el integrante tenga permisos de lectura y escritura y después configurar correctamente el `PATH`.

### Agregar Flutter al PATH

Para poder ejecutar Flutter desde cualquier terminal:

1. Identificar la carpeta donde se extrajo el SDK.
2. Abrir la configuración de variables de entorno de Windows.
3. Editar la variable `Path` del usuario.
4. Agregar `<RUTA_FLUTTER>\bin`, sustituyendo el placeholder por la ubicación elegida para el SDK.
5. Cerrar y abrir una nueva terminal PowerShell para que lea el cambio.

Esta guía describe el procedimiento, pero no modifica el `PATH` automáticamente.

Verificar la instalación con:

```powershell
flutter --version
```

Para el entorno de referencia deben identificarse Flutter `3.47.5`, canal `stable`, y Dart `3.13.4`. No es necesario comparar hashes o fechas de publicación.

Si el comando no se reconoce, consultar la sección de solución de problemas antes de reinstalar o actualizar herramientas.

## Dart

Dart se incluye dentro del SDK de Flutter. Para este proyecto no debe instalarse un SDK de Dart separado.

Verificarlo en una nueva terminal PowerShell:

```powershell
dart --version
```

El entorno de referencia muestra Dart `3.13.4 stable`. Si `flutter --version` funciona pero `dart --version` no, primero debe revisarse el `PATH` de Flutter; no se debe instalar Dart por separado como solución automática.

## Android Studio y herramientas Android

Android Studio se utiliza principalmente para:

- Android SDK y SDK Manager.
- Android Platform y Build Tools.
- Android NDK.
- Device Manager y emuladores.
- JDK y demás herramientas Android requeridas por Flutter.

Debe obtenerse desde el sitio oficial de Android Developers. No es obligatorio utilizar Android Studio como editor principal de Flutter; Visual Studio Code continúa siendo el editor recomendado para el flujo actual.

Después de instalarlo, abrir Android Studio y localizar el SDK Manager. Los nombres o la ubicación exacta de las opciones pueden variar entre versiones de Android Studio, por lo que debe comprobarse el contenido instalado y no depender únicamente de la apariencia de la interfaz.

## Android SDK, Platform y Build Tools

La línea base verificada necesita los siguientes componentes:

- Android SDK 36.
- Android Platform 36.
- Android Build Tools 36.0.0.

Desde el SDK Manager de Android Studio:

1. Revisar la ubicación del Android SDK.
2. Comprobar que la plataforma Android 36 esté instalada.
3. Abrir la sección de herramientas del SDK.
4. Comprobar que Android Build Tools 36.0.0 esté disponible e instalado.
5. Aplicar cambios únicamente si falta un componente requerido y después de revisar la selección.

No debe instalarse una versión diferente solo por ser más nueva. La configuración actual de Mobile obtiene `compileSdk` y `targetSdk` de Flutter 3.47.5, cuyos valores verificados corresponden a Android 36.

La detección general puede comprobarse posteriormente con:

```powershell
flutter doctor -v
```

En la sección de Android deben aparecer el SDK detectado, `Platform android-36` y `build-tools 36.0.0` sin un error bloqueante de toolchain.

## Android NDK

La versión verificada para VIEX es:

```text
28.2.13676358
```

Durante la preparación inicial fue necesario instalar esta versión en paralelo porque el equipo tenía disponible otra versión del NDK. Android admite instalaciones side-by-side: no es necesario ni recomendable desinstalar automáticamente otras versiones.

Para localizar la versión requerida en Android Studio:

1. Abrir el SDK Manager.
2. Entrar en la sección SDK Tools.
3. Localizar `NDK (Side by side)`.
4. Mostrar los detalles de paquetes si la interfaz ofrece esa opción.
5. Comprobar que `28.2.13676358` esté instalada.

No sustituirla por NDK 30 ni actualizarla por iniciativa propia. No hay evidencia en el proyecto que confirme la compatibilidad de otra versión como reemplazo.

## Licencias Android

Flutter puede requerir que las licencias de las herramientas Android estén aceptadas. Para revisarlas y, con intervención de la persona, aceptar las que correspondan, se utiliza:

```powershell
flutter doctor --android-licenses
```

El comando es interactivo y debe leerse antes de responder. Una vez terminado, `flutter doctor -v` debe dejar de señalar licencias Android pendientes. Esta guía no ejecuta ni acepta licencias automáticamente.

## Flutter Doctor

Ejecutar el diagnóstico general con:

```powershell
flutter doctor -v
```

Revisar especialmente:

- Que Flutter y Dart sean detectados.
- Que la cadena de herramientas Android reconozca el SDK 36.
- Que Android Platform 36 y Build Tools 36.0.0 aparezcan correctamente.
- Que el JDK de Android Studio sea detectado.
- Que no existan licencias Android pendientes.

No es necesario que `flutter doctor` quede sin advertencias relacionadas con plataformas fuera del alcance del proyecto. En particular, la ausencia de Visual Studio para desarrollar aplicaciones Windows Desktop no bloquea VIEX mientras Mobile continúe orientado a Android.

Chrome o Edge pueden aparecer como dispositivos web disponibles; su presencia no los convierte en objetivos actuales.

## Emulador o dispositivo Android

Mobile necesita un destino Android para ejecutar la aplicación. Puede utilizarse un dispositivo físico autorizado para depuración o un emulador compatible creado desde Device Manager en Android Studio.

De forma conceptual, para crear un emulador:

1. Abrir Device Manager en Android Studio.
2. Crear un dispositivo virtual.
3. Elegir un perfil de dispositivo compatible.
4. Seleccionar una imagen de sistema Android disponible y compatible con las herramientas instaladas.
5. Finalizar la creación e iniciar el emulador.

Durante el desarrollo puede utilizarse cualquier emulador Android compatible que esté configurado correctamente.

Consultar los emuladores configurados con:

```powershell
flutter emulators
```

`flutter emulators` muestra emuladores configurados, aunque no estén iniciados. Para iniciar uno desde Flutter puede utilizarse su identificador real:

```powershell
flutter emulators --launch "<ID_DEL_EMULADOR>"
```

El placeholder debe sustituirse por un ID mostrado por `flutter emulators`; no debe asumirse un valor fijo.

Consultar los dispositivos disponibles para ejecutar una aplicación con:

```powershell
flutter devices
```

`flutter devices` muestra destinos que Flutter puede usar en ese momento. Un emulador Android debe estar iniciado para aparecer allí. En un dispositivo físico, debe estar habilitada la depuración correspondiente y la computadora debe estar autorizada.

## Verificación del entorno

Abrir una nueva terminal PowerShell y ejecutar, en orden:

```powershell
git --version
flutter --version
dart --version
flutter doctor -v
flutter emulators
flutter devices
```

Comprobar que:

- Git responde con una versión instalada; `2.55.0.windows.3` es la versión de referencia, no una restricción mínima rígida.
- Flutter muestra `3.47.5 stable`.
- Dart muestra `3.13.4` y proviene del SDK de Flutter.
- Flutter Doctor detecta correctamente la cadena de herramientas Android.
- La advertencia de Visual Studio para Windows Desktop, si aparece, se reconoce como no bloqueante para VIEX.
- Se muestra al menos la configuración esperada de emuladores o se dispone de un dispositivo Android físico.
- Antes de ejecutar Mobile, existe un dispositivo o emulador Android disponible en `flutter devices`.

## Obtener el proyecto

El repositorio remoto oficial de VIEX está disponible en GitHub. Para obtenerlo:

```powershell
git clone https://github.com/Saucot/Viex---Smart-Travel-Solutions.git
Set-Location Viex---Smart-Travel-Solutions\Mobile
flutter pub get
```

Si la visibilidad o las reglas de acceso del repositorio requieren autorización, el integrante deberá autenticarse con una cuenta que tenga acceso. Esta guía no afirma si el repositorio es público o privado.

## Verificar Mobile después de obtenerlo

Una vez dentro de la carpeta `Mobile` del repositorio, ejecutar:

```powershell
flutter pub get
flutter analyze
flutter test
flutter devices
```

Estas comprobaciones restauran dependencias, ejecutan el análisis estático, ejecutan las pruebas disponibles y muestran los destinos detectados.

Con un dispositivo o emulador Android disponible:

```powershell
flutter run
```

Como verificación técnica adicional puede generarse un APK de depuración:

```powershell
flutter build apk --debug
```

El APK debug es una compilación de desarrollo. No equivale a un APK release final ni documenta la firma de distribución.

## Solución de problemas básica

### Flutter no se reconoce

Comprobar:

```powershell
flutter --version
where.exe flutter
```

Una causa común es que la carpeta `flutter\bin` no esté en el `PATH` que leyó la terminal. Revisar la ruta configurada, cerrar la terminal y abrir una nueva. No modificar el `PATH` automáticamente ni instalar otra versión antes de verificar la instalación existente.

### Dart no se reconoce

Comprobar:

```powershell
where.exe dart
dart --version
flutter --version
```

Dart viene incluido con Flutter. Revisar el `PATH` del SDK de Flutter y no instalar Dart por separado como solución.

### Android no aparece en Flutter Doctor

Ejecutar:

```powershell
flutter doctor -v
```

Revisar que Android Studio esté instalado, que el Android SDK exista, que Flutter detecte su ubicación y que las licencias necesarias hayan sido aceptadas. No cambiar rutas o instalar versiones adicionales sin identificar primero qué componente falta.

### No aparecen dispositivos Android

Comprobar:

```powershell
flutter emulators
flutter devices
```

Confirmar que el emulador esté iniciado. Para un dispositivo físico, confirmar que la depuración esté habilitada y que la computadora haya sido autorizada. Chrome, Edge o Windows no sustituyen el destino Android requerido para el flujo actual.

### Error relacionado con el NDK

Abrir SDK Manager, revisar SDK Tools y comprobar que `NDK (Side by side)` incluya `28.2.13676358`. No borrar otras versiones ni sustituir automáticamente la versión requerida.

### Dependencias Flutter no restauradas

Desde la carpeta `Mobile`, ejecutar:

```powershell
flutter pub get
```

Si el comando falla, leer el mensaje completo antes de modificar `pubspec.yaml`, borrar archivos o actualizar paquetes.

### Errores de análisis

Desde la carpeta `Mobile`, ejecutar:

```powershell
flutter analyze
```

Corregir el problema específico informado. No ocultar advertencias ni modificar reglas de análisis arbitrariamente para conseguir una salida vacía.

## Seguridad

- No pegar secretos, tokens o credenciales privadas dentro de comandos que terminarán en documentación o historial de terminal.
- No introducir claves API privadas en el código Flutter ni incrustarlas en el APK.
- No compartir claves `service-role` de servicios backend.
- No versionar archivos `.env` reales.
- No guardar contraseñas, archivos de credenciales, claves privadas o keystores privados dentro del repositorio.
- No sustituir los placeholders de esta guía por credenciales reales en una copia versionada.

## Referencias oficiales

- [Instalación manual de Flutter](https://docs.flutter.dev/install/manual)
- [Agregar Flutter al PATH](https://docs.flutter.dev/install/add-to-path)
- [Configuración de Flutter para Android](https://docs.flutter.dev/platform-integration/android/setup)
- [Descarga oficial de Git para Windows](https://git-scm.com/install/windows)
- [Descarga oficial de Visual Studio Code](https://code.visualstudio.com/download)
- [Descarga oficial de Android Studio](https://developer.android.com/studio)
- [Administración de herramientas con SDK Manager](https://developer.android.com/studio/intro/update#sdk-manager)
- [Instalación de versiones específicas del NDK](https://developer.android.com/studio/projects/install-ndk)

Las referencias externas se utilizan para conceptos generales de instalación. Las versiones de VIEX deben mantenerse en los valores verificados localmente hasta que el equipo apruebe un cambio.
