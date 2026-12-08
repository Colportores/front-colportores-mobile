# iOS: compilar, firmar y publicar

Cómo queda la app de iOS lista para TestFlight y App Store (#780), qué verifica CI, qué falta cargar y
qué hay que probar a mano en un iPhone. Para Android ver [`ci-variables.md`](ci-variables.md).

El equipo desarrolla en Linux, sin Xcode. **Todo lo de iOS se verifica en GitHub Actions**, en un
runner macOS (`.github/workflows/ios-build.yml`); en Docker solo corre lo de Dart.

- Mínimo: **iOS 15**, solo iPhone, solo vertical (decisiones del 11/11, #614; 21/10, #385; 07/10, #301).
- Bundle id: `com.colportores.mobile` (producción) y `com.colportores.mobile.staging` (decisión de
  Cristian del 01/12, #799; antes `com.colportores.colportoresMobile`).
- Firebase: dos configuraciones (producción y staging), cada una con su app de iOS y su app Android
  ([`firebase.md`](firebase.md)). En iOS la configuración sale del secreto del environment.
- Distribución decidida (30/11, #781): TestFlight → App Store «Unlisted», en **Uruguay y Argentina**.
- Nombre visible: «Colportores» (decisión del 30/11), el mismo que en Android.

## 1. Qué verifica CI en cada PR (`ios-build.yml`)

Corre cuando un PR toca `ios/`, `lib/`, `pubspec.*`, `scripts/ios/` o los workflows de iOS.

| Paso | Qué prueba | Con qué |
|---|---|---|
| Declaraciones (Linux) | `Info.plist`, entitlements, manifiesto de privacidad, proyecto, Swift Package Manager (sin CocoaPods) e íconos coinciden con lo que el código usa | `scripts/ios/verificar_declaraciones.py` |
| Validación de release (Linux) | `ios-release.yml` rechaza un environment incompleto, lista todo lo que falta y no imprime valores | `scripts/ios/probar_validar_release.sh` |
| Fase por entorno (macOS) | un Firebase o un cliente de Google mal armados cortan el build con el motivo | `scripts/ios/probar_configurar_entorno.sh` |
| Análisis y tests | `dart analyze --fatal-infos` y los tests del arranque y de los canales nativos (la suite completa corre en `ci.yml`) | |
| Build de release | `flutter build ios --release --no-codesign`: lo que va a App Store, sin firmar | |
| Inspección del `.app` | identidad, versión, `UIDeviceFamily`, iOS mínimo, arquitecturas (solo arm64), esquemas, privacidad, `geolocator` sin el código de «siempre» | `scripts/ios/verificar_build.py` |
| Build limpio | el build no cambia nada versionado de `ios/` (proyecto y `Package.resolved`) ni genera un `Podfile` (vuelta a CocoaPods) | `git diff --exit-code -- ios` |
| Build de simulador | con la identidad de staging, un Firebase de valores falsos y un cliente de Google de mentira | |
| Prueba de humo | el `.app` se abre en un iPhone simulado y la captura tiene que mostrar el inicio de sesión | `scripts/ios/humo.sh` |
| Recorrido (job aparte) | la app real, con la cuenta de demostración, de punta a punta con una captura por paso, en cuatro configuraciones (la segunda tanda de pantallas, solo en dos) | `scripts/ios/recorrido_todo.sh` |

La prueba de humo saca una captura y la analiza (`scripts/ios/analizar_captura.swift`): la pantalla no
puede ser un color liso (se descuentan la barra de estado y el indicador de inicio, que iOS dibuja
aunque la app esté en blanco) y el texto que se lee en ella (OCR) tiene que ser el del inicio de sesión.
Variantes: sin Firebase, con un Firebase de valores falsos y con el servidor inalcanzable. Al final se le
pide al sistema que abra el deep link: iOS pregunta «Open in "<app>"?», lo que prueba que el esquema
quedó registrado a nombre de la app; **no** prueba que la app procese el enlace (el simulador no deja
contestar ese diálogo desde un script), eso va en la prueba en dispositivo. Las capturas quedan en el
artefacto `capturas-humo` de cada corrida.

## 2. Lo que le toca a Cristian

Nada de esto se puede hacer ni decidir desde el repo. Con todo cargado, `ios-release.yml` firma y sube.

1. **Cuenta de Apple Developer** de la organización (USD 99 al año) y aceptar los acuerdos en App
   Store Connect. De ahí sale el **Team ID** (developer.apple.com → Membership).
2. **Registrar la app** en App Store Connect (Apps → +) con el bundle id
   `com.colportores.mobile`. Para probar staging en TestFlight, otra app con
   `com.colportores.mobile.staging` (opcional; hace falta para subir una versión de prueba a TestFlight). La firma automática crea el App ID y activa
   las capacidades (Push Notifications y Background Modes → remote-notification) sola la primera vez.
3. **API key de App Store Connect** (Usuarios y acceso → Integraciones → App Store Connect API → +),
   con rol **Admin** o **App Manager**. Se baja una sola vez el archivo `AuthKey_<KEY_ID>.p8`; anotar
   el **Key ID** y el **Issuer ID**. Esa key vale para **todas las apps del equipo**, así que va solo
   en el environment `production`.

   **Staging tiene su propia key** (decisión de Cristian del 03/12, «Firma stag.»: environment cerrado y
   con su propia clave, #827). Nombre sugerido en App Store Connect: `Colportores staging (CI)`. Rol:
   **Developer**, el más bajo con el que se pueden subir builds y con el que la firma automática
   (`-allowProvisioningUpdates`) alcanza a crear el perfil de la app `.staging`; si la primera corrida de
   «iOS release» en staging falla al firmar por permisos, se sube a **App Manager**, nunca a Admin. Esa
   key tampoco se limita a una app (Apple no lo permite), así que lo que la acota es el rol y el
   environment: **se carga solo en `staging`** y nunca en `production` ni en el repo, y el environment
   `staging` tiene que estar cerrado a las ramas `staging` y `develop` antes de cargarla (sección 10).
   Quien compila staging en una máquina de CI no tiene en ella una credencial que sirva para
   producción ni para las demás apps de la cuenta. Los nombres de variable y secreto son los de la tabla
   de la sección 3, con otros valores. La key la crea y la carga Cristian.
4. **Firebase** (proyecto `colportores-66b3b`): las apps de iOS de producción y staging ya están
   registradas (01/12, #799). El `GoogleService-Info.plist` de cada una se baja con
   `firebase apps:sdkconfig IOS …` ([`firebase.md`](firebase.md)) y se carga como secreto
   `IOS_GOOGLE_SERVICE_INFO_PLIST_BASE64` en su environment.
5. **Clave de APNs para FCM**: developer.apple.com → Keys → + → «Apple Push Notifications service
   (APNs)»; subir el `.p8` en Firebase → Configuración del proyecto → Cloud Messaging → app de iOS
   (con su Key ID y el Team ID). Esta clave no va en GitHub: solo en Firebase.
6. **Cliente OAuth de iOS** para el respaldo en Drive (Google Cloud → `colportores-66b3b` →
   Credenciales → Crear → ID de cliente de OAuth → iOS), uno por bundle id. Ver
   [`google-drive-oauth.md`](google-drive-oauth.md), paso 5.
7. **Cargar variables y secretos** (tabla de abajo) en el environment `production` y, con **otros
   valores**, en `staging` (su key propia, punto 3). Nada de lo de producción se copia a `staging`.
8. **Ficha de App Store**: política de privacidad con URL pública, «Privacidad de la app» (sección 7),
   cumplimiento de exportación (sección 8), capturas, y las notas para el revisor (sección 11).

## 3. Variables y secretos

Se cargan en Settings → Environments → `<entorno>`, o con `gh variable set NOMBRE --env <entorno>
--body <valor>` y `gh secret set NOMBRE --env <entorno> < archivo`. Si falta algo, `ios-release.yml`
corta en el primer paso con la lista completa y **no compila ni firma nada**.

| Nombre | Tipo | Para qué | Obligatoria | Ejemplo (inventado) |
|---|---|---|---|---|
| `APPLE_TEAM_ID` | variable | Team ID de la cuenta de Apple Developer | sí | `ABCDE12345` |
| `APP_STORE_CONNECT_KEY_ID` | variable | Key ID de la API key **de ese entorno** (la de `staging` es otra: rol Developer, § 2) | sí | `ABC123DEFG` |
| `APP_STORE_CONNECT_ISSUER_ID` | variable | Issuer ID de la API key (UUID; el mismo equipo, el mismo en los dos entornos) | sí | `12345678-1234-1234-1234-123456789abc` |
| `APP_STORE_CONNECT_API_KEY_P8_BASE64` | secreto | el `AuthKey_<KEY_ID>.p8` **del entorno**, en base64 (`base64 -i AuthKey_XXXX.p8 \| tr -d '\n'`). Solo en el environment que la usa | sí | (secreto) |
| `IOS_GOOGLE_SERVICE_INFO_PLIST_BASE64` | secreto | el `GoogleService-Info.plist` de la app de iOS de ese entorno, en base64 | producción: sí. staging: no (sale sin push y avisa) | (secreto) |
| `GOOGLE_IOS_CLIENT_ID` | variable | cliente OAuth de iOS (respaldo en Drive) | producción: sí. staging: no (sale sin Drive y avisa) | `1234567890-abcdefghij.apps.googleusercontent.com` |
| `GOOGLE_SERVER_CLIENT_ID` | variable | cliente OAuth web (el mismo de Android) | con el de iOS | `1234567890-web.apps.googleusercontent.com` |
| `APP_ENV`, `PRODUCTION_SUPABASE_URL`, `PRODUCTION_SUPABASE_ANON_KEY` | variable | las mismas de Android (`ci-variables.md`); producción nunca lee las `SUPABASE_*` del repo | producción: sí (ya cargadas) | |
| `COLPORTORES_APP_ID_SUFFIX`, `COLPORTORES_APP_NAME` | variable | identidad de staging, como en Android | no (`.staging`, «Colportores (staging)») | |
| `SOPORTE_WHATSAPP`, `SOPORTE_WHATSAPP_VISIBLE`, `LOG_LEVEL` | variable | las mismas de Android | no | |

El `GoogleService-Info.plist` trae una API key de Firebase, que identifica el proyecto y no es un
secreto en sentido estricto; igual va como secreto para no versionar un archivo por entorno y para que
nadie compile producción con el de staging. El archivo está en `.gitignore`, junto con `*.p8`, `*.p12`,
`*.mobileprovision` y `*.cer`.

## 4. Identidad por entorno

Igual que en Android («Identidad de la app»). Los valores sin entorno están en
`ios/Flutter/Identidad.xcconfig`; los workflows los pisan con variables de entorno
`FLUTTER_XCODE_<NOMBRE>`, que Flutter le pasa a `xcodebuild` como build settings.

| Build setting | Efecto | Sin entorno | Staging | Producción |
|---|---|---|---|---|
| `COLPORTORES_APP_ID_SUFFIX` | sufijo de `PRODUCT_BUNDLE_IDENTIFIER` | (vacío) | `.staging` | (vacío) |
| `COLPORTORES_APP_NAME` | `CFBundleDisplayName` | «Colportores» | «Colportores (staging)» | «Colportores» |
| `COLPORTORES_APP_ICON_NAME` | catálogo del ícono (`ASSETCATALOG_COMPILER_APPICON_NAME`) | `AppIcon` | `AppIcon-staging` | `AppIcon` |
| `COLPORTORES_GOOGLE_IOS_CLIENT_ID` | `GIDClientID` + esquema URL invertido | (vacío: sin Drive) | la variable | la variable |
| `COLPORTORES_EXIGIR_FIREBASE` | falla si no hay `GoogleService-Info.plist` | `0` | `0` | `1` |

**Ícono de staging** (decisión de Cristian del 03/12, «Ícono stag.», #827): el mismo ícono con un
engranaje en el cuadrante inferior izquierdo, para distinguir de un vistazo staging de producción cuando
las dos están instaladas. Es una excepción del manual de marca § 9 solo para staging. Sale de
`tool/marca/` con la misma librería que el de producción (`flutter_launcher_icons`, ver `tool/marca/LEEME.md`)
y vive en el catálogo `AppIcon-staging.appiconset`; el workflow lo elige junto con el sufijo (con sufijo,
`AppIcon-staging`) y `scripts/ios/verificar_build.py --icono` comprueba qué catálogo llegó al `.app`.
En Android es el mismo criterio: con `COLPORTORES_APP_ID_SUFFIX` el build suma `android/app/src/staging/res`.

La versión sale de `pubspec.yaml` y el número de build, del número de corrida del workflow
(`--build-number`), como en Android.

La fase de build **«Colportores: configuracion por entorno»** (`ios/scripts/configurar_entorno.sh`) corre
en cada build: copia el `GoogleService-Info.plist` al bundle si está en `ios/Runner/` y agrega el cliente
de Google al `Info.plist` compilado. Valida antes de copiar: un plist que no es de esa app, incompleto o
editado a mano **corta el build**. Es una precaución, y conviene saber qué está probado y qué no:

- Firebase se configura al registrar los plugins, antes del primer cuadro y fuera del `try` de Dart.
- **Probado en el simulador** (`ios-build.yml`): sin archivo, con uno de valores falsos bien formados y
  con uno ilegible, la app abre igual y queda sin push.
- **No probado:** un archivo legible con valores mal formados (otro `GOOGLE_APP_ID`, una `API_KEY`
  cortada). Es el caso en que el SDK de Firebase puede lanzar una excepción nativa; por eso no se lo
  deja llegar al bundle.
- El SDK de Google puede cerrar la app al conectar Drive si falta el cliente o su esquema URL (no se
  reprodujo en CI: no hay cuenta con la que conectar). Del lado de Dart, `GoogleEnEstaPlataforma` le
  pregunta al build si trae las dos cosas antes de ofrecer «Conectar con Google».

## 5. Dependencias nativas: Swift Package Manager

Desde #792 las dependencias nativas de iOS van por **Swift Package Manager** (SwiftPM), el default de
Flutter: cada plugin trae su `Package.swift` y Flutter arma `FlutterGeneratedPluginSwiftPackage` en
`ios/Flutter/ephemeral/` (no versionado), que el proyecto de Xcode ya referencia. No hay `Podfile`,
`Podfile.lock`, `ios/Pods` ni `#include` de Pods en `ios/Flutter/*.xcconfig`.

Historia: entre #780 y #792 iOS compiló con CocoaPods, porque con Flutter 3.44 SwiftPM no resolvía
(`google_sign_in_ios` 6.3.8 pedía GoogleSignIn-iOS 9.x, con `gtm-session-fetcher` 3.x, y `firebase_core`
5.1.0 pide `firebase-ios-sdk` 13.1.1, con `gtm-session-fetcher` 4 o 5). Decisión de Cristian (30/11,
«iOS Pods»): CocoaPods ahora y volver a SwiftPM al subir Flutter. Con Flutter 3.47.9, `google_sign_in_ios`
6.4.0 admite GoogleSignIn 10 y el conflicto desaparece. CocoaPods, además, dejó de recibir versiones
nuevas (su repositorio central pasa a solo lectura en diciembre de 2026).

- **No apagar SwiftPM** (`flutter.config.enable-swift-package-manager: false` en el `pubspec.yaml`):
  `scripts/ios/verificar_declaraciones.py` falla si vuelve, o si reaparecen el `Podfile` o la
  integración de CocoaPods en el proyecto.
- **Si un plugin nuevo no trae `Package.swift`**, Flutter genera un `Podfile` solo y vuelve a CocoaPods
  para ese plugin. CI lo frena en «Build limpio (nada versionado cambió, sin CocoaPods)» de
  `ios-build.yml`: hay que elegir otro plugin o decidirlo en el issue.
- **iOS 15 como mínimo**: lo fija `IPHONEOS_DEPLOYMENT_TARGET` del proyecto. Los paquetes declaran el
  suyo (11, 13…), siempre menor o igual; `verificar_build.py` falla si un framework pide más que 15.0.
- **`geolocator` sin el código del permiso «siempre»** (`BYPASS_PERMISSION_LOCATION_ALWAYS=1`, README del
  plugin): con CocoaPods lo ponía el `post_install` del Podfile. Un paquete de SwiftPM no hereda los
  ajustes del proyecto, así que la definición entra por la línea de comandos de `xcodebuild`, que vale
  para todos los targets: `FLUTTER_XCODE_GCC_PREPROCESSOR_DEFINITIONS: "$(inherited)
  BYPASS_PERMISSION_LOCATION_ALWAYS=1"` en el `env` de `ios-build.yml` y de `ios-release.yml` (Flutter la
  pasa como build setting), y el mismo valor en el `xcodebuild archive` de «Archivar y firmar».
  `verificar_build.py` comprueba en cada `.app` que el binario no trae `containsLocationAlwaysDescription`
  (el método que solo existe sin la definición). Un build hecho a mano en Xcode no la lleva: lo que va
  a App Store sale siempre de `ios-release.yml`.
- **Xcode fijado** (`scripts/ios/fijar_herramientas.sh`, en los dos workflows): el de `XCODE_VERSION`
  (hoy 26.6). SwiftPM viene con Xcode. Si GitHub actualiza la imagen del runner, el SDK del binario no
  cambia solo: el paso falla diciendo qué versiones hay. Se sube a propósito, en un PR.
- **Versiones nativas fijadas en los `Package.resolved` versionados** (lo que era el `Podfile.lock`;
  decisión sobre #798): `ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved` y su copia en
  `ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/`. Cada plugin pide un rango en su
  `Package.swift` (FlutterFire, la versión exacta de `firebase-ios-sdk`, hoy 13.1.1) y el lock elige la
  versión. CI falla en «Build limpio» si el build los cambia o si no están versionados: si se sube una
  dependencia con parte nativa, bajar el artefacto `ios-generado` de la corrida de `ios-build.yml` y
  commitearlos.

## 6. Qué declara cada dependencia

Auditado contra el código de `lib/` y el fuente de cada plugin en las versiones de `pubspec.lock`.
`scripts/ios/verificar_declaraciones.py` falla en CI si el código y las declaraciones se separan.

| Dependencia | Qué usa la app | Qué declara | Dónde |
|---|---|---|---|
| `geolocator` | permiso «mientras se usa», posición y stream en primer plano | `NSLocationWhenInUseUsageDescription`. Sin «siempre», sin ubicación temporal, sin modo `location` | `Info.plist`; `BYPASS_PERMISSION_LOCATION_ALWAYS` de los workflows de iOS (sección 5) |
| `image_picker` | `pickImage` de cámara y galería, `requestFullMetadata: false` | `NSCameraUsageDescription`; `NSPhotoLibraryUsageDescription` (iOS no llega a pedirlo con el selector del sistema, pero el plugin enlaza la API y App Store lo exige). Sin micrófono | `Info.plist` |
| `flutter_image_compress` | comprime en memoria | nada (no guarda en la galería) | |
| `url_launcher` | abre los términos (https) en el navegador; no llama `canLaunchUrl` | nada (sin `LSApplicationQueriesSchemes`) | |
| `app_links` + `supabase_flutter` | deep link `io.supabase.colportores://login-callback/` | `CFBundleURLTypes`; `FlutterDeepLinkingEnabled` en `false` | `Info.plist` |
| `google_sign_in` | autoriza el respaldo en Drive | `GIDClientID` y el esquema URL invertido, solo si el entorno trae el cliente | los suma `configurar_entorno.sh` al compilar |
| `firebase_core` + `firebase_messaging` | push con el título fijo del servidor; sin handler de fondo | `GoogleService-Info.plist` por entorno; entitlement `aps-environment`; `UIBackgroundModes` = `remote-notification` (decisión del 01/12, #799) | secreto del environment; `Runner.entitlements`; `Info.plist` |
| `flutter_local_notifications` | recordatorios programados | el delegado del centro de notificaciones | `AppDelegate.swift` |
| `workmanager` | una `BGProcessingTask` (respaldo de la noche) | `BGTaskSchedulerPermittedIdentifiers` = `com.colportores.respaldo_nocturno`; `UIBackgroundModes` = `processing` (más el `remote-notification` de las push). Sin `fetch` | `Info.plist`; `AppDelegate.swift` |
| `flutter_secure_storage` | Keychain, `first_unlock_this_device`, sin grupo | nada (sin `keychain-access-groups`) | |
| `maplibre_gl` | mapa con el estilo en JSON; PMTiles por `file://` o `https://`; sin «mi ubicación» nativa | nada en `Info.plist`; UserDefaults en el manifiesto de privacidad | `PrivacyInfo.xcprivacy` |
| `sqlite3` (SQLCipher) y `sodium` | base cifrada y llave envuelta | `ITSAppUsesNonExemptEncryption` | `Info.plist` |
| `connectivity_plus`, `path_provider`, `shared_preferences`, `package_info_plus` | sin requisitos | nada | |
| Código propio (`AppDelegate.swift`) | espacio libre en disco; si hay bloqueo de pantalla (`canEvaluatePolicy`, sin autenticar) | DiskSpace en el manifiesto de privacidad. Sin `NSFaceIDUsageDescription` | `PrivacyInfo.xcprivacy` |

Además: `CFBundleDevelopmentRegion` y `CFBundleLocalizations` en `es` (si no, iOS muestra en inglés lo
que dibuja él dentro de la app), `UISupportedInterfaceOrientations` solo vertical,
`TARGETED_DEVICE_FAMILY = 1`, y sin excepciones de ATS (no hay ninguna URL `http://`).

Canales nativos propios (`colportores/…`, en `AppDelegate.swift`): con #780 iOS implementa también
`abrirAjustesApp`, `abrirEnlace` (solo `https://wa.me`), `marcarTelefono` y `googleConfigurado`.
`abrirAjustesSeguridad`, `abrirAjustesAlmacenamiento` y `abrirAjustesRed` responden `false`: iOS no deja
que una app abra esas pantallas de Ajustes.

## 7. Privacidad

`ios/Runner/PrivacyInfo.xcprivacy` declara lo del código propio y lo de los plugins que no traen
manifiesto. Lo que se contesta en App Store Connect → «Privacidad de la app» tiene que decir lo mismo.

- **Seguimiento:** no. No hay publicidad, analítica ni reporte de fallos de terceros; de Firebase solo
  se usa Cloud Messaging.
- **Manifiestos de terceros** (inspección del `.app` de release en CI): 26 frameworks traen el suyo
  (Firebase, GoogleSignIn, MapLibre, Flutter y los plugins). No lo traen `AppCheckCore`,
  `RecaptchaInterop`, `SDWebImageWebPCoder`, `libwebp`, `flutter_image_compress_common`, `maplibre_gl`
  (el plugin; `MapLibre` sí), `objective_c`, `sodium`, `sqlcipher` y `App` (el código Dart). Si Apple
  exige alguno, lo dice al subir el build.
- **APIs de «razón requerida»:** espacio en disco (`E174.1`: comprobar que entra un mapa antes de
  bajarlo), fecha y tamaño de archivos propios (`C617.1`: los paquetes de mapas) y UserDefaults
  (`CA92.1`: `maplibre_gl`, que no trae manifiesto). Los demás plugins que usan UserDefaults declaran
  el suyo.
- **Datos que salen del teléfono** hacia el servidor de la organización, ligados a la cuenta y solo
  para que la app funcione: nombre, correo, cédula, id de cuenta, id de instalación y token de push,
  las coordenadas de los lugares registrados (también van a Nominatim/OpenStreetMap para sugerir la
  dirección), la foto del ticket, y el trabajo cargado (ventas, entregas, visitas, agenda, jornadas,
  depósitos, cobranzas, motivos escritos).
- **Lo que no sale:** los datos de las personas visitadas y sus notas (quedan en el teléfono), y la
  posición del colportor como recorrido. El respaldo cifrado va al Drive de la propia persona.

Decisión de Cristian (30/11, «Privac. iOS»): el manifiesto queda como está. La declaración en App
Store Connect la carga él, con esta misma lista.

**Política de privacidad:** la página que la app abre desde el registro («términos de uso») trae los
Términos y la Política de Privacidad, por versión: https://colportores.github.io/terminos/v1/
(`lib/features/auth/domain/entities/terminos_de_uso.dart`). Es la URL que va en la ficha de App Store
mientras no se mude; #781 propone servirla en `colportores.app`, y ahí se cambia en los dos lugares.

## 8. Cumplimiento de exportación

`ITSAppUsesNonExemptEncryption` está en `true`: la app trae cifrado propio además del de iOS (SQLCipher
con AES-256 para la base, libsodium con Argon2id y XChaCha20-Poly1305 para la llave, AES-256-GCM para el
respaldo). Son algoritmos estándar, pero no son «solo el cifrado del sistema operativo». En App Store
Connect, al subir el primer build: «algoritmos de cifrado estándar, en lugar de o además de los del
sistema operativo de Apple». Con esa respuesta Apple no pide documentación salvo para distribuir en
Francia. Decisión de Cristian (30/11): queda en `true` y la app se distribuye en **Uruguay y Argentina**,
así que no hace falta presentar nada más. Si algún día se suma Francia, hay que tramitar su declaración
antes de habilitar ese país.

## 9. Ninguna pantalla en negro

- **`main()` no espera nada antes del primer cuadro.** Monta `ArranqueDeLaApp`
  (`lib/core/arranque/`), que dibuja la marca y «Preparando la app…» mientras la preparación corre
  detrás. Si un paso indispensable falla (las carpetas de la app, el cliente de Supabase) muestra «No
  pudimos abrir la app», el motivo y «Reintentar»; si tarda más de 10 s, lo dice y dice qué hacer.
- **Lo opcional falla sin tumbar la app:** orientación, mapas offline, recordatorios, push (Firebase),
  respaldo de la noche (workmanager) y Drive.
- **Errores sin atrapar:** `runZonedGuarded`, `FlutterError.onError` y `PlatformDispatcher.onError`
  (`GuardiaDeErrores`) los registran sin datos de nadie y la app sigue. Fuera de debug, un widget cuyo
  `build` lanza muestra un aviso que guía en vez del recuadro gris de Flutter.
- **Pantalla de lanzamiento** con el fondo y la marca de la app: no hay salto de color hasta el primer
  cuadro.
- **Configuración rota:** no llega al bundle (sección 4).

## 10. Publicar

El release de iOS va **encadenado al de Android** (decisión de Cristian del 30/11, «Release PR»): al
publicarse un release `vX.Y.Z`, `production.yml` lanza `ios-release.yml` sobre la rama `production` con
el tag, el mismo número de build que Android y `dry_run=false` (`docs/releases.md` § «Contrato con iOS»).
No hay `on: release`: un Release creado con el `GITHUB_TOKEN` no dispara otros workflows.

| Entrada de `ios-release.yml` | Qué es | A mano, por defecto |
|---|---|---|
| `tag` | el release a compilar (`vX.Y.Z`). Se compila el tag, no la rama. Obligatorio en producción | vacío (solo sirve en staging) |
| `numero-build` | `CFBundleVersion`: el mismo número que el `versionCode` de Android | el número de la corrida |
| `dry_run` | ensayo: firma y deja el `.ipa` como artefacto, **sin subir** a TestFlight | `true` |
| `entorno` | `production` o `staging` (`production.yml` no lo pasa) | `production` |

Mientras el environment `production` no tenga las credenciales (secciones 2 y 3), la corrida que lanza
cada release **corta en «Validar…» con la lista de lo que falta** y no firma nada: se ve en rojo en
Actions → iOS release, y no afecta al release de Android. Para un release sin iOS, `production.yml`
tiene la entrada `ios` (a mano) y se saltea solo si el tag no trae este workflow.

Primera vez, a mano:

1. Cargar el environment (secciones 2 y 3).
2. Actions → **iOS release (TestFlight)** → Run workflow → rama `production`, `tag` = el último release,
   `dry_run` tildado: firma y deja el `.ipa` como artefacto. Sirve para ver que la firma anda.
3. Lo mismo con `dry_run` sin tildar: el build aparece en App Store Connect → TestFlight a los minutos.
   Desde ahí, cada release lo sube solo.
4. En TestFlight: contestar el cumplimiento de exportación (sección 8), agregar probadores internos e
   instalar en un iPhone. Hacer la **prueba en dispositivo** (sección 12).
5. Para App Store «Unlisted»: enviar a revisión como una app pública y pedir la distribución no listada
   en https://developer.apple.com/contact/request/unlisted-app/ (Apple la aprueba aparte).

Staging: `entorno` = `staging`, desde `staging` o `develop`, sin `tag`; queda con el bundle id `.staging`.

**Qué deja compilar cada entorno** (lo comprueba `scripts/ios/validar_release.sh` antes de compilar):

- **Producción:** solo un tag `vX.Y.Z` cuyo commit **está en la rama `production`** y cuyo pubspec dice
  esa versión; para subir (sin ensayo), además tiene que existir su GitHub Release. Es lo mismo que
  exige `production.yml`. Un tag bien formado empujado sobre otra rama no pasa, tampoco como ensayo.
- **Staging:** solo las ramas `staging` y `develop`, y sin tag.

El motivo: el build corre código del repo (los paquetes de Swift, los hooks de build, las fases de script de
Xcode) con la credencial de firma en el runner. La API key se escribe recién antes de «Archivar y
firmar», pero el archive vuelve a correr esas fases, así que lo que protege es no compilar una rama
cualquiera.

**Environment `staging` cerrado, con su propia clave** (decisión de Cristian del 03/12, «Firma stag.»,
#827). Dos cosas, las dos antes de cargar la key de staging:

1. **Falta configurar (admin del repo):** el environment `staging` hoy no tiene reglas (ni ramas
   permitidas ni revisores); `production` sí. Settings → Environments → `staging` → Deployment branches
   and tags → *Selected branches and tags* → solo `staging` y `develop`. Por API (con un token con admin
   del repo): `PUT repos/Colportores/front-colportores-mobile/environments/staging` con
   `{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}` y después un
   `POST …/environments/staging/deployment-branch-policies` con `{"name":"staging","type":"branch"}` y otro con
   `{"name":"develop","type":"branch"}`. El script ya lo exige, pero la regla del environment lo hace
   cumplir aunque alguien cambie el workflow en su rama.
2. **La key propia de staging** (sección 2, punto 3: rol Developer, creada y cargada por Cristian) en
   `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` y `APP_STORE_CONNECT_API_KEY_P8_BASE64` **del
   environment `staging`**. La de producción no se copia ahí: así una rama que corra código en el runner de
   staging solo ve una credencial que no sirve para las demás apps de la cuenta.

Dos releases seguidos no se pisan: cada corrida espera en una cola propia de su tag.

Un `workflow_dispatch` solo se puede lanzar cuando el archivo ya está en la rama por defecto del repo
(`production`): hasta que este workflow llegue ahí, no aparece en «Run workflow».

### Rotar credenciales

- **API key de App Store Connect:** revocarla en Usuarios y acceso → Integraciones, crear otra y
  volver a cargar `APP_STORE_CONNECT_KEY_ID` y `APP_STORE_CONNECT_API_KEY_P8_BASE64` (el Issuer ID no
  cambia). Es la única credencial de firma que guarda GitHub.
- **Certificado de distribución y perfiles:** los administra Apple (firma automática en la nube). No
  hay `.p12` que venza en el repo; si se revoca un certificado, la corrida siguiente crea otro.
- **Clave de APNs:** revocarla en developer.apple.com → Keys, crear otra y subirla a Firebase. La app
  no cambia.
- **Firebase y cliente de Google:** bajar el plist nuevo o crear el cliente nuevo y volver a cargar el
  secreto o la variable.

## 11. Revisión de Apple

- [ ] **Política de privacidad** con URL pública en la ficha (hoy los términos están en
  `colportores.github.io/terminos/…`; #781 propone servirlos en `colportores.app`).
- [ ] **Cuenta de prueba para el revisor** (por ejemplo `colportor1.demo`) con campaña y datos, y en
  las notas: que la app es para colportores de la organización, que hace falta que un coordinador
  asigne la cuenta, y cómo llegar a cada función.
- [ ] **Textos de permisos** (ubicación, cámara, fotos): ya dicen para qué; revisar que la ficha
  cuente lo mismo.
- [ ] **«Iniciar sesión con Apple» (regla 4.8): no aplica.** La regla alcanza a las apps que usan un
  servicio de terceros para crear o autenticar la cuenta principal. Acá la cuenta es de correo y
  contraseña propios (Supabase Auth, sin proveedores sociales: lo verifica
  `scripts/check_auth_providers.sh` en CI) y Google se usa **solo** para autorizar el respaldo en el
  Drive de la persona, después de entrar. Conviene decirlo en las notas para el revisor.
- [ ] **Eliminación de cuenta (regla 5.1.1(v)): falta, y frena el envío a revisión.** Apple exige que
  una app que deja crear una cuenta permita iniciar su eliminación desde la app. Hoy existe «Borrar datos
  locales», que no elimina la cuenta. Decisión de Cristian (30/11, «Eliminar cta.»): pedir la baja desde
  la app. Va en tres issues: la HU (docs-organizacion#223), la RPC (backend-supabase#330) y la pantalla
  (#791).
- [ ] **Cifrado:** sección 8. **Privacidad de la app:** sección 7.
- [x] **Ícono y pantalla de lanzamiento:** son los de la marca (logotipo 02g, aprobado el 30/11), generados
  con `flutter_launcher_icons` y `flutter_native_splash` desde `tool/marca/` (#795). El `AppIcon` sale sin
  canal alfa (`remove_alpha_ios`) y `verificar_declaraciones.py` lo comprueba. Para regenerar:
  `scripts/marca/regenerar.sh` (README, «Marca, ícono y pantalla de arranque»). La variante oscura y la
  tintada del `AppIcon` de iOS 18 no están en el paquete de la marca: hoy no hay.

### El recorrido de punta a punta (#789)

El job `recorrido` de `ios-build.yml` compila la app con otro punto de entrada
(`flutter build ios --simulator --debug -t integration_test/recorrido_ios.dart`) y la maneja como un
dedo: arranque → inicio de sesión (cuenta `demo@colportores.app`, sin `SUPABASE_URL`) → preparación de
la base cifrada → Inicio → las seis pestañas (Hoy, Mapa, Lista, Agenda, Ventas, Cuenta) → las pantallas
que se abren desde ellas (#801, «todas las pantallas»). **El punto de
entrada no va en el build de tienda**: este arranca `lib/main.dart`, y el recorrido no usa el paquete
`integration_test` (como plugin de `dev_dependencies` entraría en el binario de App Store). Lo único
distinto del `main()` real es el bloqueo de pantalla, que un simulador no tiene (`prepararLaApp` recibe
el parámetro `seguridadDispositivo`).

Cada captura sigue un acuerdo por archivos: la app deja el paso en `Documents/recorrido/paso` y espera;
`scripts/ios/recorrido.sh` saca la captura con `simctl io screenshot`, la analiza (ninguna puede ser un
color liso, salvo el arranque) y escribe el número en `ack`. Si algo falla, la app deja `fallo` con los
textos que se veían y el script lo muestra. Las cuatro configuraciones (`recorrido_todo.sh`): iPhone 16e
(chico), iPhone 17 Pro Max, texto grande (`accessibility-large`, el más cercano al 200 % de Flutter) y
modo oscuro del sistema. El montaje (`scripts/ios/montaje.swift`) junta todo en una imagen:
artefacto `recorrido-ios` de la corrida, `montaje.png`.

El inventario de pantallas está en `integration_test/recorrido_ios.dart` (`_visitasSinSesion` y
`_visitas`): una **visita** es una pestaña, los toques (por la clave de cada widget), las capturas y el atrás; cada una se hace sola y vuelve a Inicio, así que una que falle
no corta las demás: queda en `Documents/recorrido/omitidas` (visita, paso, error y los textos que se
veían), el script la copia a `omitidas.txt` y la cuenta como falla (`::error`). Sumar una pantalla es
sumar una visita. Cada toque que tiene que abrir una pantalla espera a que se apile (el contador del observador de navegación de la app): un botón apagado no navega y la visita queda en `omitidas`, en vez de sacar la captura de la pantalla de antes. Un test (`test/unit/plataforma/recorrido_ios_claves_test.dart`) comprueba que cada clave que toca
existe en `lib/`.

**Segunda tanda (#815).** Después de esas visitas, el recorrido siembra los datos de la cuenta de demostración
(`integration_test/recorrido/semilla.dart`: casas, personas, ventas, cobros, cuotas, pedidos, tickets, depósitos,
transferencias, jornada) y hace las ~110 visitas de `integration_test/recorrido/visitas_{a,b,c,d}.dart`: flujos de
venta y cobranza (A), ubicaciones, personas y agenda (B), cuenta, pedidos, tickets, depósitos, alquiler y jornada
(C) y los estados de la cuenta (D). Corre **solo en iPhone chico y texto al 200 %** (decisión de Cristian del 03/12, para que el recorrido entre en un
job de macOS, máximo 6 h): `recorrido_todo.sh` las lanza con `SEGUNDA=1`, `recorrido.sh` deja el archivo
`Documents/recorrido_segunda_tanda` y la app lo lee al arrancar (el binario es el mismo). iPhone grande y modo oscuro
hacen la primera tanda. Son ~373 pasos de ~15 s por configuración con la segunda tanda: `TIEMPO` 7200 s (1500 s sin ella) y
`timeout-minutes: 330` en el job (~5 h en total). En Linux, `test/widget/recorrido_visitas_test.dart`
corre cada visita contra la app real con la base en memoria (`flutter test test/widget/recorrido_visitas_test.dart
--plain-name 'grupo B'`); con `--dart-define=RECORRIDO_COBERTURA=true` (archivo entero, sin `--plain-name`; CI reparte los tests entre tandas y ahí no corre) un último test comprueba que cada pantalla del inventario aparece en alguna captura. No
se toca lo que cierra la sesión o borra (ver el cuerpo del PR #817). La cámara y la galería del ticket (#824): el selector del
sistema corre en otro proceso y el robot no lo opera, así que el punto de entrada del recorrido arranca la app con un
`CapturadorDelRecorrido` (`integration_test/recorrido/foto_falsa.dart`, por `prepararLaApp(capturadorDeFoto:)`) que contesta con
el logo de la app; el build de tienda sigue con `image_picker`. Con eso el recorrido fotografía la vista previa, los datos y
«Subiendo» del ticket de tarjeta y el depósito con foto (visitas `ticket-de-tarjeta-con-foto` y `registrar-deposito-con-ticket`,
al final del grupo C porque registran algo).

## 12. Prueba en dispositivo (no se puede hacer en CI)

El simulador no tiene APNs, GPS real, cámara ni Keychain respaldado por hardware, y Flutter no corre en
modo release en el simulador. Con el primer build de TestFlight, en un iPhone real:

- [ ] La app abre y muestra el inicio de sesión (build de **release**), con y sin conexión.
- [ ] Entrar, preparar la base cifrada (Keychain real), cerrar y volver a abrir: sigue la sesión.
- [ ] Reiniciar el teléfono y abrir la app antes y después de desbloquear.
- [ ] Verificar el correo y recuperar la contraseña desde el enlace del mail (deep link).
- [ ] Permiso de ubicación: el diálogo muestra el texto de `Info.plist`; alta de una ubicación con GPS.
- [ ] El mapa dibuja con el paquete descargado sin conexión y con datos sin el paquete.
- [ ] Cámara y galería en la foto del ticket; negar el permiso y «Abrir ajustes».
- [ ] Notificaciones: pedir el permiso (vista 24), un recordatorio local a su hora.
- [ ] **Push** con la app abierta, en segundo plano y cerrada (necesita la clave de APNs en Firebase).
- [ ] Conectar Drive, respaldar y recuperar; el respaldo de la noche (app cerrada, Wi-Fi, cargando).
- [ ] Soporte por WhatsApp y llamar a un teléfono desde la ficha.
- [ ] Texto grande (Ajustes → Accesibilidad) y modo oscuro del sistema: la app sigue en su tema claro.
- [ ] En un iPad: se instala y abre como app de iPhone.

## 13. Lo que no se pudo verificar desde el repo

- **SwiftPM en la firma y la subida (#792):** `ios-build.yml` compila con Swift Package Manager (release
  sin firmar, simulador y humo), pero el `xcodebuild archive` firmado y la subida a TestFlight con
  SwiftPM no corrieron nunca (sin cuenta de Apple, como el resto de `ios-release.yml`). Tampoco se pudo
  hacer el «ensayo en seco» de TestFlight (`dry_run`): firma igual, y sin credenciales corta en
  «Validar…».
- **La firma y la subida** (`ios-release.yml`): nunca corrió con una cuenta de Apple. Lo probado es
  que sin credenciales, sin tag o con un tag mal formado corta con la lista de lo que falta. Tampoco se
  probó el encadenado real desde `production.yml`: las entradas coinciden con su contrato, pero la
  primera corrida va a ser la de un release de verdad.
- **El recorrido** cubre el flujo hasta las seis pestañas de Inicio (sección 1). Las pantallas que se
  abren desde ahí (más de 40 vistas) no tienen captura: hace falta decidir cuáles (ver el archivo de
  pendientes de #789). El build de tienda no se abre en el simulador (decisión del 30/11).
- **El build de release abierto en un equipo:** se compila e inspecciona, no se ejecuta (límite de
  Flutter con el simulador). La prueba de humo corre el build de debug.
- **Las validaciones de App Store Connect** al subir (textos de permisos que exige el análisis del
  binario, manifiestos de privacidad de terceros, ícono): solo se ven con una subida real.
- **Push, GPS, cámara, Keychain, respaldo de la noche y Google reales:** sección 12.

## 14. Archivos

| Archivo | Qué es |
|---|---|
| `ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved` (y su copia en `Runner.xcodeproj`) | versiones nativas fijadas (sección 5) |
| `scripts/ios/fijar_herramientas.sh` | Xcode fijado (sección 5) |
| `ios/Flutter/Identidad.xcconfig` | identidad sin entorno (sección 4) |
| `ios/scripts/configurar_entorno.sh` | fase de build: Firebase y Google por entorno |
| `ios/Runner/Info.plist`, `Runner.entitlements`, `PrivacyInfo.xcprivacy` | declaraciones (secciones 6 a 8) |
| `scripts/ios/verificar_declaraciones.py` | declaraciones contra el código (Linux o macOS) |
| `scripts/ios/verificar_build.py` | inspección de un `.app` compilado (macOS) |
| `scripts/ios/humo.sh`, `analizar_captura.swift` | prueba de humo en el simulador (macOS) |
| `scripts/ios/validar_release.sh` y `probar_*.sh` | validación del environment y sus pruebas |
| `scripts/marca/regenerar.sh` | ícono y pantalla de lanzamiento (Android e iOS) a partir de `tool/marca/` |
| `.github/workflows/ios-build.yml`, `ios-release.yml` | verificación en cada PR; firma y subida a mano |
