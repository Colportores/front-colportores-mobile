// La marca en el proyecto (#795): los archivos que la app y los generadores usan existen y cumplen lo
// que el manual (`docs-organizacion/disenio-vistas/marca/manual-de-marca.md`) y las tiendas piden.
// Lee los archivos del repo, no la app: corre con el directorio del proyecto como actual.
import 'dart:io';
import 'dart:typed_data';

import 'package:colportores_mobile/core/arranque/arranque_de_la_app.dart' show ladoDeLaMarca;
import 'package:colportores_mobile/core/marca/logo_colportores.dart';
import 'package:colportores_mobile/core/theme/tema_colportaje.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ancho, alto y tipo de color de un PNG (de su cabecera IHDR). Tipos con canal alfa: 4 y 6.
({int ancho, int alto, int tipo}) _cabecera(String ruta) {
  final bytes = File(ruta).readAsBytesSync();
  expect(bytes.sublist(0, 8), [
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
  ], reason: '$ruta es PNG');
  final datos = ByteData.sublistView(Uint8List.fromList(bytes));
  return (ancho: datos.getUint32(16), alto: datos.getUint32(20), tipo: bytes[25]);
}

bool _conAlfa(String ruta) {
  final tipo = _cabecera(ruta).tipo;
  if (tipo == 4 || tipo == 6) return true;
  // Con paleta (3) la transparencia va en un bloque `tRNS`.
  return tipo == 3 && String.fromCharCodes(File(ruta).readAsBytesSync()).contains('tRNS');
}

String _texto(String ruta) => File(ruta).readAsStringSync();

