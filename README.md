# front-colportores-mobile

App móvil del colportor: mapa offline, registro de visitas, ventas, cobranzas y jornada de trabajo. **Offline-first** — funciona sin conexión y sincroniza cuando la hay.

**Estado: Sprint 2** — proyecto Flutter con Clean Architecture, la feature `auth` como plantilla (use case + repositorio + data sources, con tests), logger del proyecto, CI, custodia de la sal de cifrado y la DB local cifrada (Drift + SQLCipher, todavía sin tablas: el modelo de dominio es el issue #8). La derivación de la clave y el primer login que abre la DB llegan con HU-AUTH-009 (Sprint 3), junto con el login real contra Supabase.

## Contexto

Parte del sistema [Colportaje App](https://github.com/Colportores). La arquitectura, los flujos y las decisiones viven en la [documentación de la organización](https://github.com/Colportores/docs-organizacion).

- Habla con su BFF ([bff-colportores](https://github.com/Colportores/bff-colportores)) para lectura y escritura ([ADR-016](https://github.com/Colportores/docs-organizacion/blob/main/docs/decisiones/ADR-016-bff-por-aplicacion.md)). Mantiene camino directo a Supabase Realtime, a Google Drive (backup) y a Storage (PMTiles).
- Stack: Flutter 3.47 + Riverpod 3.x (codegen) + Drift/SQLCipher + MapLibre (`maplibre_gl`: mapa nativo con PMTiles propios, online y offline; desde el 06/10, #286) ([ADR-007](https://github.com/Colportores/docs-organizacion/blob/main/docs/decisiones/ADR-007-stack-flutter.md); el ADR dice Riverpod 2.x y `sqlcipher_flutter_libs` — ver notas en `pubspec.yaml`).
- Arquitectura interna: Clean Architecture, `presentation → domain → data → infrastructure` ([ADR-009](https://github.com/Colportores/docs-organizacion/blob/main/docs/decisiones/ADR-009-clean-architecture.md)). El dominio es Dart puro — y un test lo verifica (`test/unit/arquitectura/`).
- Toda escritura que va al cloud pasa primero por `sync_queue` ([ADR-006](https://github.com/Colportores/docs-organizacion/blob/main/docs/decisiones/ADR-006-arquitectura-sync.md), [ADR-013](https://github.com/Colportores/docs-organizacion/blob/main/docs/decisiones/ADR-013-sync-robusto.md)); el motor vive en `packages/sync_engine` ([ADR-017](https://github.com/Colportores/docs-organizacion/blob/main/docs/decisiones/ADR-017-sync-engine-paquete.md), dueño `@BrunoFCapri`).

## Estructura

Feature-first ([convenciones §1.2](https://github.com/Colportores/docs-organizacion/blob/main/docs/convenciones-desarrollo.md)). `auth` es la plantilla: copiar su forma para cada feature nueva.

```
lib/
├── main.dart                  ← composición: acá se eligen las implementaciones (overrides)
├── app.dart                   ← MaterialApp; sesión → inicio, sin sesión → login
├── core/
│   ├── error/failure.dart     ← sealed Failure (Either<Failure, T> en todo use case)
│   ├── usecases/use_case.dart ← UseCase<T, Params>, StreamUseCase, NoParams
│   ├── logging/app_logger.dart← [NIVEL][MÓDULO][OPERACIÓN] mensaje — {json}
│   ├── secure_storage/        ← la DEK de la DB y sus dos envoltorios (ADR-006)
│   │   ├── almacen_seguro.dart          (puerto + ClaveSegura: el inventario de secretos)
│   │   ├── almacen_seguro_keystore.dart (único archivo que conoce flutter_secure_storage)
│   │   ├── custodia_clave_db.dart       (DEK en el almacén, envoltorio por contraseña, marca)
│   │   ├── archivo_envoltorio_dek.dart  (la DEK envuelta con Argon2id: archivo fuera del almacén)
│   │   ├── envoltorio_dek.dart          (formato del envoltorio: cabecera versionada)
│   │   ├── cripto_sodium.dart           (único archivo que conoce libsodium: Argon2id + cifrado)
│   │   ├── clave_db.dart                (ClaveDb, ClaveEnvoltorio y los puertos de cripto)
│   │   └── fakes/…_en_memoria.dart      (para desarrollo y tests)
│   ├── dispositivo/           ← bloqueo de pantalla y nivel del Keystore (canal nativo propio)
│   └── database/              ← DB local cifrada: Drift + SQLCipher (ADR-006, ADR-009)
│       ├── app_database.dart            (AppDatabase: GeneratedDatabase a mano; sin tablas hasta #8)
│       ├── database_helper.dart         (único archivo que conoce el PRAGMA key: abrir/cerrar/borrar)
│       └── database_providers.dart      (databaseHelperProvider + dbLocalProvider: AppDatabase? por sesión)
└── features/auth/
    ├── domain/                ← Dart puro
    │   ├── entities/sesion.dart
    │   ├── repositories/auth_repository.dart          (interfaz)
    │   └── usecases/iniciar_sesion_use_case.dart …    (validan, normalizan, delegan)
    ├── data/
    │   ├── models/sesion_model.dart                   (entidad + json)
    │   ├── datasources/auth_remote_data_source.dart   (interfaz; Supabase en S3)
    │   ├── datasources/auth_local_data_source.dart    (interfaz; secure_storage en S2)
    │   ├── datasources/fakes/…_en_memoria.dart        (para desarrollo y tests)
    │   └── repositories/auth_repository_impl.dart     (traduce excepciones → Failure)
    └── presentation/
        ├── providers/auth_providers.dart              (cableado Riverpod, codegen)
        ├── providers/sesion_notifier.dart             (estado de sesión)
        └── pages/login_page.dart · inicio_page.dart
test/
├── unit/          ← dominio y data con package:test (sin Flutter); core con flutter_test
├── widget/        ← flujo de login completo con los fakes
└── unit/arquitectura/dominio_puro_test.dart ← falla si domain/ importa Flutter/Drift/Supabase
```

Reglas que el código de `auth` ejemplifica y que aplican a todas las features:

- Los use cases validan y devuelven `Left(FailureValidacion)` con errores por campo; nunca lanzan.
- Los data sources lanzan excepciones tipadas; **solo** el repositorio las traduce a `Failure`.
- Los providers de data sources no tienen implementación por defecto: se inyectan en `main.dart` con `overrideWithValue`. Si alguien olvida cablear uno, la app falla al arrancar, no en producción.
- Logs solo con UUIDs y códigos. Nunca email, nombre ni teléfono.
- La DB local se toma de `dbLocalProvider` (`AppDatabase?`: `null` sin sesión). La abre el flujo de login con la clave derivada (`DatabaseHelper.abrir`, HU-AUTH-009) y la cierra `SesionNotifier.cerrarSesion`, que además destruye la clave. Nadie fuera de `core/database/` conoce el `PRAGMA key`.

## Desarrollo

Todo lo que no necesita un dispositivo corre en Docker (Flutter + Android SDK incluidos):

```sh
docker compose -f compose.dev.yml build                                   # una vez
docker compose -f compose.dev.yml run --rm flutter bash scripts/check.sh  # = CI: format, analyze (+ riverpod_lint), tests, cobertura
docker compose -f compose.dev.yml run --rm flutter flutter test           # solo tests
docker compose -f compose.dev.yml run --rm flutter dart run build_runner build      # regenerar *.g.dart
docker compose -f compose.dev.yml run --rm flutter flutter build apk --debug
```

- **Check local en secuencia (`J=1`).** En local el check completo se corre con `docker compose -f compose.dev.yml run --rm -e J=1 flutter bash scripts/check.sh` (o `flutter test --concurrency=1` si lo corrés suelto): un solo `flutter_tester` en vez de ~8 en paralelo, para no pasar de los 3 GB que `compose.dev.yml` le fija al contenedor (`mem_limit: 3g`). Sin `J` los tests corren en paralelo, que es lo que usa CI.
- **Imagen y cachés compartidas.** `-p <nombre>` propio está bien para aislar contenedores, `build/` y `android/.gradle`; la imagen (`front-colportores-mobile-dev:latest`) y las cachés de pub y Gradle (`front-colportores-mobile_pub_cache`, `front-colportores-mobile_gradle_cache`) son compartidas por todos los proyectos.
  `docker compose build` solo cuando cambia `dockerfile.dev` (y nunca `down -v` sobre esas cachés).
- `build/` y `android/.gradle` viven en volúmenes Linux (D8/dex falla sobre el bind mount de Windows). Para sacar el APK al host:
  `docker run --rm -v front-colportores-mobile_build_out:/b -v "$PWD":/out alpine cp /b/app/outputs/flutter-apk/app-debug.apk /out/`
- `*.g.dart` **no se commitea**: se genera con `build_runner` (CI lo hace en cada corrida).
- **SQLCipher** lo empaqueta `package:sqlite3` con [hooks](https://pub.dev/documentation/sqlite3/latest/topics/hook-topic.html) (`hooks.user_defines.sqlite3.source: sqlcipher` en `pubspec.yaml`): en el primer build o `flutter test` baja el binario precompilado de la plataforma desde los releases de GitHub del paquete (verificado por sha256) a `.dart_tool/hooks_runner/`. Hace falta red esa primera vez; no hay nada que instalar en el host ni en la imagen (en Linux linkea el `libcrypto.so.3` que Ubuntu ya trae). Los tests de `core/database` corren contra ese SQLCipher real, no contra un fake.
- **`drift_dev`** está instalado (2.35.x desde Flutter 3.47, que destraba `analyzer` 13; antes fijo en 2.34.0 con Flutter 3.44 — ver nota en `pubspec.yaml`) y corre con `build_runner`. `AppDatabase` sigue siendo un `GeneratedDatabase` escrito a mano hasta que entre la primera tabla (#70).
- **Análisis: `dart analyze --fatal-infos`, no `flutter analyze`.** Las reglas de Riverpod vienen de `riverpod_lint` como plugin nativo del analyzer (`analysis_options.yaml` → `plugins`), y `flutter analyze` no muestra diagnósticos de plugins. Desde Dart 3.13 (Flutter 3.47) el plugin se declara directo (`riverpod_lint: ^3.1.9`); antes pasaba por un envoltorio local que fijaba `analysis_server_plugin` (#87, #792). La primera corrida compila el plugin (~45 s extra).
- `dart format` usa 100 columnas (`formatter.page_width` en `analysis_options.yaml`).
- Para correr en un teléfono o emulador se usa `flutter run` desde el host: el contenedor no ve USB ni emuladores de Windows. Sin Supabase configurado la app usa fakes en memoria: cuenta demo `demo@colportores.app` / `demo1234`.

### Supabase (auth real)

La app se autentica contra Supabase Auth (ADR-016) cuando se compila con `SUPABASE_URL` y `SUPABASE_ANON_KEY` (`lib/core/config/config_supabase.dart`; sirve la anon key legacy o la publishable key nueva); si falta alguno, cae a los fakes en memoria, así los tests y CI no dependen de un proyecto. La anon key es pública, pero no se versiona: cambia por entorno.

```sh
cp .env.json.example .env.json          # gitignored; completar con los valores del proyecto
flutter run --dart-define-from-file=.env.json
# o, sin archivo:
flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
```

- «Contactar a soporte» (vista 13) abre el WhatsApp de soporte, +54 3751 530020 (`https://wa.me/5493751530020`). El número es configuración (`lib/core/config/config_soporte.dart`): se cambia en compilación con `--dart-define=SOPORTE_WHATSAPP=<código de país y número, sin +>` (en Argentina los celulares llevan el 9: `549…`) y `--dart-define=SOPORTE_WHATSAPP_VISIBLE="+54 …"`.
- La app entra solo con correo y contraseña (decisión del 02/10: no hay inicio de sesión con Google ni con otro proveedor). El respaldo en Google Drive es otro flujo y sigue (HU-SYNC-004). Los enlaces del correo (verificación y recuperación) vuelven por el deep link `io.supabase.colportores://login-callback/` (intent-filter en `AndroidManifest.xml`); el de recuperación puede traer `?code=` (lo canjea `supabase_flutter`) o `?token_hash=<código>&type=recovery` (la plantilla nueva, backend-supabase#313: lo canjea la app con `verifyOTP`, `RegistroEnlacesAuth` + `AuthRemoteDataSourceSupabase.enlacesRecuperacion`); esa URL tiene que estar allowlisteada en Supabase → Authentication → URL Configuration → Redirect URLs. **Al apagar el proveedor Google en Supabase (Authentication → Providers) NO se saca esa URL del allowlist**: el reenvío de la verificación sigue usándola (`ConfigSupabase.redirectBase`).
- El respaldo en Google Drive (HU-SYNC-004, Configuración → «Respaldo» → «Cuenta Drive») usa `google_sign_in` solo para autorizar el permiso `drive.appdata`. Sin `--dart-define=GOOGLE_SERVER_CLIENT_ID=…` (y `GOOGLE_IOS_CLIENT_ID` en iOS) la app corre igual pero no se puede conectar: registro y pasos en `docs/google-drive-oauth.md`.
- La verificación de email (HU-AUTH-002) vuelve por un deep link propio, mismo scheme/host, path distinto: `io.supabase.colportores://login-callback/verificado` (issue #84). **Pendiente de sumar** esa URL —o un comodín `io.supabase.colportores://login-callback/**`— en el mismo lugar que la de arriba; sin eso Supabase rechaza el `emailRedirectTo` del registro y el correo de verificación no vuelve a la app.
- `scripts/check_auth_providers.sh` verifica contra `/auth/v1/settings` que el proyecto tenga email activo y Apple apagado (si Google sigue activo, solo avisa: la app ya no lo usa); en CI lee las variables de repo `SUPABASE_URL` / `SUPABASE_ANON_KEY` (`gh variable set …`), que son también las que usa `staging.yml` si el environment `staging` no define las suyas.
- La sesión la persiste `supabase_flutter` (SharedPreferences por default). Pasarla a `flutter_secure_storage` (`Supabase.initialize(authOptions: FlutterAuthClientOptions(localStorage: …))`) está pendiente de decisión (ADR-006).
- Umbrales de cobertura (`scripts/coverage_check.sh`): total ≥ 70%, dominio ≥ 90%.

### Plataformas mínimas y push remotas (Firebase)

- **Android 10+ e iOS 15+.** iOS subió de 13 a 15 por `firebase_core` 5 / `firebase_messaging` 17 (push remotas, HU-NOT-003, ADR-014): decisión de Cristian del 11/11 en #614. El mínimo de iOS está en `IPHONEOS_DEPLOYMENT_TARGET` de `ios/Runner.xcodeproj` (los plugins de iOS van por Swift Package Manager, ver `docs/ios-deploy.md` § Dependencias nativas); no se bajan versiones de Firebase para sostener iOS viejos.
- Paquete: `com.colportores.mobile` (Android e iOS) y `com.colportores.mobile.staging` en staging (#799).
- Firebase (proyecto `colportores-66b3b`): dos configuraciones, producción y staging, cada una con su app Android y su app iOS (`docs/firebase.md`).
- Android: `android/app/google-services.json` (versionado, con las apps de los dos entornos). El plugin de Google Services se aplica solo si el archivo tiene el applicationId del build (`app/build.gradle.kts`); si no, el build avisa y la app arranca sin push. En producción (`exigir-entorno`) `android-build.yml` falla si falta la app o si no es la de `FIREBASE_ANDROID_APP_ID`.
- iOS: el `GoogleService-Info.plist` no se versiona; lo arma `ios-release.yml` desde un secreto del environment, por entorno. Sin él (desarrollo, CI) la app compila y abre sin push; uno inválido corta el build. La clave de APNs se carga en Firebase (`docs/ios-deploy.md`).
- Con la app cerrada o en segundo plano, el sistema muestra el título fijo del servidor en el canal de Android `avisos_campania` («Avisos de tu campaña»); la app arma el texto completo al tocar o al abrir.

### Marca, ícono y pantalla de arranque

La marca aprobada (logotipo 02g, «pin con libro», 30/11) y su manual están en `docs-organizacion/disenio-vistas/marca/` (`manual-de-marca.md`: zona de respeto, tamaño mínimo, qué no hacer).

- **En la app** (`lib/core/marca/logo_colportores.dart`): `LogoColportores` (el nombre con el pin: inicio de sesión y barras) y `SimboloColportores` (pantalla de arranque). Son PNG transparentes de `assets/marca/`, en su versión para fondo claro y para fondo oscuro; la versión sale de `Theme.brightness`. No bajan de 24 de alto y mantienen su proporción. `PrecargaDeMarca` las deja decodificadas antes del primer cuadro. No se suma `flutter_svg`: los PNG alcanzan.
- **Ícono** (`flutter_launcher_icons.yaml`) y **pantalla de arranque nativa** (`flutter_native_splash.yaml`), de Android e iOS, claros y oscuros, salen de `tool/marca/` (qué es cada archivo y de dónde viene: `tool/marca/LEEME.md`). Se regeneran con un comando, en Docker:

  ```
  docker compose -f compose.dev.yml run --rm flutter scripts/marca/regenerar.sh
  ```

  Las dos librerías reescriben además `AndroidManifest.xml` (le sacan `screenOrientation`), `project.pbxproj` e `Info.plist`: el script los repone. No se editan a mano los `mipmap`, los `drawable` ni el `AppIcon.appiconset`. Ícono con capa monocroma (ícono temático de Android 13) y `AppIcon` de iOS sin canal alfa; los comprueban `test/unit/marca/` y `scripts/ios/verificar_declaraciones.py`.
- **Ícono de staging** (#827, decisión de Cristian del 03/12): el mismo ícono con un engranaje en el cuadrante inferior izquierdo, solo con la identidad de staging (excepción del manual de marca § 9). Android lo toma de `android/app/src/staging/res` cuando hay `COLPORTORES_APP_ID_SUFFIX`; iOS, del catálogo `AppIcon-staging` cuando `COLPORTORES_APP_ICON_NAME` lo dice (los workflows lo ponen con el sufijo). Lo genera el mismo `scripts/marca/regenerar.sh`; cómo se dibuja, en `tool/marca/LEEME.md`.
- Para actualizar la marca: copiar los archivos nuevos de `docs-organizacion/disenio-vistas/marca/` a `assets/marca/` y `tool/marca/` y regenerar.

## CI

`ci.yml` (push a `develop`/`staging`/`production`; PR contra esas y contra `feature/**`): `build_runner`, `dart format --set-exit-if-changed`, `dart analyze --fatal-infos` (incluye las reglas de Riverpod del plugin `riverpod_lint`), `flutter test --coverage` con umbrales, y el smoke test de proveedores de Supabase Auth (omitido si no hay variables). No compila el APK: eso (y la validación de que el hook de SQLCipher resuelve los binarios de Android) pasó a `staging.yml`, ver «Despliegue»; para la demo se corre a mano desde `develop`. La versión de Flutter de CI y de `dockerfile.dev` se suben juntas.

## Despliegue (staging y production)

Ramas `develop → staging → production`. Los compilados de despliegue no corren en el CI de develop: salen de dos workflows que comparten `android-build.yml` (`workflow_call`) y toman variables y secretos de los GitHub Environments `staging` y `production`.

| Workflow | Cuándo | Qué compila | Dónde publica |
|---|---|---|---|
| `staging.yml` | push a `staging` | APK release, `applicationId` con sufijo `.staging` y nombre «Colportores (staging)», variables de **dev** | pre-release `staging-<n>` en GitHub Releases |
| `staging.yml` | a mano (`gh workflow run staging.yml --ref develop`) | por defecto el `app-debug.apk` de la demo (debug, sin sufijo, Supabase dev) | artefacto de Actions; pre-release solo si se pide y desde `staging`/`develop` |
| `production.yml` | push a `production`: release-please abre el Release PR; al mergearlo crea el tag `vX.Y.Z` y el GitHub Release y despliega en la misma corrida. A mano: ensayo (`dry_run`) o redespliegue de un tag | AAB + APK release firmados desde el tag, variables de **producción** (exige `APP_ENV=production` y rechaza el proyecto dev) | Google Play (track `PLAY_TRACK`, por defecto `internal`, en borrador), adjuntos al GitHub Release, y `ios-release.yml` (TestFlight) si existe |

Versionado automático (SemVer desde los commits, Conventional Commits en el título del PR), cómo se corta un release, hotfix y rollback: [`docs/releases.md`](docs/releases.md).

- Variables (`vars`, no secretas): `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `APP_ENV` y opcionales (`GOOGLE_SERVER_CLIENT_ID`, `SOPORTE_WHATSAPP`, `SOPORTE_WHATSAPP_VISIBLE`, `LOG_LEVEL`). En `staging`, si el environment no las define, valen las del repo (proyecto dev).
- Secretos del environment: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` (obligatorios en producción; en staging, sin ellos el release se firma con la clave de debug del runner y para actualizarlo hay que desinstalar) y `PLAY_SERVICE_ACCOUNT_JSON` (producción).
- `android/app/build.gradle.kts` lee del entorno el sufijo (`COLPORTORES_APP_ID_SUFFIX`), el nombre (`COLPORTORES_APP_NAME`) y la keystore (`ANDROID_KEYSTORE_PATH` y compañía). Sin esas variables (local, Docker) el build es el de siempre.
- El repo es público: ningún paso imprime valores, la keystore se decodifica a un archivo temporal que se borra al final y los `dart-define` van por archivo (`--dart-define-from-file`), no por la línea de comandos.

### iOS

Guía completa en [`docs/ios-deploy.md`](docs/ios-deploy.md): qué falta cargar, cómo publicar, qué declara cada dependencia y la prueba en un iPhone.

| Workflow | Cuándo | Qué hace |
|---|---|---|
| `ios-build.yml` | cada PR que toca `ios/`, `lib/`, `pubspec.*` o `scripts/ios/` | en un runner macOS (dependencias nativas por Swift Package Manager): análisis, `flutter build ios --release --no-codesign`, build de simulador y **prueba de humo** (abre la app en un iPhone simulado y comprueba por captura que se ve el inicio de sesión). No firma ni publica |
| `ios-release.yml` | lo lanza `production.yml` al publicar un release (`tag`, `numero-build`, `dry_run`), o a mano | compila el tag, firma con la API key de App Store Connect y, si no es un ensayo, sube a TestFlight. Sin las variables y secretos del environment corta en el primer paso con la lista de lo que falta |

En Linux no hay Xcode: todo lo de iOS se verifica en `ios-build.yml`. `python3 scripts/ios/verificar_declaraciones.py` sí corre en cualquier lado y contrasta `Info.plist`, entitlements, privacidad e íconos con lo que el código usa.

## Privacidad

Los datos personales de clientes (`persona.nombre`, `persona.apellido`, `persona.telefono`, `nota.texto`) son **local-only**: viven solo en el dispositivo del colportor y nunca llegan al cloud, por la Ley 18.331 de Uruguay. Ver [`02-restricciones.md`](https://github.com/Colportores/docs-organizacion/blob/main/docs/02-restricciones.md).

Este repositorio es **el único lugar del sistema donde esos datos existen**. La base local se abre con SQLCipher (AES-256, clave en formato crudo `x'…'`) y las tablas `persona` y `nota` nunca se sincronizan.

La clave de esa base es una **DEK aleatoria** de 256 bits que **nunca se guarda en claro**: vive envuelta dos veces ([ADR-006](https://github.com/Colportores/docs-organizacion/blob/main/docs/decisiones/ADR-006-cifrado-db-local-y-backup-e2e-en-drive.md)). Una copia la envuelve el almacén seguro del equipo (Keystore/Keychain), para que la app abra sola; la otra, Argon2id de la contraseña (libsodium), en un archivo aparte que viaja con el backup y deja recuperar la DEK si el Keystore falla. La custodia es `core/secure_storage/`; quien abre la DB con la DEK es `core/database/DatabaseHelper`; la orquestación del primer login es `InicializarDbLocalUseCase` (HU-AUTH-009).

## Licencia

© 2026 Cristian Leonel Osorio. Todos los derechos reservados. Ver [LICENSE](./LICENSE).
