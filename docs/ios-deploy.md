# iOS: compilar, firmar y publicar

Cómo queda la app de iOS lista para TestFlight y App Store (#780), qué verifica CI, qué falta cargar y
qué hay que probar a mano en un iPhone. Para Android ver [`ci-variables.md`](ci-variables.md).

El equipo desarrolla en Linux, sin Xcode. **Todo lo de iOS se verifica en GitHub Actions**, en un
runner macOS (`.github/workflows/ios-build.yml`); en Docker solo corre lo de Dart.

- Mínimo: **iOS 15**, solo iPhone, solo vertical (decisiones del 11/11, #614; 21/10, #385; 07/10, #301).
- Bundle id: `com.colportores.colportoresMobile` (producción) y `com.colportores.colportoresMobile.staging`.
- Distribución decidida (30/11, #781): TestFlight → App Store «Unlisted».

## 1. Qué verifica CI en cada PR (`ios-build.yml`)

Corre cuando un PR toca `ios/`, `lib/`, `pubspec.*`, `scripts/ios/` o los workflows de iOS.

| Paso | Qué prueba | Con qué |
|---|---|---|
| Declaraciones (Linux) | `Info.plist`, entitlements, manifiesto de privacidad, proyecto, Podfile e íconos coinciden con lo que el código usa | `scripts/ios/verificar_declaraciones.py` |
| Validación de release (Linux) | `ios-release.yml` rechaza un environment incompleto, lista todo lo que falta y no imprime valores | `scripts/ios/probar_validar_release.sh` |
| Fase por entorno (macOS) | un Firebase o un cliente de Google mal armados cortan el build con el motivo | `scripts/ios/probar_configurar_entorno.sh` |
| Análisis y tests | `dart analyze --fatal-infos` y los tests del arranque y de los canales nativos (la suite completa corre en `ci.yml`) | |
| Build de release | `flutter build ios --release --no-codesign`: lo que va a App Store, sin firmar | |
| Inspección del `.app` | identidad, versión, `UIDeviceFamily`, iOS mínimo, arquitecturas (solo arm64), esquemas, privacidad | `scripts/ios/verificar_build.py` |
| `pod install` limpio | el build no cambia `Podfile.lock` ni el proyecto versionados | `git diff --exit-code -- ios` |
| Build de simulador | con la identidad de staging, un Firebase de valores falsos y un cliente de Google de mentira | |
| Prueba de humo | el `.app` se abre en un iPhone simulado y la captura tiene que mostrar el inicio de sesión | `scripts/ios/humo.sh` |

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
   `com.colportores.colportoresMobile`. Para probar staging en TestFlight, otra app con
   `com.colportores.colportoresMobile.staging` (opcional). La firma automática crea el App ID y activa
   las capacidades (Push Notifications) sola la primera vez.
3. **API key de App Store Connect** (Usuarios y acceso → Integraciones → App Store Connect API → +),
   con rol **Admin** o **App Manager**. Se baja una sola vez el archivo `AuthKey_<KEY_ID>.p8`; anotar
   el **Key ID** y el **Issuer ID**.
4. **Firebase** (proyecto `colportores-66b3b`): agregar una app de iOS por bundle id (producción y, si
   se usa, staging) y bajar el `GoogleService-Info.plist` de cada una.
5. **Clave de APNs para FCM**: developer.apple.com → Keys → + → «Apple Push Notifications service
   (APNs)»; subir el `.p8` en Firebase → Configuración del proyecto → Cloud Messaging → app de iOS
   (con su Key ID y el Team ID). Esta clave no va en GitHub: solo en Firebase.
6. **Cliente OAuth de iOS** para el respaldo en Drive (Google Cloud → `colportores-66b3b` →
   Credenciales → Crear → ID de cliente de OAuth → iOS), uno por bundle id. Ver
   [`google-drive-oauth.md`](google-drive-oauth.md), paso 5.
7. **Cargar variables y secretos** (tabla de abajo) en el environment `production` (y `staging`).
8. **Ficha de App Store**: política de privacidad con URL pública, «Privacidad de la app» (sección 7),
   cumplimiento de exportación (sección 8), capturas, y las notas para el revisor (sección 11).

## 3. Variables y secretos

Se cargan en Settings → Environments → `<entorno>`, o con `gh variable set NOMBRE --env <entorno>
--body <valor>` y `gh secret set NOMBRE --env <entorno> < archivo`. Si falta algo, `ios-release.yml`
corta en el primer paso con la lista completa y **no compila ni firma nada**.

| Nombre | Tipo | Para qué | Obligatoria | Ejemplo (inventado) |
|---|---|---|---|---|
| `APPLE_TEAM_ID` | variable | Team ID de la cuenta de Apple Developer | sí | `ABCDE12345` |
| `APP_STORE_CONNECT_KEY_ID` | variable | Key ID de la API key | sí | `ABC123DEFG` |
| `APP_STORE_CONNECT_ISSUER_ID` | variable | Issuer ID de la API key (UUID) | sí | `12345678-1234-1234-1234-123456789abc` |
| `APP_STORE_CONNECT_API_KEY_P8_BASE64` | secreto | el `AuthKey_<KEY_ID>.p8` en base64 (`base64 -i AuthKey_XXXX.p8 \| tr -d '\n'`) | sí | (secreto) |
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
| `COLPORTORES_APP_NAME` | `CFBundleDisplayName` | «Colportores Mobile» | «Colportores (staging)» | «Colportores Mobile» |
| `COLPORTORES_GOOGLE_IOS_CLIENT_ID` | `GIDClientID` + esquema URL invertido | (vacío: sin Drive) | la variable | la variable |
| `COLPORTORES_EXIGIR_FIREBASE` | falla si no hay `GoogleService-Info.plist` | `0` | `0` | `1` |

La versión sale de `pubspec.yaml` y el número de build, del número de corrida del workflow
(`--build-number`), como en Android.

La fase de build **«Colportores: configuracion por entorno»** (`ios/scripts/configurar_entorno.sh`) corre
en cada build: copia el `GoogleService-Info.plist` al bundle si está en `ios/Runner/` y agrega el cliente
de Google al `Info.plist` compilado. Valida antes de copiar: un plist que no es de esa app, incompleto o
editado a mano **corta el build**. No es un exceso: Firebase configura al registrar los plugins, antes
del primer cuadro, y con un archivo roto cierra la app al abrirla; el SDK de Google hace lo mismo al
conectar Drive si falta su esquema URL. Del lado de Dart, `GoogleEnEstaPlataforma` le pregunta al build
si trae el cliente y su esquema antes de ofrecer «Conectar con Google».

## 5. Dependencias nativas: CocoaPods

Flutter 3.44 usa Swift Package Manager por defecto, pero **con SwiftPM esta app no resuelve**:
`google_sign_in_ios` 6.3.8 pide GoogleSignIn-iOS 9.x (`gtm-session-fetcher` 3.x) y `firebase_core` 5.1.0
pide `firebase-ios-sdk` 13.1.1 (`gtm-session-fetcher` 4 o 5), y SwiftPM exige una sola versión para todo
el paquete de Firebase. Así falló la primera corrida de iOS de este repo. Con CocoaPods solo entra
`Firebase/Messaging`, que no usa esa librería.

- `pubspec.yaml`: `flutter.config.enable-swift-package-manager: false` (solo afecta a iOS y macOS).
- `ios/Podfile`: `platform :ios, '15.0'`, `use_frameworks!`, y un `post_install` que fija iOS 15 en
  todos los Pods y compila `geolocator` sin el código del permiso «siempre»
  (`BYPASS_PERMISSION_LOCATION_ALWAYS`).
- `ios/Podfile.lock` versionado: CI falla si `pod install` lo cambia. Si se sube una dependencia con
  parte nativa, bajar el artefacto `ios-generado` de la corrida de `ios-build.yml` y commitearlo.
- Con CocoaPods, FlutterFire usa Firebase iOS SDK 12.19.3 (la última publicada en CocoaPods).

**Salida:** al subir a Flutter 3.47 o más, `google_sign_in_ios` 6.4.0 admite GoogleSignIn 10 y SwiftPM
vuelve a resolver. Ahí se borran `ios/Podfile`, `ios/Podfile.lock`, los `#include?` de Pods en
`ios/Flutter/*.xcconfig` y la línea del `pubspec.yaml`. El proyecto de Xcode conserva la integración de
SwiftPM, así que no hay que rehacerla. CocoaPods dejó de recibir versiones nuevas (su repositorio
central pasa a solo lectura en diciembre de 2026): no es para quedarse.

## 6. Qué declara cada dependencia

Auditado contra el código de `lib/` y el fuente de cada plugin en las versiones de `pubspec.lock`.
`scripts/ios/verificar_declaraciones.py` falla en CI si el código y las declaraciones se separan.

| Dependencia | Qué usa la app | Qué declara | Dónde |
|---|---|---|---|
| `geolocator` | permiso «mientras se usa», posición y stream en primer plano | `NSLocationWhenInUseUsageDescription`. Sin «siempre», sin ubicación temporal, sin modo `location` | `Info.plist`; `Podfile` (sin el código de «siempre») |
| `image_picker` | `pickImage` de cámara y galería, `requestFullMetadata: false` | `NSCameraUsageDescription`; `NSPhotoLibraryUsageDescription` (iOS no llega a pedirlo con el selector del sistema, pero el plugin enlaza la API y App Store lo exige). Sin micrófono | `Info.plist` |
| `flutter_image_compress` | comprime en memoria | nada (no guarda en la galería) | |
| `url_launcher` | abre los términos (https) en el navegador; no llama `canLaunchUrl` | nada (sin `LSApplicationQueriesSchemes`) | |
| `app_links` + `supabase_flutter` | deep link `io.supabase.colportores://login-callback/` | `CFBundleURLTypes`; `FlutterDeepLinkingEnabled` en `false` | `Info.plist` |
| `google_sign_in` | autoriza el respaldo en Drive | `GIDClientID` y el esquema URL invertido, solo si el entorno trae el cliente | los suma `configurar_entorno.sh` al compilar |
| `firebase_core` + `firebase_messaging` | push con el título fijo del servidor; sin handler de fondo | `GoogleService-Info.plist` por entorno; entitlement `aps-environment`. Sin `remote-notification` (no hay push silenciosas) | secreto del environment; `Runner.entitlements` |
| `flutter_local_notifications` | recordatorios programados | el delegado del centro de notificaciones | `AppDelegate.swift` |
| `workmanager` | una `BGProcessingTask` (respaldo de la noche) | `BGTaskSchedulerPermittedIdentifiers` = `com.colportores.respaldo_nocturno`; `UIBackgroundModes` = `processing`. Sin `fetch` | `Info.plist`; `AppDelegate.swift` |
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

La clasificación de cada dato (por ejemplo, la cédula como «otros datos») es una lectura del código;
la confirma Cristian con la política de privacidad.

## 8. Cumplimiento de exportación

`ITSAppUsesNonExemptEncryption` está en `true`: la app trae cifrado propio además del de iOS (SQLCipher
con AES-256 para la base, libsodium con Argon2id y XChaCha20-Poly1305 para la llave, AES-256-GCM para el
respaldo). Son algoritmos estándar, pero no son «solo el cifrado del sistema operativo». En App Store
Connect, al subir el primer build: «algoritmos de cifrado estándar, en lugar de o además de los del
sistema operativo de Apple». Con esa respuesta Apple no pide documentación salvo para distribuir en
Francia; si la app se ofrece solo en Uruguay (u otros países sin Francia), alcanza. Lo confirma Cristian.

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

1. Cargar el environment (secciones 2 y 3).
2. Actions → **iOS release (TestFlight)** → Run workflow → rama `production`, entorno `production`,
   **sin** tildar «Subir»: firma y deja el `.ipa` como artefacto. Sirve para ver que la firma anda.
3. Lo mismo tildando «Subir»: el build aparece en App Store Connect → TestFlight a los minutos.
4. En TestFlight: contestar el cumplimiento de exportación (sección 8), agregar probadores internos e
   instalar en un iPhone. Hacer la **prueba en dispositivo** (sección 12).
5. Para App Store «Unlisted»: enviar a revisión como una app pública y pedir la distribución no listada
   en https://developer.apple.com/contact/request/unlisted-app/ (Apple la aprueba aparte).

Staging: igual, con entorno `staging` desde `staging` o `develop`; queda con el bundle id `.staging`.

No hay publicación automática: `ios-release.yml` solo corre a mano. Si más adelante se quiere que cada
merge a `production` suba a TestFlight (como hace `production.yml` con Play), es agregarle ese disparo.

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
- [ ] **Eliminación de cuenta (regla 5.1.1(v)): falta.** Apple exige que una app que deja crear una
  cuenta permita iniciar su eliminación desde la app. Hoy existe «Borrar datos locales», que no elimina
  la cuenta. Es alcance nuevo: lo decide Cristian (pendiente del PR de #780).
- [ ] **Cifrado:** sección 8. **Privacidad de la app:** sección 7.
- [ ] **Ícono:** hoy es la marca del inicio de sesión (cuadrado azul sobre crema), generada con
  `scripts/ios/generar_iconos.py`. Cumple lo que Apple exige (1024×1024, sin transparencia, sin esquinas
  redondeadas), pero no es un ícono diseñado: si se diseña uno, se reemplazan los PNG de
  `ios/Runner/Assets.xcassets/AppIcon.appiconset/`.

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

- **La firma y la subida** (`ios-release.yml`): nunca corrió con una cuenta de Apple. Lo probado es
  que sin credenciales corta con la lista de lo que falta.
- **El build de release abierto en un equipo:** se compila e inspecciona, no se ejecuta (límite de
  Flutter con el simulador). La prueba de humo corre el build de debug.
- **Las validaciones de App Store Connect** al subir (textos de permisos que exige el análisis del
  binario, manifiestos de privacidad de terceros, ícono): solo se ven con una subida real.
- **Push, GPS, cámara, Keychain, respaldo de la noche y Google reales:** sección 12.

## 14. Archivos

| Archivo | Qué es |
|---|---|
| `ios/Podfile`, `ios/Podfile.lock` | dependencias nativas (sección 5) |
| `ios/Flutter/Identidad.xcconfig` | identidad sin entorno (sección 4) |
| `ios/scripts/configurar_entorno.sh` | fase de build: Firebase y Google por entorno |
| `ios/Runner/Info.plist`, `Runner.entitlements`, `PrivacyInfo.xcprivacy` | declaraciones (secciones 6 a 8) |
| `scripts/ios/verificar_declaraciones.py` | declaraciones contra el código (Linux o macOS) |
| `scripts/ios/verificar_build.py` | inspección de un `.app` compilado (macOS) |
| `scripts/ios/humo.sh`, `analizar_captura.swift` | prueba de humo en el simulador (macOS) |
| `scripts/ios/validar_release.sh` y `probar_*.sh` | validación del environment y sus pruebas |
| `scripts/ios/generar_iconos.py` | ícono y pantalla de lanzamiento a partir de la marca |
| `.github/workflows/ios-build.yml`, `ios-release.yml` | verificación en cada PR; firma y subida a mano |
