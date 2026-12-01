import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import 'recibido_sin_confirmar_del_servidor.dart';

/// Lectura del stock del colportor desde la DB local (HU-STK-004). Solo lee: la tabla `stock` es una
/// réplica del servidor y la app nunca la escribe (contrato-sync-engine §2, política `pull`).
///
/// **Con una excepción al leer** (HU-STK-009, 37C): lo que la colportora confirmó haber recibido y el
/// servidor todavía no sumó se ve sumado apenas se confirma ([RecibidoSinConfirmarDelServidor]), y deja de
/// sumarse cuando sube. La tabla no se toca.
///
/// La vista «Mi stock» (#512, espera diseño) se apoya en esto; hoy no hay pantalla que lo consuma.
class StockLocalDataSource {
  StockLocalDataSource(this._db) : _recibido = RecibidoSinConfirmarDelServidor(_db);

  final AppDatabase _db;
  final RecibidoSinConfirmarDelServidor _recibido;

  /// El stock vivo (sin bajas lógicas) del colportor [usuarioId], ordenado por producto, y cada vez
  /// que el pull lo cambia (o que confirma algo recibido). El pull ya baja solo las filas del dueño; el
  /// filtro por [usuarioId] evita mezclar cuentas si en el mismo teléfono quedó el stock de otra sesión.
  Stream<List<StockFila>> observarDe(String usuarioId) {
    final cambios = _db.customSelect(
      'SELECT 1 AS cambio FROM stock UNION ALL SELECT 1 FROM pedido_item '
      'UNION ALL SELECT 1 FROM pedido_casa_editora UNION ALL SELECT 1 FROM sync_queue',
      readsFrom: {_db.stocks, ..._recibido.tablas},
    );
    // La cola de sync cambia con cada operación de la app: solo se emite cuando el stock cambió de verdad.
    return cambios.watch().asyncMap((_) => _leer(usuarioId)).distinct(_mismas);
  }

  /// Lo que tiene el colportor [usuarioId] del producto [productoId], o `null` si ni el servidor ni lo
  /// recibido sin subir le registran stock de ese producto (no es lo mismo que cero).
  Future<StockFila?> deProducto(String usuarioId, String productoId) async {
    final consulta = _db.select(_db.stocks)
      ..where(
        (s) =>
            s.usuarioId.equals(usuarioId) & s.productoId.equals(productoId) & s.deletedAt.isNull(),
      );
    final fila = await consulta.getSingleOrNull();
    final extra = (await _recibido.porProducto(usuarioId))[productoId] ?? 0;
    if (extra == 0) return fila;
    return fila == null
        ? _sinFilaDelServidor(usuarioId, productoId, extra)
        : fila.copyWith(cantidadDisponible: fila.cantidadDisponible + extra);
  }

  Future<List<StockFila>> _leer(String usuarioId) async {
    final filas =
        await (_db.select(_db.stocks)
              ..where((s) => s.usuarioId.equals(usuarioId) & s.deletedAt.isNull())
              ..orderBy([(s) => OrderingTerm.asc(s.productoId)]))
            .get();
    final extra = await _recibido.porProducto(usuarioId);
    if (extra.isEmpty) return filas;
    final conStock = {for (final f in filas) f.productoId};
    final todas = [
      for (final f in filas)
        extra.containsKey(f.productoId)
            ? f.copyWith(cantidadDisponible: f.cantidadDisponible + extra[f.productoId]!)
            : f,
      for (final e in extra.entries)
        if (!conStock.contains(e.key)) _sinFilaDelServidor(usuarioId, e.key, e.value),
    ]..sort((a, b) => a.productoId.compareTo(b.productoId));
    return todas;
  }

  /// Un producto que el servidor todavía no le registra a la colportora y del que confirmó recibir: la fila
  /// existe solo en la lectura (su id lo dice y sus fechas son las de la época, para que dos lecturas iguales
  /// sean iguales).
  static StockFila _sinFilaDelServidor(String usuarioId, String productoId, int unidades) {
    final epoca = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return StockFila(
      id: 'sin-subir-$productoId',
      usuarioId: usuarioId,
      productoId: productoId,
      cantidadDisponible: unidades,
      cantidadReservada: 0,
      createdAt: epoca,
      updatedAt: epoca,
      syncVersion: 0,
    );
  }

  static bool _mismas(List<StockFila> a, List<StockFila> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
