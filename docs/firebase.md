# Firebase: configuración por entorno con FlutterFire

Push remotas (HU-NOT-003, ADR-014) con Firebase Cloud Messaging, proyecto `colportores-66b3b`.
Decisión de Cristian del 30/11–01/12 (#799): paquete nuevo y dos configuraciones de Firebase,
generadas con FlutterFire y versionadas en el repo. La configuración de Firebase **no es secreta**:
no hay claves privadas ni cuentas de servicio en estos archivos.

## Entornos y apps

| Entorno | Android (`applicationId`) | iOS (bundle id) | Archivo de Dart |
|---|---|---|---|
| producción | `com.colportores.mobile` (`1:224402660816:android:68c3f56774102cfbfd6dd5`) | `com.colportores.mobile` | `lib/firebase/firebase_options_production.dart` |
| staging | `com.colportores.mobile.staging` (`1:224402660816:android:475f510388c1d973fd6dd5`) | `com.colportores.mobile.staging` | `lib/firebase/firebase_options_staging.dart` |

- Las apps **Android ya están registradas** en Firebase: FlutterFire las reconoce por el paquete y las
  reutiliza. **No se borran ni se recrean**: Firebase bloquea el paquete unos 30 días después de
  quitar una app.
- Las apps **iOS** las crea `flutterfire configure` la primera vez. Sus App ID se anotan acá abajo y
  se usan para subir la clave de APNs (`docs/ios-deploy.md`, paso 5).
- El paquete viejo (`com.colportores.colportores_mobile[.staging]`, iOS `com.colportores.colportoresMobile`)
  queda solo en los APK que ya se repartieron: el paquete nuevo es otra app, no una actualización.

## Cómo elige la app su configuración

`lib/firebase/opciones_firebase.dart`:

- sufijo `.staging` (`COLPORTORES_APP_ID_SUFFIX`) → staging;
- sin sufijo y `APP_ENV=production` → producción;
- cualquier otra cosa (desarrollo local, Docker, el CI de develop) → sin Firebase: la app arranca sin
  push remotas y no registra tokens de desarrollo en las apps reales.

Los dos valores llegan como `--dart-define` desde `android-build.yml` e `ios-release.yml`, los mismos
que eligen el `applicationId` y el bundle id. La app llama `Firebase.initializeApp(options: …)` con
esas opciones (`PushRemotasFirebase.iniciar`); si no hay opciones o Firebase falla, sigue sin push
(arranque a prueba de fallos de #780).

`android-build.yml` verifica que el archivo de Dart del entorno tenga la app Android y, si el
environment tiene `FIREBASE_ANDROID_APP_ID`, que sea esa. En producción (`exigir-entorno`) falla; en
staging avisa y sigue.

## Regenerar la configuración

Hace falta `firebase-tools` con una sesión de la cuenta de Google dueña de `colportores-66b3b`
(`firebase login`; `firebase login:list` muestra si hay una) y FlutterFire CLI
(`dart pub global activate flutterfire_cli`, probado con la 1.5.0). Desde la raíz del repo:

```bash
# Producción: Android com.colportores.mobile (ya existe) + iOS com.colportores.mobile
flutterfire configure --yes --project=colportores-66b3b --platforms=android,ios \
  --android-package-name=com.colportores.mobile --ios-bundle-id=com.colportores.mobile \
  --display-name=Colportores \
  --out=lib/firebase/firebase_options_production.dart \
  --android-out=android/app/google-services.json \
  --ios-out=ios/config/production/GoogleService-Info.plist

# Staging: Android com.colportores.mobile.staging (ya existe) + iOS com.colportores.mobile.staging
flutterfire configure --yes --project=colportores-66b3b --platforms=android,ios \
  --android-package-name=com.colportores.mobile.staging --ios-bundle-id=com.colportores.mobile.staging \
  --display-name="Colportores staging" \
  --out=lib/firebase/firebase_options_staging.dart \
  --android-out=android/app/google-services.json \
  --ios-out=ios/config/staging/GoogleService-Info.plist
```

Después, antes de commitear:

- `git diff`: entran `lib/firebase/firebase_options_*.dart`, `android/app/google-services.json` (con
  las dos apps nuevas), `ios/config/*/GoogleService-Info.plist` y `firebase.json`. Si FlutterFire tocó
  `ios/Runner.xcodeproj/project.pbxproj`, `android/**/*.gradle.kts` o `pubspec.yaml`, se revierten: el
  plist de iOS de cada entorno queda en `ios/config/<entorno>/` (versionado, no es un secreto: #809);
  `ios-release.yml` lo copia a `ios/Runner/` y `ios/scripts/configurar_entorno.sh` lo pone en el bundle.
  Gradle ya aplica el plugin de Google Services cuando el archivo tiene el paquete del build.
- Que `firebase_options_production.dart` tenga el App ID `1:224402660816:android:68c3f56774102cfbfd6dd5`
  y `firebase_options_staging.dart` el `…:475f510388c1d973fd6dd5`.
- Anotar acá los App ID de iOS que se crearon.

## App ID de iOS

| Entorno | App ID de iOS |
|---|---|
| producción | (pendiente: lo crea `flutterfire configure`) |
| staging | (pendiente: lo crea `flutterfire configure`) |
