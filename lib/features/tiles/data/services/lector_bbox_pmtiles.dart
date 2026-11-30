import 'dart:io';
import 'dart:typed_data';

import '../../domain/entities/paquete_tiles.dart';

/// Lee el rectángulo que cubre un archivo PMTiles de su encabezado (v3, 127 bytes): lo que el
/// paquete tiene de verdad, también si se descargó antes de que el catálogo (o el registro de
/// descargas de la app) trajera el `bbox`.
abstract final class LectorBboxPmtiles {
  /// El encabezado de PMTiles v3 mide 127 bytes.
  static const largoEncabezado = 127;

  static const _magia = [0x50, 0x4D, 0x54, 0x69, 0x6C, 0x65, 0x73]; // «PMTiles»
  static const _versionSoportada = 3;
  static const _offsetMinLon = 102;

  /// Pasa los bytes del encabezado al rectángulo; `null` si no son de un PMTiles v3 o el
  /// rectángulo no es válido. Las coordenadas son enteros de 32 bits con signo, en grados por 1e7.
  static BboxPaquete? desdeEncabezado(List<int> bytes) {
    if (bytes.length < largoEncabezado) return null;
    for (var i = 0; i < _magia.length; i++) {
      if (bytes[i] != _magia[i]) return null;
    }
    if (bytes[7] != _versionSoportada) return null;
    final datos = ByteData.sublistView(Uint8List.fromList(bytes.sublist(0, largoEncabezado)));
    double grados(int offset) => datos.getInt32(offset, Endian.little) / 1e7;
    final bbox = BboxPaquete(
      oeste: grados(_offsetMinLon),
      sur: grados(_offsetMinLon + 4),
      este: grados(_offsetMinLon + 8),
      norte: grados(_offsetMinLon + 12),
    );
    return bbox.esValido ? bbox : null;
  }

  /// El rectángulo del archivo en [ruta]; `null` si no se puede leer o no es un PMTiles.
  static Future<BboxPaquete?> deArchivo(String ruta) async {
    try {
      final archivo = await File(ruta).open();
      try {
        return desdeEncabezado(await archivo.read(largoEncabezado));
      } finally {
        await archivo.close();
      }
    } on Object {
      return null;
    }
  }

  /// El rectángulo de todo un paquete: la unión de sus partes. `null` si falta una (con la mitad de
  /// los límites la cámara dejaría afuera una parte del mapa) o no hay ninguna.
  static Future<BboxPaquete?> deArchivos(
    List<String> rutas, {
    Future<BboxPaquete?> Function(String ruta) leer = deArchivo,
  }) async {
    if (rutas.isEmpty) return null;
    BboxPaquete? total;
    for (final ruta in rutas) {
      final parte = await leer(ruta);
      if (parte == null) return null;
      total = total == null ? parte : total.union(parte);
    }
    return total;
  }
}
