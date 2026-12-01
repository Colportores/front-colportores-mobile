import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../domain/entities/pedido.dart';
import '../../domain/repositories/recepcion_del_pedido_repository.dart';
import '../datasources/pedido_local_data_source_drift.dart';

/// Implementación de [RecepcionDelPedidoRepository] sobre [PedidoLocalDataSourceDrift]: guarda lo recibido en
/// el teléfono y lo encola para el push en una sola transacción, así que funciona sin señal (HU-STK-009,
/// decisión de Cristian del 30/11, «Recibido»: «Desde el teléfono, sube después»).
///
/// - Traduce el rechazo de la persistencia a su `Failure` y cualquier otra excepción a la falla de guardado
///   (37C·08: «Tu stock no cambió»); nunca deja escapar una.
/// - Loguea en `[DB]` (convenciones §7.3) solo UUIDs y códigos: ni los productos ni las cantidades
///   (convenciones §7.5).
final class RecepcionDelPedidoRepositoryImpl implements RecepcionDelPedidoRepository {
  RecepcionDelPedidoRepositoryImpl(this._local, {AppLogger? logger})
    : _log = logger ?? AppLogger.instance;

  final PedidoLocalDataSourceDrift _local;
  final AppLogger _log;

  @override
  Future<Either<Failure, Pedido>> confirmar(
    RecepcionDelPedido recepcion, {
    required DateTime ahora,
  }) async {
    try {
      return Right(await _local.confirmarRecepcion(recepcion, ahora: ahora));
    } on RecepcionNoPermitidaException {
      _log.info(LogModulo.db, 'PEDIDO_RECEPCION_RECHAZADA', 'no se puede confirmar lo recibido', {
        'pedido_id': recepcion.pedidoId,
      });
      return const Left(FailureRecepcionInvalida());
    } on Object catch (e, st) {
      // Ni al log ni a la falla va la excepción tal cual: la de Drift trae la sentencia con sus parámetros.
      // Solo su tipo (convenciones §7.5).
      final tipo = e.runtimeType.toString();
      _log.error(
        LogModulo.db,
        'PEDIDO_RECEPCION_FAIL',
        'falló el guardado de lo recibido',
        {'pedido_id': recepcion.pedidoId, 'tipo': tipo},
        null,
        st,
      );
      return Left(FailureRecepcionNoGuardada(causa: tipo));
    }
  }
}
