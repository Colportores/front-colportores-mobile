import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:test/test.dart';

void main() {
  group('BboxPaquete.desdeLista', () {
    test('lee [oeste, sur, este, norte] del catálogo', () {
      final bbox = BboxPaquete.desdeLista([-60.495, -32.095, -60.43, -32.04]);

      expect(bbox, const BboxPaquete(oeste: -60.495, sur: -32.095, este: -60.43, norte: -32.04));
    });

    test('acepta enteros', () {
      expect(BboxPaquete.desdeLista([-60, -33, -59, -32]), isNotNull);
    });

    for (final (nombre, valor) in <(String, Object?)>[
      ('nada', null),
      ('algo que no es una lista', 'texto'),
      ('menos de cuatro números', [1.0, 2.0, 3.0]),
      ('más de cuatro números', [1.0, 2.0, 3.0, 4.0, 5.0]),
      ('textos', ['a', 'b', 'c', 'd']),
      ('oeste mayor que este', [-60.0, -33.0, -61.0, -32.0]),
      ('sur mayor que norte', [-61.0, -32.0, -60.0, -33.0]),
      ('un lado sin extensión', [-60.0, -33.0, -60.0, -32.0]),
      ('latitud fuera del mundo', [-60.0, -95.0, -59.0, -32.0]),
      ('longitud fuera del mundo', [-190.0, -33.0, -59.0, -32.0]),
      ('NaN', [double.nan, -33.0, -59.0, -32.0]),
    ]) {
      test('$nombre → sin rectángulo, sin tirar', () {
        expect(BboxPaquete.desdeLista(valor), isNull);
      });
    }
  });

  test('la unión abarca los dos rectángulos', () {
    const a = BboxPaquete(oeste: -60, sur: -33, este: -59, norte: -32);
    const b = BboxPaquete(oeste: -59.5, sur: -34, este: -58, norte: -32.5);

    expect(a.union(b), const BboxPaquete(oeste: -60, sur: -34, este: -58, norte: -32));
  });

  test('el rectángulo no es parte de la identidad del paquete (la fija la versión)', () {
    final partes = [
      ParteTiles(origen: Uri.parse('https://x/a.pmtiles'), tamanoBytes: 1, sha256: 'a' * 64),
    ];
    final sin = PaqueteTiles(
      id: 'ciudad-x',
      nivel: NivelCobertura.ciudad,
      ambitoId: 'x',
      version: 'v1',
      partes: partes,
    );
    final con = PaqueteTiles(
      id: 'ciudad-x',
      nivel: NivelCobertura.ciudad,
      ambitoId: 'x',
      version: 'v1',
      partes: partes,
      bbox: const BboxPaquete(oeste: -60, sur: -33, este: -59, norte: -32),
    );

    expect(con, sin);
  });
}
