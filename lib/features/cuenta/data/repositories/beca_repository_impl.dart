import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../domain/entities/beca.dart';
import '../../domain/repositories/beca_repository.dart';
import '../datasources/beca_local_data_source_drift.dart';

/// [BecaRepository] sobre [BecaLocalDataSourceDrift].
///
/// Si la base no se puede leer, el `Stream` falla con [FailureBecaNoDisponible] y no emite «sin beca».
/// Al log va solo el tipo de la excepción (convenciones §7.5): ni montos ni ids.
final class BecaRepositoryImpl implements BecaRepository {
  BecaRepositoryImpl(this._local, {AppLogger? logger}) : _log = logger ?? AppLogger.instance;

  final BecaLocalDataSourceDrift _local;
  final AppLogger _log;

  @override
  Stream<BecasDelColportor> observar(String colportorId) =>
      _local.observar(colportorId).handleError((Object error, StackTrace st) {
        _log.warn(LogModulo.db, 'CUENTA_BECA_STREAM_FAIL', 'no se pudo leer la beca', {
          'tipo': error.runtimeType.toString(),
        });
        throw const FailureBecaNoDisponible();
      });
}