void main() {
  group('las piezas de la marca de la app', () {
    test('están las cuatro, declaradas en el pubspec, y el logo mantiene su proporción', () {
      expect(_texto('pubspec.yaml'), contains('- assets/marca/'));
      for (final asset in AssetsDeMarca.todos) {
        expect(File(asset).existsSync(), isTrue, reason: asset);
      }
      for (final asset in [AssetsDeMarca.logoClaro, AssetsDeMarca.logoOscuro]) {
        final c = _cabecera(asset);
        expect(c.ancho / c.alto, closeTo(ReglasDeMarca.proporcionDelLogo, 0.01), reason: asset);
        expect(c.tipo, 6, reason: '$asset es transparente (RGBA)');
      }
      for (final asset in [AssetsDeMarca.simboloClaro, AssetsDeMarca.simboloOscuro]) {
        final c = _cabecera(asset);
        expect(c.ancho, c.alto, reason: '$asset es cuadrado');
      }
    });
  });

  group('el ícono de la app', () {
    test('el maestro es de 1024 × 1024 y no tiene canal alfa (App Store lo rechazaría)', () {
      final c = _cabecera('tool/marca/icono-app-1024.png');
      expect((c.ancho, c.alto), (1024, 1024));
      expect(_conAlfa('tool/marca/icono-app-1024.png'), isFalse);
    });

    test(
      'todos los PNG del AppIcon de iOS son cuadrados, del tamaño que dice su Contents.json y sin alfa',
      () {
        const carpeta = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
        final contenido = _texto('$carpeta/Contents.json');
        final archivos = RegExp(
          r'"filename"\s*:\s*"([^"]+)"',
        ).allMatches(contenido).map((m) => m[1]!);
        expect(archivos, isNotEmpty);
        for (final nombre in archivos) {
          final c = _cabecera('$carpeta/$nombre');
          expect(c.ancho, c.alto, reason: nombre);
          expect(_conAlfa('$carpeta/$nombre'), isFalse, reason: '$nombre no puede tener alfa');
        }
        expect(_cabecera('$carpeta/Icon-App-1024x1024@1x.png').ancho, 1024);
      },
    );

    test('Android: ícono adaptativo con fondo, primer plano y capa monocroma (ícono temático)', () {
      final xml = _texto('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml');
      expect(xml, contains('<background android:drawable="@color/ic_launcher_background"/>'));
      expect(xml, contains('@drawable/ic_launcher_foreground'));
      expect(xml, contains('<monochrome>'));
      expect(xml, contains('@drawable/ic_launcher_monochrome'));
      expect(_texto('android/app/src/main/res/values/colors.xml'), contains('#0E1A2B'));
      for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        const base = 'android/app/src/main/res';
        expect(File('$base/mipmap-$d/ic_launcher.png').existsSync(), isTrue, reason: 'mipmap-$d');
        expect(File('$base/drawable-$d/ic_launcher_foreground.png').existsSync(), isTrue);
        expect(File('$base/drawable-$d/ic_launcher_monochrome.png').existsSync(), isTrue);
      }
      // El manifiesto sigue apuntando al mismo ícono: los lanzadores toman el adaptativo solos.
      expect(
        _texto('android/app/src/main/AndroidManifest.xml'),
        contains('android:icon="@mipmap/ic_launcher"'),
      );
    });

    test('la configuración está versionada para regenerar todo con un comando', () {
      final iconos = _texto('flutter_launcher_icons.yaml');
      expect(iconos, contains('tool/marca/icono-app-1024.png'));
      expect(iconos, contains('remove_alpha_ios: true'));
      expect(File('scripts/marca/regenerar.sh').existsSync(), isTrue);
    });
  });

  group('la pantalla de arranque nativa', () {
    test(
      'usa el mismo fondo que el primer cuadro de Flutter (el crema del tema) y su variante oscura',
      () {
        final yaml = _texto('flutter_native_splash.yaml');
        final crema = temaClaro().scaffoldBackgroundColor;
        final hex = '#${crema.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
        expect(hex, '#FAFAF7');
        expect(yaml, contains('color: "$hex"'));
        expect(yaml, contains('color_dark: "#0E1A2B"'));
        expect(yaml, contains('image_dark: tool/marca/splash-simbolo-oscuro.png'));
      },
    );

    test(
      'Android: fondo y símbolo claros y oscuros, y la de Android 12 con su variante oscura',
      () {
        const res = 'android/app/src/main/res';
        for (final d in ['drawable', 'drawable-v21', 'drawable-night', 'drawable-night-v21']) {
          final xml = _texto('$res/$d/launch_background.xml');
          expect(xml, contains('@drawable/background'), reason: d);
          expect(xml, contains('@drawable/splash'), reason: d);
        }
        expect(
          _texto('$res/values-v31/styles.xml'),
          contains('windowSplashScreenBackground">#FAFAF7'),
        );
        expect(
          _texto('$res/values-night-v31/styles.xml'),
          contains('windowSplashScreenBackground">#0E1A2B'),
        );
        // Nunca el negro del tema `Black` como único fondo: el fondo oscuro es el de la marca.
        expect(_texto('$res/values-night/styles.xml'), contains('@drawable/launch_background'));
      },
    );

    test(
      'el símbolo nativo mide lo mismo que el del primer cuadro de Flutter (4x en Android, 3x en iOS)',
      () {
        for (final d in ['drawable-xxxhdpi', 'drawable-night-xxxhdpi']) {
          expect(
            _cabecera('android/app/src/main/res/$d/splash.png').ancho / 4,
            ladoDeLaMarca,
            reason: d,
          );
        }
        for (final f in ['LaunchImage@3x.png', 'LaunchImageDark@3x.png']) {
          expect(
            _cabecera('ios/Runner/Assets.xcassets/LaunchImage.imageset/$f').ancho / 3,
            ladoDeLaMarca,
            reason: f,
          );
        }
      },
    );

    test('iOS: el símbolo y el fondo tienen su variante oscura', () {
      const catalogo = 'ios/Runner/Assets.xcassets';
      for (final f in [
        'LaunchImage.png',
        'LaunchImageDark.png',
        'LaunchImage@3x.png',
        'LaunchImageDark@3x.png',
      ]) {
        expect(File('$catalogo/LaunchImage.imageset/$f').existsSync(), isTrue, reason: f);
      }
      expect(_texto('$catalogo/LaunchBackground.imageset/Contents.json'), contains('"dark"'));
      expect(
        _texto('ios/Runner/Base.lproj/LaunchScreen.storyboard'),
        contains('image="LaunchBackground"'),
      );
    });
  });
}
