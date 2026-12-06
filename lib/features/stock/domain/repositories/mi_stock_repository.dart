import 'package:dartz/dartz.dart';

import '../../../../core/error/failure.dart';
import '../entities/ajuste_de_stock.dart';
import '../entities/mi_stock.dart';

/// Lo que la colportora ve y ajusta de su stock (HU-STK-004). Todo sale del teléfono y funciona sin conexión.
abstract interface class MiStockRepository {
  /// Los productos de los que la colportora [colportorId] tiene stock, con lo que tiene **ahora** (el pull más
  /// lo que el teléfono hizo y el servidor todavía no reflejó), cada vez que algo cambia.
  Stream<List<ProductoEnMiStock>> observar(String colportorId);

  /// Los productos que se pueden ajustar (todo lo que se vende, con o sin stock cargado), con lo que tiene de
  /// cada uno, cada vez que algo cambia.
  Stream<List<ProductoEnMiStock>> observarAjustables(String colportorId);

  /// El historial de [productoId] (lo que bajó del servidor y lo que todavía no subió), el más nuevo primero.
  Stream<List<MovimientoDeStock>> observarMovimientos(String colportorId, String productoId);

  /// Guarda el ajuste y lo encola para subir, todo o nada. Con el mismo id es idempotente.
  Future<Either<Failure, AjusteGuardado>> ajustar(AjusteDeStock ajuste);
}
