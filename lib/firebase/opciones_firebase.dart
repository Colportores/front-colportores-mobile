import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

import 'firebase_options_production.dart' as produccion;
import 'firebase_options_staging.dart' as staging;

/// Las dos configuraciones de Firebase de la app (#799, proyecto `colportores-66b3b`). Cada una
/// tiene su app Android y su app iOS, con el mismo paquete en las dos plataformas:
/// - [produccion]: `com.colportores.mobile`;
/// - [staging]: `com.colportores.mobile.staging`.
enum EntornoFirebase { produccion, staging }

/// `APP_ENV` y `COLPORTORES_APP_ID_SUFFIX` los pasan como `--dart-define` los workflows de build
/// (`android-build.yml`, `ios-release.yml`); son los mismos valores que eligen el applicationId y el
/// bundle id. Sin ellos (desarrollo local, Docker, el CI de develop) quedan vacíos.
const _appEnvDelBuild = String.fromEnvironment('APP_ENV');
const _sufijoDelBuild = String.fromEnvironment('COLPORTORES_APP_ID_SUFFIX');

/// Qué configuración de Firebase lleva este build, o `null` si ninguna.
///
/// - Sufijo `.staging` → [EntornoFirebase.staging] (el paquete es `com.colportores.mobile.staging`).
/// - Sin sufijo y `APP_ENV=production` → [EntornoFirebase.produccion] (el environment `production`
///   la tiene; ese build se compila sin sufijo).
/// - Cualquier otra combinación (desarrollo local, un sufijo distinto) → `null`: la app arranca sin
///   push remotas, como hasta ahora, y no registra tokens de desarrollo en las apps de Firebase de
///   staging o producción.
EntornoFirebase? entornoFirebaseDelBuild({
  String appEnv = _appEnvDelBuild,
  String sufijo = _sufijoDelBuild,
}) {
  if (sufijo == '.staging') return EntornoFirebase.staging;
  if (sufijo.isEmpty && appEnv == 'production') return EntornoFirebase.produccion;
  return null;
}

/// Las opciones de Firebase de [entorno] para la plataforma en la que corre la app, o `null` si
/// [entorno] es `null` o esa configuración no tiene la plataforma (FlutterFire lanza
/// [UnsupportedError] en `currentPlatform` para las plataformas que no se configuraron).
///
/// [produccionActual] y [stagingActual] son para los tests; la app usa los `DefaultFirebaseOptions`
/// que genera `flutterfire configure` en `firebase_options_<entorno>.dart`.
FirebaseOptions? opcionesDeFirebase(
  EntornoFirebase? entorno, {
  FirebaseOptions Function()? produccionActual,
  FirebaseOptions Function()? stagingActual,
}) {
  final leer = switch (entorno) {
    null => null,
    EntornoFirebase.produccion =>
      produccionActual ?? () => produccion.DefaultFirebaseOptions.currentPlatform,
    EntornoFirebase.staging =>
      stagingActual ?? () => staging.DefaultFirebaseOptions.currentPlatform,
  };
  if (leer == null) return null;
  try {
    return leer();
  } on UnsupportedError {
    return null;
  }
}
