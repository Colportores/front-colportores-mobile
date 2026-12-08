import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../domain/entities/pedido.dart';
import '../../domain/repositories/llegada_tardia_del_pedido_repository.dart';
import '../datasources/pedido_local_data_source_drift.dart';

/// Implementación de [LlegadaTardiaDelPedidoRepository] sobre [PedidoLocalDataSourceDrift]: encola lo que
/// llegó después de la primera recepción en una sola transacción, así que funciona sin señal (HU-STK-009,
/// #823; decisión de Cristian del 02/12, «Llegó tarde»: confirma la colportora).
///
/// - Traduce el rechazo de la persistencia a su `Failure` y cualquier otra excepción a la falla de guardado
///   (37C·08: «Tu stock no cambió»); nunca deja escapar una.
/// - Loguea en `[DB]` (convenciones §7.3) solo UUIDs y códigos: ni los productos ni las cantidades
///   (convenciones §7.5).
final class LlegadaTardiaDelPedidoRepositoryImpl implements LlegadaTardiaDelPedidoRepository {
  LlegadaTardiaDelPedidoRepositoryImpl(this._local, {AppLogger? logger})
    : _log = logger ?? AppLogger.instance;

  final PedidoLocalDataSourceDrift _local;
  final AppLogger _log;

  @override
  Future<Either<Failure, Pedido>> confirmar(
    LlegadaTardiaDelPedido llegada, {
    required DateTime ahora,
  }) async {
    try {
      return Right(await _local.confirmarLlegadaTardia(llegada, ahora: ahora));
    } on RecepcionNoPermitidaException {
      _log.info(
        LogModulo.db,
        'PEDIDO_LLEGADA_TARDIA_RECHAZADA',
        'no se puede confirmar lo que llegó después',
        {'pedido_id': llegada.pedidoId},
      );
      return const Left(FailureRecepcionInvalida());
    } on Object catch (e, st) {
      // Ni al log ni a la falla va la excepción tal cual: la de Drift trae la sentencia con sus parámetros.
      // Solo su tipo (convenciones §7.5).
      final tipo = e.runtimeType.toString();
      _log.error(
        LogModulo.db,
        'PEDIDO_LLEGADA_TARDIA_FAIL',
        'falló el guardado de lo que llegó después',
        {'pedido_id': llegada.pedidoId, 'tipo': tipo},
        null,
        st,
      );
      return Left(FailureRecepcionNoGuardada(causa: tipo));
    }
  }
}
