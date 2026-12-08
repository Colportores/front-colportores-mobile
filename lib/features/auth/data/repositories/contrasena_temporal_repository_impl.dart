import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/secure_storage/almacen_seguro.dart';
import '../../domain/repositories/contrasena_temporal_repository.dart';
import '../datasources/auth_remote_data_source.dart';
import '../datasources/contrasena_temporal_remote_data_source.dart';

/// [ContrasenaTemporalRepository] sobre el servidor y el almacén seguro
/// ([ClaveSegura.cambioDeContrasenaPendiente], con el `usuario_id` de la cuenta).
final class ContrasenaTemporalRepositoryImpl implements ContrasenaTemporalRepository {
  ContrasenaTemporalRepositoryImpl(this._remote, this._almacen, {AppLogger? logger})
    : _log = logger ?? AppLogger.instance;

  final ContrasenaTemporalRemoteDataSource _remote;
  final AlmacenSeguro _almacen;
  final AppLogger _log;

  static const _clave = ClaveSegura.cambioDeContrasenaPendiente;

  @override
  Future<bool> marcaLocal(String usuarioId) async {
    try {
      return await _almacen.leer(_clave) == usuarioId;
    } on Object catch (e, st) {
      _log.error(
        LogModulo.auth,
        'CONTRASENA_TEMPORAL_LOCAL',
        'no se pudo leer la marca',
        const {},
        e,
        st,
      );
      return false;
    }
  }

  @override
  Future<Either<Failure, bool>> consultarServidor(String usuarioId) async {
    final bool debe;
    try {
      debe = await _remote.debeCambiar(usuarioId);
    } on SinConexionException {
      return const Left(FailureSinConexion());
    } on ServidorException catch (e) {
      return Left(FailureServidor(status: e.status));
    } on Object catch (e) {
      return Left(FailureInesperado(causa: e));
    }
    if (debe) {
      try {
        await _almacen.escribir(_clave, usuarioId);
      } on Object catch (e, st) {
        _log.error(
          LogModulo.auth,
          'CONTRASENA_TEMPORAL_LOCAL',
          'no se pudo guardar la marca',
          const {},
          e,
          st,
        );
      }
    } else {
      await olvidarMarca(usuarioId);
    }
    return Right(debe);
  }

  @override
  Future<void> olvidarMarca(String usuarioId) async {
    try {
      if (await _almacen.leer(_clave) == usuarioId) await _almacen.borrar(_clave);
    } on Object catch (e, st) {
      _log.error(
        LogModulo.auth,
        'CONTRASENA_TEMPORAL_LOCAL',
        'no se pudo borrar la marca',
        const {},
        e,
        st,
      );
    }
  }
}
