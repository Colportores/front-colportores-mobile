import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../domain/entities/cobranza.dart';
import '../../domain/entities/cuota.dart';
import '../../domain/entities/detalle_del_cobro.dart';
import '../../domain/repositories/correccion_de_cobro_repository.dart';
import '../datasources/cobranza_local_data_source_drift.dart';

/// Implementación de [CorreccionDeCobroRepository] sobre [CobranzaLocalDataSourceDrift].
///
/// - Traduce el rechazo de la persistencia a su `Failure` (cobro ausente, fijo, fuera de plazo, ticket
///   validado, monto mayor al saldo) y cualquier otra excepción a [FailureCobroNoCorregido]; nunca deja
///   escapar una.
/// - Loguea en `[DB]` (convenciones §7.3) solo UUIDs y códigos: ni el monto, ni el medio, ni nada de la persona
///   (convenciones §7.5).
final class CorreccionDeCobroRepositoryImpl implements CorreccionDeCobroRepository {
  CorreccionDeCobroRepositoryImpl(this._local, {AppLogger? logger})
    : _log = logger ?? AppLogger.instance;

  final CobranzaLocalDataSourceDrift _local;
  final AppLogger _log;

  @override
  Future<Either<Failure, CorreccionHecha>> corregir({
    required String cobranzaId,
    required String colportorId,
    required DateTime ahora,
    required int montoCentavos,
    required MedioCobranza medio,
    TipoTarjeta? tarjetaTipo,
    String? tarjetaMarca,
    String? numeroAprobacion,
    String? referenciaTransferencia,
    String? bancoOrigen,
  }) => _correr(
    'COBRO_CORREGIR',
    {'cobranza_id': cobranzaId},
    () => _local.corregir(
      cobranzaId: cobranzaId,
      colportorId: colportorId,
      ahora: ahora,
      montoCentavos: montoCentavos,
      medio: medio,
      tarjetaTipo: tarjetaTipo,
      tarjetaMarca: tarjetaMarca,
      numeroAprobacion: numeroAprobacion,
      referenciaTransferencia: referenciaTransferencia,
      bancoOrigen: bancoOrigen,
    ),
  );

  @override
  Future<Either<Failure, List<Cuota>>> cuotasQueQuedanSinCubrir({
    required String cobranzaId,
    required int montoCentavos,
    required DateTime ahora,
  }) => _correr(
    'COBRO_CORREGIR_CUOTAS',
    {'cobranza_id': cobranzaId},
    () => _local.cuotasQueQuedanSinCubrir(
      cobranzaId: cobranzaId,
      montoCentavos: montoCentavos,
      ahora: ahora,
    ),
  );

  Future<Either<Failure, T>> _correr<T>(
    String evento,
    Map<String, Object?> contexto,
    Future<T> Function() operacion,
  ) async {
    try {
      return Right(await operacion());
    } on CobroAusenteException {
      _rechazo(evento, contexto, 'ausente', 'cobro ausente');
      return const Left(FailureCobroAusente());
    } on CobroFijoException {
      _rechazo(evento, contexto, 'fijo', 'el cobro ya quedó fijo');
      return const Left(FailureCorreccionDeCobroFijo());
    } on CorreccionFueraDePlazoException {
      _rechazo(evento, contexto, 'fuera_de_plazo', 'pasaron las 72 h');
      return const Left(FailureCorreccionFueraDePlazo());
    } on CorreccionConTicketValidadoException {
      _rechazo(evento, contexto, 'ticket_validado', 'el ticket ya está validado');
      return const Left(FailureCorreccionConTicketValidado());
    } on CorreccionMayorAlSaldoException catch (e) {
      _rechazo(evento, contexto, 'mayor_al_saldo', 'el monto pasa de lo que se puede cobrar');
      return Left(FailureCorreccionMayorAlSaldo(maximoCentavos: e.maximoCentavos));
    } on Object catch (e, st) {
      // Ni al log ni a la falla va la excepción tal cual: la de Drift trae la sentencia con sus
      // parámetros. Solo su tipo (convenciones §7.5).
      final tipo = e.runtimeType.toString();
      _log.error(
        LogModulo.db,
        '${evento}_FAIL',
        'falló una operación de cobro',
        {...contexto, 'tipo': tipo},
        null,
        st,
      );
      return Left(FailureCobroNoCorregido(causa: tipo));
    }
  }

  void _rechazo(String evento, Map<String, Object?> contexto, String motivo, String mensaje) =>
      _log.info(LogModulo.db, '${evento}_RECHAZADO', mensaje, {...contexto, 'motivo': motivo});
}
