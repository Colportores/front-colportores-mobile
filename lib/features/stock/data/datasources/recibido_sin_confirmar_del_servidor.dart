import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../datos/sync_queue_table.dart';
import '../../../pedidos/data/datasources/llegadas_tardias_en_la_cola.dart';

/// Lo que la colportora confirmó haber recibido en este teléfono y el servidor todavía no sumó a su stock
/// (HU-STK-009, 37C·07: «Lo que confirmes se suma a tu stock ya y sube solo cuando vuelva»).
///
/// La tabla `stock` es una réplica del servidor y la app no la escribe: sumarle acá lo recibido pisaría el
/// valor que baja en el pull y, cuando el servidor ya lo sumó, lo contaría dos veces. Por eso lo recibido se
/// **suma al leer** y mientras dure la pendiente: una unidad cuenta desde que se confirma hasta que el job
/// que sube el pedido a `RECIBIDO` sale del teléfono (`PENDING`, `IN_FLIGHT`, `BLOCKED` o `WAITING` en
/// `sync_queue`). Un job rechazado (`INVALID`) o ya confirmado (`DONE`), o un pedido que llegó recibido del
/// servidor (nunca tuvo job), no suman: en esos casos el servidor no lo sumó (y lo vuelve a decir en su
/// pull) o ya lo sumó.
///
/// **Lo mismo con lo que llegó tarde** (#823, «Llegó tarde»): el total que la colportora confirmó después de la
/// primera recepción cuenta desde que se confirma hasta que el job de esa línea sale del teléfono, y solo por
/// lo que el servidor todavía no tiene (el total del job menos lo que ya bajó o ya subió de la línea).
final class RecibidoSinConfirmarDelServidor {
  const RecibidoSinConfirmarDelServidor(this._db);

  final AppDatabase _db;

  /// Las tablas de las que depende: quien las observe vuelve a leer cuando alguna cambia.
  Set<TableInfo<Table, dynamic>> get tablas => {
    _db.pedidosCasaEditora,
    _db.pedidoItems,
    _db.syncQueue,
  };

  /// `id del producto → unidades` recibidas por [colportorId] y todavía sin sumar en el servidor. Sin nada
  /// pendiente, vacío.
  Future<Map<String, int>> porProducto(String colportorId) async {
    final primera = await _primeraRecepcion(colportorId);
    final tarde = await _llegadoTarde(colportorId);
    return {
      for (final producto in {...primera.keys, ...tarde.keys})
        producto: (primera[producto] ?? 0) + (tarde[producto] ?? 0),
    };
  }

  /// La primera recepción: lo contado de un pedido cuyo `update` a `RECIBIDO` todavía no salió.
  Future<Map<String, int>> _primeraRecepcion(String colportorId) async {
    final filas = await _db
        .customSelect(
          'SELECT i.producto_id AS producto_id, SUM(i.cantidad_recibida) AS unidades '
          'FROM pedido_item i JOIN pedido_casa_editora p ON p.id = i.pedido_id '
          'WHERE p.colportor_id = ?1 AND p.estado = ?2 AND p.deleted_at IS NULL '
          'AND i.deleted_at IS NULL AND i.cantidad_recibida > 0 '
          'AND EXISTS (SELECT 1 FROM sync_queue q WHERE q.entity = ?3 AND q.op = ?4 '
          'AND q.row_pk = p.id AND q.state IN (?5, ?6, ?7, ?8)) '
          'GROUP BY i.producto_id',
          variables: [
            Variable<String>(colportorId),
            const Variable<String>('RECIBIDO'),
            const Variable<String>('pedido_casa_editora'),
            const Variable<String>('update'),
            for (final estado in EstadoJob.sinAplicar) Variable<String>(estado),
          ],
          readsFrom: tablas,
        )
        .get();
    return {for (final f in filas) f.read<String>('producto_id'): f.read<int>('unidades')};
  }

  /// Lo que llegó después de la primera recepción y todavía no sumó el servidor, por producto.
  Future<Map<String, int>> _llegadoTarde(String colportorId) async {
    final filas = await _db
        .customSelect(
          'SELECT q.row_pk AS linea_id, q.state AS estado, q.code AS codigo, q.payload AS payload, '
          'i.producto_id AS producto_id, i.cantidad_recibida_tarde AS del_servidor '
          'FROM sync_queue q JOIN pedido_item i ON i.id = q.row_pk '
          'JOIN pedido_casa_editora p ON p.id = i.pedido_id '
          'WHERE q.entity = ?1 AND q.op = ?2 AND instr(q.payload, ?3) > 0 '
          'AND p.colportor_id = ?4 AND p.deleted_at IS NULL AND i.deleted_at IS NULL '
          'ORDER BY q.created_at, q.id',
          variables: [
            const Variable<String>('pedido_item'),
            const Variable<String>('update'),
            const Variable<String>('"${LlegadasTardiasEnLaCola.columna}"'),
            Variable<String>(colportorId),
          ],
          readsFrom: tablas,
        )
        .get();
    final trabajos = LlegadasTardiasEnLaCola.aLlegadas([
      for (final f in filas)
        (
          f.read<String>('linea_id'),
          f.read<String>('estado'),
          f.read<String>('codigo'),
          f.read<String>('payload'),
        ),
    ]);
    final productoDe = {
      for (final f in filas) f.read<String>('linea_id'): f.read<String>('producto_id'),
    };
    final delServidor = {
      for (final f in filas) f.read<String>('linea_id'): f.read<int?>('del_servidor') ?? 0,
    };
    final porProducto = <String, int>{};
    for (final e in trabajos.entries) {
      final sinSumar = LlegadasTardiasEnLaCola.sinSumarEnElServidor(
        delServidor[e.key] ?? 0,
        e.value,
      );
      if (sinSumar > 0) {
        porProducto.update(productoDe[e.key]!, (n) => n + sinSumar, ifAbsent: () => sinSumar);
      }
    }
    return porProducto;
  }
}
