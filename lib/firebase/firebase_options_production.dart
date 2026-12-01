// PROVISIONAL (#799): este archivo lo reemplaza entero `flutterfire configure` con la configuración de
// Firebase de PRODUCCIÓN (Android com.colportores.mobile + iOS com.colportores.mobile, proyecto
// colportores-66b3b). El comando exacto está en docs/firebase.md. Mientras siga así, un build de
// producción arranca sin push remotas y `android-build.yml` (exigir-entorno) no deja publicarlo.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

/// Lo mismo que genera FlutterFire para una plataforma sin configurar: lanza [UnsupportedError].
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase de producción sin configurar: correr flutterfire configure (docs/firebase.md).',
    );
  }
}
