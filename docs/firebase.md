# Firebase: apps por entorno

Push remotas (HU-NOT-003, ADR-014) con Firebase Cloud Messaging, proyecto `colportores-66b3b`.
Decisión de Cristian del 30/11–01/12 (#799): paquete nuevo y dos configuraciones de Firebase,
producción y staging, cada una con su app Android y su app iOS.

## Entornos y apps

| Entorno | Android (`applicationId`) | iOS (bundle id) |
|---|---|---|
| producción | `com.colportores.mobile` | `com.colportores.mobile` |
| staging | `com.colportores.mobile.staging` | `com.colportores.mobile.staging` |

Los App ID de Firebase **no van en el código**: los de Android están en la variable
`FIREBASE_ANDROID_APP_ID` de cada environment de GitHub y dentro de `android/app/google-services.json`.
Los de iOS están en el `GoogleService-Info.plist` de cada app.

- Las apps **Android** se reutilizan, **no se borran ni se recrean**: Firebase bloquea el paquete
  unos 30 días después de quitar una app.
- Las apps **iOS** se registraron el 01/12 con `flutterfire configure` (#799). Para subir la clave de
  APNs a cada una, ver `docs/ios-deploy.md`, paso 5.
- El paquete viejo (`com.colportores.colportores_mobile[.staging]`, en iOS `com.colportores.colportoresMobile`)
  queda solo en los APK que ya se repartieron. El paquete nuevo es otra app, no una actualización.

## De dónde sale la configuración en cada build

La app llama `Firebase.initializeApp()`, que lee la configuración nativa del build
(`PushRemotasFirebase.iniciar`). Si falla, la app arranca igual pero sin push (#780).

- **Android**: `android/app/google-services.json` está versionado, como antes de #799, y trae todas las
  apps Android del proyecto. Incluye la vieja `com.colportores.colportores_mobile.staging`, que se
  mantiene hasta que migren los evaluadores. El plugin de Google Services toma el cliente del
  `applicationId` que se compila (`android/app/build.gradle.kts`). `android-build.yml` hace dos
  controles:
  - que el archivo tenga la app;
  - si el environment tiene `FIREBASE_ANDROID_APP_ID`, que esa app sea la de la variable.

  En producción (`exigir-entorno`) los dos controles cortan el build. En staging solo avisan.
- **iOS**: el `GoogleService-Info.plist` **no se versiona**. `ios-release.yml` lo arma desde el secreto
  `IOS_GOOGLE_SERVICE_INFO_PLIST_BASE64` del environment, y `ios/scripts/configurar_entorno.sh` comprueba
  que sea del bundle id que se compila. Ver `docs/ios-deploy.md`.

## Volver a bajar la configuración

Se necesitan `firebase-tools` con una sesión de la cuenta dueña de `colportores-66b3b` (`firebase login`)
y el App ID de la app. Para Android, ese ID es la variable `FIREBASE_ANDROID_APP_ID` del environment.

```bash
# Android: el archivo trae todas las apps Android del proyecto (se baja con cualquiera de ellas)
firebase apps:sdkconfig ANDROID "<FIREBASE_ANDROID_APP_ID de production>" --project colportores-66b3b \
  -o android/app/google-services.json

# iOS: el plist de cada entorno, para cargarlo como secreto (nunca se commitea)
firebase apps:list IOS --project colportores-66b3b          # muestra los App ID de iOS
firebase apps:sdkconfig IOS "<App ID de iOS>" --project colportores-66b3b -o GoogleService-Info.plist
base64 -w0 GoogleService-Info.plist | gh secret set IOS_GOOGLE_SERVICE_INFO_PLIST_BASE64 --env <production|staging>
```

`flutterfire configure` sirve para comprobar que las apps existen y que los IDs coinciden. Con los
paquetes de la tabla y `--yes` toma las apps que ya existen y no crea nuevas. Lo que genera
(`firebase_options*.dart`, `firebase.json`) **no se commitea**: el repo usa la configuración nativa.

## Huellas de producción (#781)

Las huellas SHA-1 son públicas (no son secretos) y tienen que estar en dos lugares: en la app de
producción de Firebase y como un cliente OAuth Android por huella en Google Cloud (Drive,
`docs/google-drive-oauth.md`, paso 5).

| Huella | SHA-1 | Firebase (`com.colportores.mobile`) | Cliente OAuth Android (Drive) |
|---|---|---|---|
| Clave de subida (la del keystore del environment `production`) | `22:25:64:62:2A:D8:3D:50:9A:B0:83:7D:A8:4B:74:F6:FE:C1:AE:EE` | cargada; ya figura en `google-services.json` | creado |
| Firma de Play App Signing (la que Google pone a lo que se instala desde Play) | `FC:35:59:18:CB:EC:26:81:1C:C9:A2:5B:7D:B3:2D:81:6D:02:E4:A0` | **falta**: el 09/12 `firebase apps:android:sha:list` de la app de producción actual muestra solo la de subida (la carga del 01/12 fue en la app vieja); se agrega con `firebase apps:android:sha:create` (#883, P3) | por confirmar en Google Cloud para `com.colportores.mobile` (#883) |

Cada vez que se agrega una huella en Firebase hay que **bajar de nuevo** `android/app/google-services.json`
(comando de «Volver a bajar la configuración») y commitearlo: el archivo versionado de `develop`
todavía solo trae el cliente de la clave de subida para `com.colportores.mobile`. Eso no afecta a las
push (FCM no usa ese cliente) ni al respaldo en Drive (que usa el cliente web y el cliente Android de
Google Cloud); lo que cambia es que el archivo no queda igual al que muestra Firebase.

Faltan, y los hace una persona con acceso a Play Console y Google Cloud:

- Probar «Conectar con Google» con la app instalada desde Play (prueba interna), no con el AAB firmado
  con la clave de subida.
- Si se cambia la clave de subida o se activa otra firma de Play, repetir la tabla.
