# Compilación y distribución

## Requisitos

| | Android | iOS |
|---|---|---|
| Sistema | Windows, macOS o Linux | **macOS** obligatorio |
| Herramientas | Flutter 3.50+, JDK 17, Android SDK 35/36 | Flutter 3.50+, Xcode 16+, cuenta Apple Developer |
| Versión mínima | Android 7.0 (API 24) | iOS 15.0 |

En esta máquina (Windows) quedaron instalados: Flutter en `D:\dev\flutter`, JDK 17 en `D:\dev\jdk17` y
Android SDK en `D:\dev\android-sdk` (con las variables `JAVA_HOME`, `ANDROID_HOME` y `Path` del usuario).

```powershell
flutter pub get
flutter analyze
flutter test
```

### Notas para Windows

* **Rutas largas**: las herramientas nativas de Flutter (compilador de *shaders*, recorte de fuentes) fallan si la
  ruta del proyecto supera ~260 caracteres. Compilar desde una carpeta corta (por ejemplo `D:\dev\sts`, que en esta
  máquina es una unión que apunta al proyecto) o mover el proyecto a una ruta corta.
* `android/gradle.properties` tiene `kotlin.incremental=false`: evita la falla "Could not close incremental caches"
  cuando el proyecto y el caché de pub (`%LOCALAPPDATA%\Pub\Cache`) están en unidades distintas.
* `compileSdk` es 37 (lo exige `permission_handler_android`); `targetSdk` sigue en 36 y `minSdk` en 24.
* El *lint* de release está desactivado porque esta versión del Android Gradle Plugin lo ejecuta con APIs de JDK 21.
  Con JDK 21 (`flutter config --jdk-dir <ruta>`) se puede reactivar quitando el bloque `lint { }` de
  `android/app/build.gradle.kts`.

## Android

### Permisos finales del APK

Sólo `android.permission.CAMERA`. Los permisos que agregan las librerías (Internet, estado de red, micrófono,
almacenamiento) se eliminan en `AndroidManifest.xml` con `tools:node="remove"`: el OCR usa el modelo empaquetado y
la app no puede enviar datos ni telemetría.

### APK de instalación

```powershell
flutter build apk --release
```

Resultado: `build\app\outputs\flutter-apk\app-release.apk`. Se instala copiándolo al teléfono
(habilitando "Instalar apps desconocidas") o con `adb install build\app\outputs\flutter-apk\app-release.apk`.

APKs más chicos por arquitectura:

```powershell
flutter build apk --release --split-per-abi
```

### Android App Bundle (Google Play)

```powershell
flutter build appbundle --release
```

Resultado: `build\app\outputs\bundle\release\app-release.aab`.

### Firma de release

Sin configuración, el release se firma con la clave de depuración (sirve para instalar y probar, **no** para Google Play).
Para publicar:

1. Crear el almacén de claves (una sola vez; guardarlo y su contraseña en un lugar seguro):

   ```powershell
   keytool -genkey -v -keystore D:\claves\smart_ticket.jks -keyalg RSA -keysize 2048 -validity 10000 -alias smartticket
   ```

2. Crear `android/key.properties` (está en `.gitignore`):

   ```properties
   storePassword=<contraseña del almacén>
   keyPassword=<contraseña de la clave>
   keyAlias=smartticket
   storeFile=D:/claves/smart_ticket.jks
   ```

3. Volver a compilar. `android/app/build.gradle.kts` detecta el archivo y usa esa firma.

Identificador de la app: `com.smartticket.smart_ticket_scanner` (cambiarlo en `android/app/build.gradle.kts`
antes de la primera publicación si se desea otro).

## iOS (requiere macOS)

> Desde Windows **no** se puede compilar, firmar ni generar un IPA. El proyecto Xcode (`ios/`) quedó generado
> y configurado, pero no se compiló.

1. Copiar el proyecto a la Mac y ejecutar:

   ```sh
   flutter pub get
   sh ios/download_mlkit_bundles.sh
   open ios/Runner.xcworkspace
   ```

2. **Recursos de ML Kit**: en Xcode, *Runner › Build Phases › Copy Bundle Resources › + › Add Other…* y elegir
   `ios/MLKitResources/LatinOCRResources.bundle`. Sin este paso el OCR no encuentra el modelo en iOS.
