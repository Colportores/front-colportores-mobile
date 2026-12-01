import 'package:colportores_mobile/firebase/opciones_firebase.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter_test/flutter_test.dart';

const _deProduccion = FirebaseOptions(
  apiKey: 'clave-de-prueba',
  appId: '1:000000000000:android:produccion',
  messagingSenderId: '000000000000',
  projectId: 'proyecto-de-prueba',
);
const _deStaging = FirebaseOptions(
  apiKey: 'clave-de-prueba',
  appId: '1:000000000000:android:staging',
  messagingSenderId: '000000000000',
  projectId: 'proyecto-de-prueba',
);

FirebaseOptions _sinPlataforma() => throw UnsupportedError('sin configurar para esta plataforma');

void main() {
  group('entornoFirebaseDelBuild (#799: el build elige la configuración)', () {
    test('dado el sufijo .staging, entonces es staging (com.colportores.mobile.staging)', () {
      expect(entornoFirebaseDelBuild(appEnv: '', sufijo: '.staging'), EntornoFirebase.staging);
    });

    test('dado el sufijo .staging y APP_ENV=production, entonces manda el sufijo (staging): el '
        'paquete compilado es el de staging', () {
      expect(
        entornoFirebaseDelBuild(appEnv: 'production', sufijo: '.staging'),
        EntornoFirebase.staging,
      );
    });

    test('dado APP_ENV=production sin sufijo, entonces es producción (com.colportores.mobile)', () {
      expect(entornoFirebaseDelBuild(appEnv: 'production', sufijo: ''), EntornoFirebase.produccion);
    });

    test(
      'dado un build sin entorno (desarrollo local, Docker, CI de develop), entonces ninguna',
      () {
        expect(entornoFirebaseDelBuild(appEnv: '', sufijo: ''), isNull);
        // Lo que compila `flutter test` sin --dart-define: el default.
        expect(entornoFirebaseDelBuild(), isNull);
      },
    );

    test('dado otro APP_ENV u otro sufijo, entonces ninguna (no se adivina el entorno)', () {
      expect(entornoFirebaseDelBuild(appEnv: 'staging', sufijo: ''), isNull);
      expect(entornoFirebaseDelBuild(appEnv: 'Production', sufijo: ''), isNull);
      expect(entornoFirebaseDelBuild(appEnv: 'production', sufijo: '.qa'), isNull);
      expect(entornoFirebaseDelBuild(appEnv: '', sufijo: 'staging'), isNull);
    });
  });

  group('opcionesDeFirebase', () {
    test('dado producción, entonces las opciones de producción', () {
      expect(
        opcionesDeFirebase(
          EntornoFirebase.produccion,
          produccionActual: () => _deProduccion,
          stagingActual: () => _deStaging,
        ),
        same(_deProduccion),
      );
    });

    test('dado staging, entonces las opciones de staging', () {
      expect(
        opcionesDeFirebase(
          EntornoFirebase.staging,
          produccionActual: () => _deProduccion,
          stagingActual: () => _deStaging,
        ),
        same(_deStaging),
      );
    });

    test('dado ningún entorno, entonces null y no lee ninguna configuración', () {
      var leidas = 0;
      expect(
        opcionesDeFirebase(
          null,
          produccionActual: () {
            leidas++;
            return _deProduccion;
          },
          stagingActual: () {
            leidas++;
            return _deStaging;
          },
        ),
        isNull,
      );
      expect(leidas, 0);
    });

    test('dada una configuración sin esta plataforma (FlutterFire lanza UnsupportedError), '
        'entonces null: la app sigue sin push', () {
      expect(opcionesDeFirebase(EntornoFirebase.staging, stagingActual: _sinPlataforma), isNull);
      expect(
        opcionesDeFirebase(EntornoFirebase.produccion, produccionActual: _sinPlataforma),
        isNull,
      );
    });

    test('dada otra falla al leerla, entonces sube (no se confunde con «sin configurar»)', () {
      expect(
        () => opcionesDeFirebase(
          EntornoFirebase.produccion,
          produccionActual: () => throw StateError('otra cosa'),
        ),
        throwsStateError,
      );
    });

    test('con los archivos del repo, cada entorno devuelve opciones o null, nunca lanza', () {
      // Hasta correr `flutterfire configure` (#799) los dos archivos son provisionales y dan null;
      // después, las opciones del entorno. En los dos casos el arranque no se cae.
      for (final entorno in EntornoFirebase.values) {
        expect(() => opcionesDeFirebase(entorno), returnsNormally);
      }
    });
  });
}
