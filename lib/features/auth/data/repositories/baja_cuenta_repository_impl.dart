import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../domain/repositories/baja_cuenta_repository.dart';
import '../datasources/auth_remote_data_source.dart';
import '../datasources/baja_cuenta_remote_data_source.dart';

/// [BajaCuentaRepository] sobre la RPC `dar_de_baja_mi_cuenta` (HU-AUTH-013). Traduce lo del
/// servidor a [Failure]: el dominio nunca ve excepciones y la pantalla nunca ve un mensaje del
/// servidor.
final class BajaCuentaRepositoryImpl implements BajaCuentaRepository {
  BajaCuentaRepositoryImpl(this._remote, {AppLogger? logger}) : _log = logger ?? AppLogger.instance;

  final BajaCuentaRemoteDataSource _remote;
  final AppLogger _log;

  @override
  Future<Either<Failure, BajaConfirmada>> darDeBaja({required int operacionesSinSubir}) async {
    try {
      final baja = await _remote.darDeBaja(operacionesSinSubir: operacionesSinSubir);
      _log.info(LogModulo.auth, 'BAJA_CUENTA', 'el servidor dio de baja la cuenta', {
        'ya_estaba': baja.yaEstaba,
      });
      return Right(baja);
    } on SinConexionException {
      return const Left(FailureBajaSinConexion());
    } on SesionRevocadaException {
      return const Left(FailureBajaSesionVencida());
    } on BajaRechazadaException catch (e) {
      return Left(switch (e.codigo) {
        'BA001' => FailureBajaConPendientes(pendientes: operacionesSinSubir),
        'BA002' => const FailureBajaCoordinaCampania(),
        _ => const FailureBajaAdministrador(),
      });
    } on ServidorException catch (e) {
      _log.warn(LogModulo.auth, 'BAJA_CUENTA_FAIL', 'el servidor no confirmó la baja', {
        'status': e.status,
      });
      return const Left(FailureBajaNoConfirmada());
    } on Object catch (e, st) {
      _log.error(
        LogModulo.auth,
        'BAJA_CUENTA_FAIL',
        'no se pudo confirmar la baja',
        const {},
        e,
        st,
      );
      return const Left(FailureBajaNoConfirmada());
    }
  }
}