3. Los *linker flags* `-ObjC -all_load` que pide ML Kit ya están en `project.pbxproj`.
4. **Firma**: *Runner › Signing & Capabilities* → elegir el *Team*, dejar "Automatically manage signing" y
   cambiar el *Bundle Identifier* (`com.smartticket.smartTicketScanner`) por uno propio.
5. Permisos ya declarados en `ios/Runner/Info.plist`: `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`.
   `permission_handler` (con Swift Package Manager) activa sólo los permisos cuyas claves están en Info.plist.
6. Dispositivo físico: conectar el iPhone, confiar en el certificado de desarrollador y ejecutar
   `flutter run --release`.
7. TestFlight / App Store:

   ```sh
   flutter build ipa --release
   ```

   Subir `build/ios/ipa/*.ipa` con Transporter o desde *Xcode › Organizer › Distribute App*.
   `ITSAppUsesNonExemptEncryption = false` ya está declarado (la app no usa cifrado propio).

## Versión web (iPhone sin Mac)

La misma app (`lib/main.dart`) compila para el navegador. Diferencias por plataforma, resueltas con
importaciones condicionales:

| | Android / iOS | Web |
|---|---|---|
| OCR | Google ML Kit | Tesseract.js 5.1.1 (`web/tesseract/`, modelo `spa`, PSM 6) |
| Base de datos | `sqflite` | SQLite en WebAssembly (`web/sqlite3.wasm`) guardado en IndexedDB |
| Fotos y archivos | Archivos en la carpeta de la app | Tabla `files` en IndexedDB (`lib/services/storage/vfs_web.dart`) |
| Cámara | Pantalla de cámara propia | Cámara del sistema (Safari: "Tomar foto") |
| Escaneo múltiple | Cámara abierta | Fotos sucesivas o varias de la fototeca |
| Guardar archivo | Selector "Guardar como" | Descarga (iPhone: Archivos › Descargas) |

```powershell
flutter build web --release --no-web-resources-cdn
```

* En esta máquina el build web falla desde la ruta larga del proyecto (Flutter resuelve uniones y unidades `subst`
  a la ruta real). Se compila desde una copia en `D:\dev\sts-web` (copiar `lib`, `web`, `assets` y `pubspec.*`).
* `web/sqlite3.wasm` y `web/sqflite_sw.js` se generan con `dart run sqflite_common_ffi_web:setup`.
* Probar en el iPhone en la misma red Wi-Fi: `python -m http.server 8080 --bind 0.0.0.0 --directory build\web`
  y abrir `http://<IP de la PC>:8080` en Safari. Para usarla fuera de casa y "Agregar a pantalla de inicio" como
  app completa hay que publicarla con HTTPS.
* Los datos quedan en el navegador del dispositivo: si se borran los datos de Safari se pierden. Usar
  *Configuración › Crear copia de seguridad* periódicamente.

## Privacidad (para las fichas de las tiendas)

* No hay recolección de datos: el OCR es local (ML Kit en el dispositivo), no se usa Internet.
* Android: `allowBackup="false"` evita que la base y las fotos se suban a la copia en la nube de Google.
  El usuario hace sus copias con *Configuración › Crear copia de seguridad*.

## Publicar la versión web en GitHub Pages

La app está publicada en https://ing-fer-ari.github.io/smart-ticket-scanner/ desde la rama `gh-pages`.
Para actualizarla:

1. Copiar `lib`, `web`, `assets`, `pubspec.yaml`, `pubspec.lock` y `analysis_options.yaml` a la copia de ruta corta (`D:\dev\sts-web`).
2. Compilar con la ruta base del sitio:
   `flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --base-href /smart-ticket-scanner/ -o D:\dev\sts-pages`
3. En `D:\dev\sts-pages` (repositorio de la rama `gh-pages`, con un archivo `.nojekyll`): `git add -A`, `git commit` y `git push origin gh-pages`.

Los datos de cada usuario quedan en su navegador; cambiar la dirección del sitio implica empezar con la app vacía
(se pasa la información con una copia de seguridad).
