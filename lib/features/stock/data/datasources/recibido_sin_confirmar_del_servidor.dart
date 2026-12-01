import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../datos/sync_queue_table.dart';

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
}
