// PROVISIONAL (#799): este archivo lo reemplaza entero `flutterfire configure` con la configuración de
// Firebase de STAGING (Android com.colportores.mobile.staging + iOS com.colportores.mobile.staging,
// proyecto colportores-66b3b). El comando exacto está en docs/firebase.md. Mientras siga así, un build
// de staging arranca sin push remotas (staging.yml avisa y sigue).
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

/// Lo mismo que genera FlutterFire para una plataforma sin configurar: lanza [UnsupportedError].
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase de staging sin configurar: correr flutterfire configure (docs/firebase.md).',
    );
  }
}
