import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/sync/encolador_sync.dart';
import '../../../../datos/sync_queue_table.dart';
import '../../domain/repositories/confirmaciones_superadas_repository.dart';

/// [ConfirmacionesSuperadasRepository] sobre `sync_queue`: un `update` del pedido o de una de sus líneas
/// (lo único que se modifica desde el teléfono al confirmar lo recibido) que quedó `INVALID` y tiene detrás
/// otro `update` de la misma fila, más nuevo, está superado. El más nuevo de cada fila nunca lo está, aunque
/// también esté rechazado: ese es el rechazo que vale.
final class ConfirmacionesSuperadasRepositoryImpl implements ConfirmacionesSuperadasRepository {
  const ConfirmacionesSuperadasRepositoryImpl(this._db);

  final AppDatabase _db;

  static const _entidades = ['pedido_casa_editora', 'pedido_item'];

  @override
  Future<Set<String>> trabajos() async {
    final filas =
        await (_db.select(_db.syncQueue)
              ..where(
                (q) =>
                    q.entity.isIn(_entidades) &
                    q.op.equals(OperacionSync.update.name) &
                    q.rowPk.isNotNull(),
              )
              ..orderBy([(q) => OrderingTerm.asc(q.createdAt), (q) => OrderingTerm.asc(q.id)]))
            .get();
    // De más viejo a más nuevo: el último de cada fila es el vigente.
    final ultimoDeCadaFila = <String, String>{
      for (final q in filas) '${q.entity}/${q.rowPk}': q.id,
    };
    return {
      for (final q in filas)
        if (q.state == EstadoJob.invalid && ultimoDeCadaFila['${q.entity}/${q.rowPk}'] != q.id)
          q.id,
    };
  }
}
