// El rectángulo de un paquete descargado sale del encabezado de su archivo PMTiles v3 (127 bytes):
// sirve también para los paquetes que se bajaron antes de que el catálogo trajera el `bbox`.
import 'dart:io';
import 'dart:typed_data';

import 'package:colportores_mobile/features/tiles/data/services/lector_bbox_pmtiles.dart';
import 'package:colportores_mobile/features/tiles/domain/entities/paquete_tiles.dart';
import 'package:test/test.dart';

/// Un encabezado PMTiles v3 con ese rectángulo, en grados; con [largo] menor, uno cortado.
Uint8List encabezado(
  double oeste,
  double sur,
  double este,
  double norte, {
  int version = 3,
  String magia = 'PMTiles',
  int largo = LectorBboxPmtiles.largoEncabezado,
}) {
  final bytes = Uint8List(LectorBboxPmtiles.largoEncabezado)
    ..setRange(0, 7, magia.codeUnits)
    ..[7] = version;
  ByteData.sublistView(bytes)
    ..setUint8(100, 0)
    ..setUint8(101, 15)
    ..setInt32(102, (oeste * 1e7).round(), Endian.little)
    ..setInt32(106, (sur * 1e7).round(), Endian.little)
    ..setInt32(110, (este * 1e7).round(), Endian.little)
    ..setInt32(114, (norte * 1e7).round(), Endian.little);
  return Uint8List.sublistView(bytes, 0, largo);
}

void main() {
  group('desdeEncabezado', () {
    test('lee el rectángulo del encabezado, en grados', () {
      final bbox = LectorBboxPmtiles.desdeEncabezado(encabezado(-60.495, -32.095, -60.43, -32.04));

      expect(bbox!.oeste, closeTo(-60.495, 1e-7));
      expect(bbox.sur, closeTo(-32.095, 1e-7));
      expect(bbox.este, closeTo(-60.43, 1e-7));
      expect(bbox.norte, closeTo(-32.04, 1e-7));
    });

    test('un encabezado cortado no es un PMTiles', () {
      expect(LectorBboxPmtiles.desdeEncabezado(encabezado(-60, -33, -59, -32, largo: 100)), isNull);
    });

    test('sin la marca «PMTiles» o de otra versión, no lo lee', () {
      expect(
        LectorBboxPmtiles.desdeEncabezado(encabezado(-60, -33, -59, -32, magia: 'PMTilex')),
        isNull,
      );
      expect(LectorBboxPmtiles.desdeEncabezado(encabezado(-60, -33, -59, -32, version: 2)), isNull);
    });

    test('un rectángulo invertido o en cero no sirve de límite', () {
      expect(LectorBboxPmtiles.desdeEncabezado(encabezado(-59, -33, -60, -32)), isNull);
      expect(LectorBboxPmtiles.desdeEncabezado(encabezado(0, 0, 0, 0)), isNull);
    });
  });

  group('deArchivo y deArchivos', () {
    late Directory carpeta;

    setUp(() => carpeta = Directory.systemTemp.createTempSync('bbox_pmtiles'));
    tearDown(() => carpeta.deleteSync(recursive: true));

    String escribir(String nombre, List<int> bytes) {
      final archivo = File('${carpeta.path}/$nombre')..writeAsBytesSync(bytes);
      return archivo.path;
    }

    test('lee el encabezado de un archivo más largo que el encabezado', () async {
      final ruta = escribir('a.pmtiles', [
        ...encabezado(-60.495, -32.095, -60.43, -32.04),
        ...List.filled(500, 7),
      ]);

      final bbox = await LectorBboxPmtiles.deArchivo(ruta);

      expect(bbox!.oeste, closeTo(-60.495, 1e-7));
    });

    test('un archivo que no existe o que no es un PMTiles da null, sin lanzar', () async {
      expect(await LectorBboxPmtiles.deArchivo('${carpeta.path}/no_esta.pmtiles'), isNull);
      expect(await LectorBboxPmtiles.deArchivo(escribir('mal.pmtiles', [1, 2, 3])), isNull);
    });

    test('un paquete en partes abarca todas', () async {
      final a = escribir('a.pmtiles', encabezado(-57, -35, -56, -34.5));
      final b = escribir('b.pmtiles', encabezado(-56.5, -34.6, -55.5, -34));

      final bbox = await LectorBboxPmtiles.deArchivos([a, b]);

      expect(
        bbox,
        isA<BboxPaquete>()
            .having((x) => x.oeste, 'oeste', closeTo(-57, 1e-7))
            .having((x) => x.sur, 'sur', closeTo(-35, 1e-7))
            .having((x) => x.este, 'este', closeTo(-55.5, 1e-7))
            .having((x) => x.norte, 'norte', closeTo(-34, 1e-7)),
      );
    });

    test('si una parte no se puede leer no hay límites: con la mitad la cámara dejaría afuera la '
        'otra', () async {
      final a = escribir('a.pmtiles', encabezado(-57, -35, -56, -34.5));

      expect(await LectorBboxPmtiles.deArchivos([a, '${carpeta.path}/falta.pmtiles']), isNull);
    });

    test('sin archivos no hay rectángulo', () async {
      expect(await LectorBboxPmtiles.deArchivos(const []), isNull);
    });
  });
}
