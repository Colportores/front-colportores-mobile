// El recorrido de iOS (`integration_test/recorrido_ios.dart`, #789 y #801) toca la app por las claves de
// sus widgets. Nadie lo corre en Linux (solo el simulador de macOS en CI), así que acá se comprueba lo que sí
// se puede: que cada clave que toca exista en `lib/` y que no haya dos capturas con el mismo nombre. Una
// clave renombrada sin tocar el recorrido rompería la pantalla en el simulador sin que ningún test local lo
// note.
import 'dart:io';

import 'package:colportores_mobile/features/cuenta/presentation/widgets/piezas_cuenta.dart';
import 'package:flutter_test/flutter_test.dart';

/// Las claves que `lib/` arma con una variable (`Key('cuenta_${tipo.name}')`) y que, por eso, no están
/// escritas completas en ningún archivo: se derivan de lo mismo que usa el código.
final _dinamicas = {for (final tipo in TipoDeCifra.values) 'cuenta_${tipo.name}'};

String _fuentes() {
  final buffer = StringBuffer();
  for (final entidad in Directory('lib').listSync(recursive: true)) {
    if (entidad is File && entidad.path.endsWith('.dart')) {
      buffer.writeln(entidad.readAsStringSync());
    }
  }
  return buffer.toString();
}

void main() {
  final recorrido = File('integration_test/recorrido_ios.dart').readAsStringSync();
  final lib = _fuentes();

  Iterable<String> literales(String constructor) =>
      RegExp("$constructor\\('([a-z_A-Z0-9]+)'\\)").allMatches(recorrido).map((m) => m.group(1)!);

  group('recorrido de iOS: lo que toca existe', () {
    test('cada clave exacta (`_K`) está en lib/', () {
      final claves = literales('_K').toList();
      expect(claves, isNotEmpty);
      final faltan = [
        for (final clave in claves)
          if (!_dinamicas.contains(clave) &&
              !lib.contains("Key('$clave')") &&
              !lib.contains("ValueKey('$clave')"))
            clave,
      ];
      expect(faltan, isEmpty, reason: 'claves que el recorrido toca y lib/ no tiene: $faltan');
    });

    test('cada prefijo de clave (`_P`) está en lib/', () {
      final prefijos = literales('_P').toList();
      expect(prefijos, isNotEmpty);
      final faltan = [
        for (final prefijo in prefijos)
          if (!lib.contains("Key('$prefijo")) prefijo,
      ];
      expect(faltan, isEmpty, reason: 'prefijos que el recorrido toca y lib/ no tiene: $faltan');
    });

    test('las claves del arranque y del inicio de sesión también', () {
      final claves = RegExp(
        "Key\\('((?:login|inicio|permiso|recuperacion)_[a-z_0-9]+)'\\)",
      ).allMatches(recorrido).map((m) => m.group(1)!).toSet();
      expect(claves, isNotEmpty);
      final faltan = [
        for (final clave in claves)
          if (!_dinamicas.contains(clave) && !lib.contains("Key('$clave')")) clave,
      ];
      expect(faltan, isEmpty, reason: 'claves que el recorrido usa y lib/ no tiene: $faltan');
    });

    test(
      'las capturas de las visitas no repiten nombre (la numeración las distingue, pero se leen)',
      () {
        final nombres = literales('_C').toList();
        expect(nombres, isNotEmpty);
        final repetidos = {
          for (final nombre in nombres)
            if (nombres.where((n) => n == nombre).length > 1) nombre,
        };
        expect(repetidos, isEmpty);
      },
    );
  });
}
