import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/logging/app_logger.dart';
import '../../domain/entities/ajuste_de_stock.dart';
import '../../domain/entities/mi_stock.dart';
import '../../domain/repositories/mi_stock_repository.dart';
import '../datasources/ajuste_de_stock_local_data_source_drift.dart';
import '../datasources/mi_stock_local_data_source.dart';

/// Implementación de [MiStockRepository] sobre las fuentes locales.
///
/// - Traduce cualquier excepción a su `Failure`; nunca deja escapar una.
/// - Loguea en `[DB]` (convenciones §7.3) solo UUIDs y tipos: ni cuánto stock tiene ni qué ajustó (§7.5).
final class MiStockRepositoryImpl implements MiStockRepository {
  MiStockRepositoryImpl(this._lectura, this._ajustes, {AppLogger? logger})
    : _log = logger ?? AppLogger.instance;

  final MiStockLocalDataSource _lectura;
  final AjusteDeStockLocalDataSourceDrift _ajustes;
  final AppLogger _log;

  Stream<T> _leyendo<T>(Stream<T> flujo, String codigo) =>
      flujo.handleError((Object error, StackTrace st) {
        _log.error(
          LogModulo.db,
          codigo,
          'falló la lectura del stock',
          {'tipo': error.runtimeType.toString()},
          null,
          st,
        );
        throw const FailureMiStockNoDisponible();
      });

  @override
  Stream<List<ProductoEnMiStock>> observar(String colportorId) =>
      _leyendo(_lectura.observar(colportorId), 'MI_STOCK_STREAM_FAIL');

  @override
  Stream<List<ProductoEnMiStock>> observarAjustables(String colportorId) =>
      _leyendo(_lectura.observarAjustables(colportorId), 'MI_STOCK_AJUSTABLES_STREAM_FAIL');

  @override
  Stream<List<MovimientoDeStock>> observarMovimientos(String colportorId, String productoId) =>
      _leyendo(
        _lectura.observarMovimientos(colportorId, productoId),
        'MI_STOCK_MOVIMIENTOS_STREAM_FAIL',
      );

  @override
  Future<Either<Failure, AjusteGuardado>> ajustar(AjusteDeStock ajuste) async {
    try {
      return Right(await _ajustes.ajustar(ajuste));
    } on Object catch (e, st) {
      // Ni al log ni a la falla va la excepción tal cual: la de Drift trae la sentencia con sus parámetros.
      // Solo su tipo (convenciones §7.5).
      final tipo = e.runtimeType.toString();
      _log.error(
        LogModulo.db,
        'AJUSTE_STOCK_FAIL',
        'falló el guardado de un ajuste de stock',
        {'ajuste_id': ajuste.id, 'tipo': tipo},
        null,
        st,
      );
      return Left(FailureAjusteDeStockNoGuardado(causa: tipo));
    }
  }
}
