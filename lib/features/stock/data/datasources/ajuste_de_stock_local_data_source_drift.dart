import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/domain/entities/auditoria.dart';
import '../../../../core/sync/encolador_sync.dart';
import '../../domain/entities/ajuste_de_stock.dart';
import '../../domain/entities/mi_stock.dart';
import '../models/movimiento_stock_model.dart';

/// Guarda en la tabla `movimiento_stock` de la DB cifrada el ajuste del stock propio (HU-STK-004, vista 40 D).
///
/// La escritura es **una transacción de Drift** (contrato-sync-engine §3: [EncoladorSync] se llama adentro, así
/// que si falla se revierte todo): la fila y el job de sync. No toca la réplica `stock`: «Mi stock» suma el
/// ajuste al leer mientras el servidor no lo aplique.
final class AjusteDeStockLocalDataSourceDrift {
  /// [_encolador] se pasa como `encolador:`.
  AjusteDeStockLocalDataSourceDrift(this._db, {required this._encolador});

  final AppDatabase _db;
  final EncoladorSync _encolador;

  /// Ver [MiStockRepository.ajustar].
  Future<AjusteGuardado> ajustar(AjusteDeStock ajuste) => _db.transaction(() async {
    final existente = await (_db.select(
      _db.movimientosStock,
    )..where((m) => m.id.equals(ajuste.id))).getSingleOrNull();
    if (existente != null) {
      // Un segundo toque o un reintento con el mismo id: no se escribe nada y la respuesta dice lo mismo que la
      // primera.
      return AjusteGuardado(ajuste: _aAjuste(existente, ajuste), yaEstaba: true);
    }
    await _db
        .into(_db.movimientosStock)
        .insert(
          MovimientosStockCompanion.insert(
            id: ajuste.id,
            usuarioId: ajuste.colportorId,
            productoId: ajuste.productoId,
            tipo: ajuste.sentido.tipo,
            cantidad: ajuste.cantidad,
            motivo: Value(ajuste.motivo.codigo),
            createdAt: ajuste.auditoria.createdAt,
            updatedAt: ajuste.auditoria.updatedAt,
            createdBy: Value(ajuste.auditoria.createdBy),
            deletedAt: Value(ajuste.auditoria.deletedAt),
            syncVersion: Value(ajuste.auditoria.syncVersion),
          ),
        );
    await _encolador.encolar(
      'movimiento_stock',
      OperacionSync.insert,
      MovimientoStockModel.ajusteAJson(ajuste),
    );
    return AjusteGuardado(ajuste: ajuste);
  });

  /// El ajuste que ya estaba guardado, tal como quedó.
  static AjusteDeStock _aAjuste(MovimientoStockFila f, AjusteDeStock pedido) => AjusteDeStock(
    id: f.id,
    colportorId: f.usuarioId,
    productoId: f.productoId,
    sentido: f.tipo == SentidoDeAjuste.salen.tipo ? SentidoDeAjuste.salen : SentidoDeAjuste.entran,
    cantidad: f.cantidad,
    motivo: MotivoDeAjuste.desdeCodigo(f.motivo) ?? pedido.motivo,
    auditoria: Auditoria(
      createdAt: f.createdAt,
      updatedAt: f.updatedAt,
      createdBy: f.createdBy,
      deletedAt: f.deletedAt,
      syncVersion: f.syncVersion,
    ),
  );
}
