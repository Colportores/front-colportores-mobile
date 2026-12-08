import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../catalogo/domain/entities/catalogo_local.dart' show CategoriaDeProducto;
import '../../../catalogo/domain/entities/item_de_precio.dart' show CategoriaDePrecios;
import '../../../stock/data/datasources/stock_sin_reflejar.dart';
import '../../domain/entities/material_de_transferencia.dart';

/// Lee del teléfono lo que la pantalla «Pedir transferencia» necesita del catálogo y del stock: los
/// materiales que se pueden pedir y cómo se llama cada producto (para mostrar las líneas de una
/// transferencia ya pedida). Solo lee: las dos tablas son réplicas del servidor. Al stock se le suma lo que
/// el teléfono hizo con el stock y el servidor todavía no reflejó (lo recibido, lo entregado, lo devuelto y lo
/// ajustado; [StockSinReflejarEnElServidor], HU-STK-004 y HU-STK-009).
final class MaterialesLocalDataSourceDrift {
  MaterialesLocalDataSourceDrift(this._db) : _sinReflejar = StockSinReflejarEnElServidor(_db);

  final AppDatabase _db;
  final StockSinReflejarEnElServidor _sinReflejar;

  /// Los productos vivos que se ofrecen (libros, misioneros y revistas: lo que tiene una categoría que
  /// se vende), con lo que [colportorId] tiene de cada uno, ordenados por nombre. Cambia con el catálogo
  /// y con el stock.
  Stream<List<MaterialDeTransferencia>> observar(String colportorId) {
    final productos = _db.productos;
    final stocks = _db.stocks;
    final consulta =
        _db.select(productos).join([
            leftOuterJoin(
              stocks,
              stocks.productoId.equalsExp(productos.id) &
                  stocks.usuarioId.equals(colportorId) &
                  stocks.deletedAt.isNull(),
            ),
          ])
          ..where(productos.deletedAt.isNull())
          ..orderBy([OrderingTerm.asc(productos.nombre), OrderingTerm.asc(productos.id)]);
    final cambios = _db.customSelect(
      'SELECT 1 AS cambio FROM producto UNION ALL SELECT 1 FROM stock '
      'UNION ALL SELECT 1 FROM pedido_item UNION ALL SELECT 1 FROM pedido_casa_editora '
      'UNION ALL SELECT 1 FROM sync_queue',
      readsFrom: {productos, stocks, ..._sinReflejar.tablas},
    );
    // La cola de sync cambia con cada operación de la app: solo se emite cuando los materiales cambiaron.
    return cambios
        .watch()
        .asyncMap((_) async {
          final filas = await consulta.get();
          final recibido = await _sinReflejar.netoPorProducto(colportorId);
          final materiales = <MaterialDeTransferencia>[];
          for (final fila in filas) {
            final producto = fila.readTable(productos);
            final categoria = CategoriaDeProducto.desdeCodigo(producto.categoria);
            if (!categoria.seVende) continue;
            materiales.add(
              MaterialDeTransferencia(
                id: producto.id,
                nombre: producto.nombre,
                categoria: switch (categoria) {
                  CategoriaDeProducto.misioneros => CategoriaDePrecios.misioneros,
                  CategoriaDeProducto.revistas => CategoriaDePrecios.revistas,
                  _ => CategoriaDePrecios.libros,
                },
                tengo:
                    (fila.readTableOrNull(stocks)?.cantidadDisponible ?? 0) +
                    (recibido[producto.id] ?? 0),
                esBonificable: producto.esBonificable,
              ),
            );
          }
          return materiales;
        })
        .distinct(_mismos);
  }

  static bool _mismos(List<MaterialDeTransferencia> a, List<MaterialDeTransferencia> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// `id → nombre` de **todos** los productos, también los dados de baja: una transferencia que ya se
  /// pidió sigue nombrando lo que pidió.
  Stream<Map<String, String>> observarNombres() =>
      _db.select(_db.productos).watch().map((filas) => {for (final p in filas) p.id: p.nombre});
}
